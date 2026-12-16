import 'dart:io';

import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import '../vectors.dart';

final _curves = <String, Cubic>{
  'sheetEase': Motion.sheetEase,
  'overshoot': Motion.overshoot,
  'trackFall': Motion.trackFall,
  'easeOutQuart': Motion.easeOutQuart,
  'standard': Motion.standard as Cubic,
  'rippleEase': Motion.rippleEase as Cubic,
};

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

double leanRatio(String s) => s
    .split('/')
    .map((p) => double.parse(p.trim()))
    .reduce((n, d) => n / d);

Map<String, List<double>> leanCubics(String source) => {
  for (final m in RegExp(
    r'^def (\w+) : Cubic := ⟨(.+)⟩$',
    multiLine: true,
  ).allMatches(source))
    m[1]!: [for (final p in m[2]!.split(',')) leanRatio(p)],
};

void main() {
  final lean = File(
    '../proofs/RepsilonProofs/Motion/Curves.lean',
  ).readAsStringSync();

  test('every curve the app moves on has the control points Lean states', () {
    expect(leanCubics(lean), {
      for (final MapEntry(:key, value: c) in _curves.entries)
        key: [c.a, c.b, c.c, c.d],
    });
  });

  test('the grow clamp is the one Lean proves the overshoot stays under', () {
    final menu = File('lib/app/track_menu.dart').readAsStringSync();
    final clamp = RegExp(
      r'_spring\(i\)\.clamp\(0\.0, ([\d.]+)\)',
    ).firstMatch(menu)![1]!;
    final leanClamp = RegExp(
      r'^def growClamp : ℚ := (.+)$',
      multiLine: true,
    ).firstMatch(lean)![1]!;
    expect(double.parse(clamp), leanRatio(leanClamp));
  });

  test('Curve.transform is the bisection Lean runs over the rationals', () {
    final rows = (leanVectors('motion_curves')['transform']! as List)
        .cast<List<Object?>>();
    expect(rows, hasLength(6 * 257));
    for (final [name as String, t, want] in rows) {
      final curve = _curves[name]!;
      expect(
        curve.transform(_q(t)),
        moreOrLessEquals(_q(want), epsilon: 1e-12),
        reason: '$name at ${_q(t)}',
      );
      expect(
        curve.flipped.transform(1 - _q(t)),
        moreOrLessEquals(1 - _q(want), epsilon: 1e-12),
        reason: '$name flipped at ${1 - _q(t)}',
      );
    }
  });
}
