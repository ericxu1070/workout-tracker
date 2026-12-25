import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../food/classifier.dart';
import 'landmarks.dart';

/// MoveNet's output rows, by the person's own left and right.
const _rows = {
  'leftEye': 1,
  'rightEye': 2,
  'leftEar': 3,
  'rightEar': 4,
  'leftShoulder': 5,
  'rightShoulder': 6,
  'leftHip': 11,
  'rightHip': 12,
  'leftAnkle': 15,
  'rightAnkle': 16,
};

final _moveNet = _load('movenet_thunder');
final _blazeFace = _load('blazeface');

Future<IsolateInterpreter> _load(String model) async => Classifier.interpreter(
  (await rootBundle.load('assets/pose/$model.tflite')).buffer.asUint8List(),
);

/// A square of a photo, in its pixels, turned by [turn] radians.
typedef _Square = ({Offset at, double side, double turn});

typedef _Face = ({
  Offset right,
  Offset left,
  Offset at,
  double width,
  double sure,
});

/// [FindLandmarks] by the MoveNet and BlazeFace models the app carries; a
/// photo it cannot read shows no one.
Future<Map<String, Landmark>> findLandmarks(
  File photo, {
  required bool face,
}) async {
  try {
    final codec = await ui.instantiateImageCodec(await photo.readAsBytes());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final body = await _body(image);
      return {
        for (final MapEntry(:key, value: (at, sure))
            in (face ? await _eyes(image, body) : body).entries)
          key: (Offset(at.dx / image.width, at.dy / image.height), sure),
      };
    } finally {
      image.dispose();
    }
  } on Object catch (e) {
    debugPrint('Landmarks not read: $e');
    return const {};
  }
}

/// The body on the whole photo, then again on a square around it, by the
/// crop rule MoveNet's authors publish.
Future<Map<String, Landmark>> _body(ui.Image image) async {
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final whole = (
    at: size.center(Offset.zero),
    side: size.longestSide,
    turn: 0.0,
  );
  final first = await _pose(image, whole);
  final at = {
    for (final MapEntry(:key, :value) in _rows.entries) key: first[value],
  };
  final torso = [first[5], first[6], first[11], first[12]];
  if (math.max(torso[0].$2, torso[1].$2) < 0.2 ||
      math.max(torso[2].$2, torso[3].$2) < 0.2) {
    return at;
  }
  final hips = (torso[2].$1 + torso[3].$1) / 2;
  double reach(Iterable<Landmark> points) => points
      .map((p) => p.$1 - hips)
      .map((d) => math.max(d.dx.abs(), d.dy.abs()))
      .reduce(math.max);
  final side =
      2.0 *
      math.max(
        reach(torso) * 1.9,
        reach(first.where((p) => p.$2 >= 0.2)) * 1.2,
      );
  if (side > size.longestSide) return at;
  final second = await _pose(image, (at: hips, side: side, turn: 0.0));
  return {
    for (final MapEntry(:key, :value) in _rows.entries) key: second[value],
  };
}

Future<List<Landmark>> _pose(ui.Image image, _Square square) async {
  final out = Float32List(17 * 3);
  await (await _moveNet).run(await _cut(image, square, 256), out);
  return [
    for (var i = 0; i < out.length; i += 3)
      (_onPhoto(square, Offset(out[i + 1], out[i])), out[i + 2]),
  ];
}

/// The eyes of the face where [body] has its head. The face is read again in
/// squares fitted to it, level and of several sizes, and their mean kept: the
/// eyes are so close that one reading's slip shows in the photo's size.
Future<Map<String, Landmark>> _eyes(
  ui.Image image,
  Map<String, Landmark> body,
) async {
  final sure = math.min(body['leftEye']!.$2, body['rightEye']!.$2);
  if (sure < 0.3) return const {};
  Offset sum(List<String> names) =>
      names.map((n) => body[n]!.$1).reduce((a, b) => a + b);
  final head = sum(['leftEye', 'rightEye', 'leftEar', 'rightEar']) / 4;
  final chest = sum(['leftShoulder', 'rightShoulder']) / 2;
  var squares = [(at: head, side: 2.6 * (head - chest).distance, turn: 0.0)];
  for (var round = 1; ; round++) {
    final faces = [for (final s in squares) ?await _face(image, s)];
    if (faces.isEmpty) return const {};
    final face = _mean([for (final f in faces) (f, 1.0)]);
    if (round == 3) {
      return {
        'leftEye': (face.left, face.sure),
        'rightEye': (face.right, face.sure),
      };
    }
    squares = [
      for (final scale in [0.8, 0.9, 1.0, 1.12, 1.25])
        (
          at: face.at,
          side: 2 * scale * face.width,
          turn: (face.left - face.right).direction,
        ),
    ];
  }
}

