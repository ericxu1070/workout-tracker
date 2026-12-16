import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/ui/thumb.dart';

import '../vectors.dart';
import 'curves_test.dart' show leanRatio;

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

int? _framesToRest(double k, double d, double x, double to, double dt) {
  var v = 0.0;
  for (var n = 1; n <= 400; n++) {
    (x, v) = springStep(x, v, to, dt, k, d);
    if ((x - to).abs() < 1e-3 && v.abs() < 1e-2) return n;
  }
  return null;
}

void main() {
  test('the thumb springs and their damping are the ones Lean states', () {
    final lean = File('../proofs/RepsilonProofs/Motion/Thumb.lean')
        .readAsStringSync();
    final list = RegExp(
      r'def thumbSprings : List \(ℚ × ℚ × ℚ\) :=([\s\S]+?)\n\n',
    ).firstMatch(lean)![1]!;
    final springs = [
      for (final m in RegExp(r'\(([^()]+)\)').allMatches(list))
        [for (final p in m[1]!.split(',')) leanRatio(p)],
    ];
    final used = [
      (Motion.highlight.stiffness, 1.0),
      (Motion.follow.stiffness, 0.7),
      (Motion.squashStiffness, Motion.squashDamping),
      (Motion.squashStiffness, 1.0),
    ];
    expect(springs, [
      for (final (k, d) in used) [k, d, 2 * d * math.sqrt(k)],
    ]);
  });

  test('the longest frame the thumb steps keeps a substep inside the one '
      'Lean proves stable', () {
    final lean = File('../proofs/RepsilonProofs/Motion/Thumb.lean')
        .readAsStringSync();
    final h = leanRatio(RegExp(r'hh1 : h ≤ ([\d /]+)\)').firstMatch(lean)![1]!);
    final dart = File('lib/ui/thumb.dart').readAsStringSync();
    final dt = leanRatio(
      RegExp(r'inMicroseconds / 1e6, ([\d /]+)\)').firstMatch(dart)![1]!,
    );
    expect(dt / 4, lessThanOrEqualTo(h));
  });

  test('springStep is the substep map Lean runs over the rationals', () {
    final rows = (leanVectors('motion_thumb')['step']! as List)
        .cast<List<Object?>>();
    expect(rows, hasLength(4 * 5 * 3 * 3 * 3));
    for (final [k, d, dt, x, v, to, nx, nv] in rows) {
      final (gx, gv) = springStep(_q(x), _q(v), _q(to), _q(dt), _q(k), _q(d));
      final why = 'k ${_q(k)} d ${_q(d)} dt ${_q(dt)} x ${_q(x)} v ${_q(v)}';
      expect(gx, moreOrLessEquals(_q(nx), epsilon: 1e-9), reason: why);
      expect(gv, moreOrLessEquals(_q(nv), epsilon: 1e-9), reason: why);
    }
  });

  test('the thumb comes to rest on the frame Lean counts', () {
    final rows = (leanVectors('motion_thumb')['rest']! as List)
        .cast<List<Object?>>();
    expect(rows, hasLength(4 * 5 * 3));
    for (final [k, d, dt, x, to, frames] in rows) {
      final why = 'k ${_q(k)} d ${_q(d)} dt ${_q(dt)} from ${_q(x)}';
      expect(
        _framesToRest(_q(k), _q(d), _q(x), _q(to), _q(dt)),
        frames,
        reason: why,
      );
      if (_q(k) != Motion.highlight.stiffness || _q(d) != 1) continue;
      final thumb = ThumbMotion(_q(x));
      var n = 1;
      while (!thumb.step(_q(to), _q(dt))) {
        n++;
      }
      expect(n, frames, reason: 'ThumbMotion $why');
      expect(thumb.x, _q(to));
    }
  });
}
