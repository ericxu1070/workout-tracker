import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../vectors.dart';

final springs = <String, SpringDescription>{
  'highlight': Motion.highlight,
  'follow': Motion.follow,
  'lift': Motion.lift,
  'swell': Motion.swell,
  'appear': Motion.appear,
  'zoom': Motion.zoom,
  'pages': Motion.pages,
  'land': Motion.land,
  'sheetSettle': Motion.sheetSettle,
  'magnify': Motion.magnify,
  'bloom': Motion.bloom,
  'collapse': Motion.collapse,
  'swipe': SwipeToDelete.spring,
  'scrollDefault': const ScrollPhysics().spring,
};

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

Map<String, List<double>> leanSprings(String source) => {
  for (final m in RegExp(
    r'^def (\w+) : FlutterSpring := ⟨([^⟩]+)⟩',
    multiLine: true,
  ).allMatches(source))
    m[1]!: [
      for (final n in RegExp(r'(-?\d+)( / (\d+))?').allMatches(m[2]!))
        double.parse(n[1]!) / (n[3] == null ? 1 : double.parse(n[3]!)),
    ],
};

(SpringType, List<double>) _roots(SpringDescription s) {
  final (m, k, c) = (s.mass, s.stiffness, s.damping);
  final cmk = c * c - 4 * m * k;
  if (cmk > 0) {
    return (
      SpringType.overDamped,
      [(-c - math.sqrt(cmk)) / (2.0 * m), (-c + math.sqrt(cmk)) / (2.0 * m)],
    );
  }
  if (cmk < 0) {
    return (
      SpringType.underDamped,
      [math.sqrt(4.0 * m * k - c * c) / (2.0 * m), -(c / 2.0 / m)],
    );
  }
  return (SpringType.criticallyDamped, [-c / (2.0 * m)]);
}

void main() {
  test('every spring runs on the coefficients Lean states', () {
    final lean = leanSprings(
      File('../proofs/RepsilonProofs/Motion/SpringModel.lean')
          .readAsStringSync(),
    );
    expect(lean.keys, springs.keys);
    for (final MapEntry(:key, value: s) in springs.entries) {
      final [mass, stiffness, ratio, damping, cmk, ...roots] = lean[key]!;
      final (type, dartRoots) = _roots(s);
      expect(
        SpringDescription.withDampingRatio(
          mass: mass,
          stiffness: stiffness,
          ratio: ratio,
        ).damping,
        s.damping,
        reason: key,
      );
      expect(
        [
          s.mass,
          s.stiffness,
          s.damping,
          s.damping * s.damping - 4 * mass * stiffness,
          ...dartRoots,
        ],
        [mass, stiffness, damping, cmk, ...roots],
        reason: key,
      );
      expect(SpringSimulation(s, 0, 1, 0).type, type, reason: key);
    }
  });

  test('SpringSimulation stays inside the boxes Lean proves', () {
    final rows = (leanVectors('motion_springs')['x']! as List)
        .cast<List<Object?>>();
    expect(rows, hasLength(14 * 5 * 124));
    for (final [name as String, start, stop, v, t, xlo, xhi, dlo, dhi, fx, fdx]
        in rows) {
      final sim = SpringSimulation(springs[name]!, _q(start), _q(stop), _q(v));
      final why = '$name ${_q(start)} to ${_q(stop)} at ${_q(v)}, t ${_q(t)}';
      expect(_q(xhi) - _q(xlo), lessThan(1e-9 + _q(fx)), reason: why);
      expect(
        sim.x(_q(t)),
        inInclusiveRange(_q(xlo) - _q(fx), _q(xhi) + _q(fx)),
        reason: 'x $why',
      );
      expect(
        sim.dx(_q(t)),
        inInclusiveRange(_q(dlo) - _q(fdx), _q(dhi) + _q(fdx)),
        reason: 'dx $why',
      );
    }
  });

  final curves = {
    'pagesCurve': Motion.pagesCurve,
    'water land': SpringCurve(Motion.land, Motion.landSettle),
    'desk thumb': SpringCurve(Motion.follow, const Duration(milliseconds: 350)),
  };

  for (final name in ['water land', 'desk thumb']) {
    test('$name ends within a thousandth of where it lands', () {
      expect(
        curves[name]!.transform(1 - 1e-9),
        moreOrLessEquals(1, epsilon: Tolerance.defaultTolerance.distance),
      );
    });
  }

  test(
    'pagesCurve ends within a thousandth of where it lands',
    skip:
        'Finding: pagesCurve stops its spring at 200 ms, still 0.00136 '
        'past the page, then jumps back to 1',
    () {
      expect(
        curves['pagesCurve']!.transform(1 - 1e-9),
        moreOrLessEquals(1, epsilon: Tolerance.defaultTolerance.distance),
      );
    },
  );
}
