import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'align.dart' show Anchors;

/// A body part's place on a photo, from 0 to 1 across and down it, upright
/// as it shows, and how sure the detector is, from 0 to 1.
typedef Landmark = (Offset, double);

/// Reads the body's landmarks on a photo, or with `face` the eyes, by name,
/// left being the person's own left; empty when it shows no one.
typedef FindLandmarks = Future<Map<String, Landmark>> Function(
  File photo, {
  required bool face,
});

/// What a group of this name holds still, and the pair of landmarks whose middle
/// each point takes.
enum Fixed {
  face('Face', ('leftEye', 'leftEye'), ('rightEye', 'rightEye')),
  torso('Torso', _shoulders, _hips),
  upperBody('Upper body', _ears, _hips),
  legs('Legs', _hips, _ankles),
  wholeBody('Whole body', _ears, _ankles);

  const Fixed(this.label, this.first, this.second);

  final String label;
  final (String, String) first;
  final (String, String) second;

  /// The one a group called [name] is for, or null for a name of the user's.
  static Fixed? named(String name) => values
      .where((f) => f.label.toLowerCase() == name.trim().toLowerCase())
      .firstOrNull;

  static const _ears = ('leftEar', 'rightEar');
  static const _shoulders = ('leftShoulder', 'rightShoulder');
  static const _hips = ('leftHip', 'rightHip');
  static const _ankles = ('leftAnkle', 'rightAnkle');
}

/// Below this a landmark is a guess, and the photo is left to the user.
const sureEnough = 0.4;

/// Points closer than this turn a slip of the detector into a wild scale, as
/// the eyes do from the side.
const farEnough = 0.02;

/// The two points that hold [fixed] still, or null when a landmark they
/// need is missing, unsure or off the photo, or they all but meet.
Anchors? anchorsFor(Fixed fixed, Map<String, Landmark> found) {
  Offset? middle((String, String) pair) {
    final a = found[pair.$1];
    final b = found[pair.$2];
    if (a == null || b == null) return null;
    if (a.$2 < sureEnough || b.$2 < sureEnough) return null;
    final at = (a.$1 + b.$1) / 2;
    return const Rect.fromLTRB(0, 0, 1, 1).contains(at) ? at : null;
  }

  final first = middle(fixed.first);
  final second = middle(fixed.second);
  if (first == null || second == null) return null;
  if ((first - second).distance < farEnough) return null;
  return (first, second);
}

/// The part whose points on [photo] lie nearest to [points], found earlier;
/// [named] when none do.
Future<Fixed> partOf(
  File photo,
  Anchors points,
  Fixed named,
  FindLandmarks find,
) async {
  final body = await find(photo, face: false);
  final eyes = await find(photo, face: true);
  var (part, nearest) = (named, double.infinity);
  for (final f in Fixed.values) {
    final at = anchorsFor(f, f == Fixed.face ? eyes : body);
    if (at == null) continue;
    final off = (at.$1 - points.$1).distance + (at.$2 - points.$2).distance;
    if (off < nearest) (part, nearest) = (f, off);
  }
  return part;
}

/// Whether [points], set by hand on [photo] in either order, mark the places
/// that hold [fixed] still, near enough that a photo aligned by it does not
/// visibly jump; null when those are not found there.
Future<bool?> marks(
  Fixed fixed,
  File photo,
  Anchors points,
  FindLandmarks find,
) async {
  final at = anchorsFor(fixed, await find(photo, face: fixed == Fixed.face));
  if (at == null) return null;
  final most = math.min(0.05, (at.$1 - at.$2).distance * 0.15);
  bool near(Offset one, Offset two) =>
      (at.$1 - one).distance <= most && (at.$2 - two).distance <= most;
  return near(points.$1, points.$2) || near(points.$2, points.$1);
}

const landmarksChannel = MethodChannel('dev.gzclp.tracker/landmarks');

/// [FindLandmarks] on iOS, by Vision (`Landmarks.swift`).
Future<Map<String, Landmark>> visionLandmarks(
  File photo, {
  required bool face,
}) async {
  final found = await landmarksChannel.invokeMapMethod<String, Object?>(
    'find',
    {'path': photo.path, 'face': face},
  );
  return {
    for (final MapEntry(:key, :value) in (found ?? const {}).entries)
      if (value case [final double x, final double y, final double sure])
        key: (Offset(x, y), sure),
  };
}
