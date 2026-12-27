import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/skin.dart';

import 'cases.dart';

/// Centimetres round each body at 1.75 m: the waist at the navel and its width
/// and depth, the widest of the hip, the thigh and the calf, the middle of the
/// upper arm, and the widest of the forearm.
const _sizes = {
  'male-normal': [84.3, 30.3, 21.1, 96.5, 57.7, 36.8, 31.3, 27.4],
  'male': [82.1, 29.3, 20.4, 96.4, 57.3, 38.6, 34.6, 28.3],
  'male-bodybuilder': [80.0, 28.3, 19.8, 102.0, 63.8, 42.5, 44.4, 33.1],
  'female-normal': [84.4, 31.0, 21.5, 103.8, 61.7, 38.6, 28.6, 25.3],
  'female': [79.1, 29.1, 20.1, 102.7, 60.9, 39.3, 29.6, 25.8],
  'female-bodybuilder': [75.3, 28.2, 18.5, 100.1, 59.0, 40.2, 35.2, 27.7],
};

typedef _P = (double, double);

/// How long a tape round [points] is: their convex hull.
double _tape(List<_P> points) {
  final p = [
    ...points,
  ]..sort((a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1));
  List<_P> half(Iterable<_P> along) {
    final out = <_P>[];
    for (final c in along) {
      while (out.length > 1) {
        final a = out[out.length - 2], b = out.last;
        final turn =
            (b.$1 - a.$1) * (c.$2 - a.$2) - (b.$2 - a.$2) * (c.$1 - a.$1);
        if (turn > 0) break;
        out.removeLast();
      }
      out.add(c);
    }
    return out..removeLast();
  }

  final hull = [...half(p), ...half(p.reversed)];
  var round = 0.0;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i], b = hull[(i + 1) % hull.length];
    round += math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));
  }
  return round;
}

/// The tape, width and depth of the cut through [o] square to [n], over the
/// triangles [keep] takes by their corners.
List<double> _cut(V o, V n, bool Function(List<int> corners) keep) {
  final mesh = Figure.mesh;
  V at(int i) => V(mesh.pos[i * 3], mesh.pos[i * 3 + 1], mesh.pos[i * 3 + 2]);
  final e = n.cross(n.z.abs() < 0.9 ? V.fwd : V.left).unit();
  final f = n.cross(e);
  final points = <_P>[];
  for (var t = 0; t < mesh.tris; t++) {
    final corners = [for (var k = 0; k < 3; k++) mesh.tri[t * 3 + k]];
    if (!keep(corners)) continue;
    for (var k = 0; k < 3; k++) {
      final a = at(corners[k]) - o, b = at(corners[(k + 1) % 3]) - o;
      final up = a.dot(n), down = b.dot(n);
      if ((up < 0) == (down < 0)) continue;
      final c = a + (b - a) * (up / (up - down));
      points.add((c.dot(e), c.dot(f)));
    }
  }
  if (points.length < 3) return const [0, 0, 0];
  double span(Iterable<double> of) => of.reduce(math.max) - of.reduce(math.min);
  return [
    _tape(points) * 100,
    span(points.map((p) => p.$1)) * 100,
    span(points.map((p) => p.$2)) * 100,
  ];
}

List<double> _measured() {
  final mesh = Figure.mesh, lead = Figure.lead, rest = Figure.rest;
  var ground = double.infinity;
  for (var i = 0; i < mesh.verts; i++) {
    ground = math.min(ground, mesh.pos[i * 3 + 1]);
  }
  bool Function(List<int>) all(Set<Bone> bones) =>
      (c) => c.every((i) => bones.contains(Bone.values[lead[i]]));
  bool Function(List<int>) any(Bone bone, {bool left = false}) =>
      (c) =>
          c.any((i) => lead[i] == bone.index) &&
          (!left || mesh.pos[c.first * 3] > 0);
  List<double> level(double y, bool Function(List<int>) keep) =>
      _cut(V(0, ground + y, 0), V.up, keep);
  double widest(double from, double to, bool Function(List<int>) keep) =>
      [for (var y = from; y < to; y += 0.01) level(y, keep).first]
          .reduce(math.max);
  double along(Bone b, List<double> parts) => [
    for (final t in parts)
      _cut(
        rest[b].o + rest[b].y * (Figure.length(b) * t),
        rest[b].y,
        any(b),
      ).first,
  ].reduce(math.max);
  const torso = {Bone.pelvis, Bone.waist, Bone.chest};
  return [
    ...level(1.07, all(torso)),
    widest(0.8, 1, all({...torso, Bone.thighL, Bone.thighR, Bone.neck})),
    widest(0.6, 0.84, any(Bone.thighL, left: true)),
    widest(0.2, 0.45, any(Bone.shinL)),
    along(Bone.armL, const [0.5]),
    along(Bone.forearmL, [for (var i = 1; i < 10; i++) i * 0.05]),
  ];
}

void main() {
  setUpAll(loadBodies);

  for (final MapEntry(key: body, value: sizes) in _sizes.entries) {
    test('the $body skin fits its figure', () {
      withBody(body, () {
        final skin = Skin.current;
        expect(skin.shade, hasLength(Figure.mesh.verts));
        expect(skin.hair, hasLength(Figure.mesh.verts));
        for (var i = 0; i < Figure.mesh.verts; i++) {
          if (skin.hair[i] > Skin.edge) {
            expect(Bone.values[Figure.lead[i]], isIn([Bone.head, Bone.neck]));
          }
        }
      });
    });

    test('the $body figure keeps its sizes within 5 mm', () {
      final got = withBody(body, _measured);
      for (var i = 0; i < sizes.length; i++) {
        expect(got[i], closeTo(sizes[i], 0.5), reason: '$i');
      }
    });
  }
}