_Face _mean(List<(_Face, double)> faces) {
  final all = faces.fold(0.0, (t, f) => t + f.$2);
  Offset point(Offset Function(_Face) of) =>
      faces.fold(Offset.zero, (t, f) => t + of(f.$1) * (f.$2 / all));
  double number(double Function(_Face) of) =>
      faces.fold(0.0, (t, f) => t + of(f.$1) * (f.$2 / all));
  return (
    right: point((f) => f.right),
    left: point((f) => f.left),
    at: point((f) => f.at),
    width: number((f) => f.width),
    sure: number((f) => f.sure),
  );
}

/// The centres of BlazeFace's boxes, which it answers from: two for each of
/// 16 by 16 places, then six for each of 8 by 8.
final _anchors = [
  for (final (grid, boxes) in [(16, 2), (8, 6)])
    for (var y = 0; y < grid; y++)
      for (var x = 0; x < grid; x++)
        for (var i = 0; i < boxes; i++)
          Offset((x + 0.5) / grid, (y + 0.5) / grid),
];

/// The surest face in [square]: the mean of its boxes by how sure each is, or
/// null when none is likelier than not.
Future<_Face?> _face(ui.Image image, _Square square) async {
  const n = 128;
  final rgb = await _cut(image, square, n);
  final boxes = Float32List(_anchors.length * 16);
  final scores = Float32List(_anchors.length);
  await (await _blazeFace).runForMultipleInputs(
    [
      Float32List.fromList([for (final v in rgb) v / 127.5 - 1]),
    ],
    {0: boxes, 1: scores},
  );
  final sure = [for (final s in scores) 1 / (1 + math.exp(-s))];
  final top = sure.indexed.reduce((a, b) => b.$2 > a.$2 ? b : a);
  if (top.$2 < 0.5) return null;
  _Face read(int i) {
    Offset at(int j) => _onPhoto(
      square,
      _anchors[i] + Offset(boxes[i * 16 + j], boxes[i * 16 + j + 1]) / 128,
    );
    return (
      right: at(4),
      left: at(6),
      at: at(0),
      width: boxes[i * 16 + 2] / n * square.side,
      sure: top.$2,
    );
  }

  final best = read(top.$1);
  return _mean([
    for (final (i, s) in sure.indexed)
      if (s >= math.max(0.5, top.$2 * 0.6))
        if (read(i) case final f
            when (f.at - best.at).distance < best.width / 2)
          (f, s),
  ]);
}

/// Where [p], from 0 to 1 across and down [square], is on the photo.
Offset _onPhoto(_Square square, Offset p) {
  final v = (p - const Offset(0.5, 0.5)) * square.side;
  return square.at +
      Offset.fromDirection(v.direction + square.turn, v.distance);
}

/// [square] of [image], scaled to [n] by [n]: R, G, B per pixel, black past
/// the photo's edge.
Future<Uint8List> _cut(ui.Image image, _Square square, int n) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(const Color(0xFF000000), BlendMode.src)
    ..translate(n / 2, n / 2)
    ..scale(n / square.side)
    ..rotate(-square.turn)
    ..translate(-square.at.dx, -square.at.dy);
  canvas.drawImage(
    image,
    Offset.zero,
    ui.Paint()..filterQuality = FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final cut = await picture.toImage(n, n);
  picture.dispose();
  final rgba = (await cut.toByteData())!.buffer.asUint8List();
  cut.dispose();
  final rgb = Uint8List(n * n * 3);
  for (var i = 0, j = 0; i < rgba.length; i += 4) {
    rgb[j++] = rgba[i];
    rgb[j++] = rgba[i + 1];
    rgb[j++] = rgba[i + 2];
  }
  return rgb;
}
