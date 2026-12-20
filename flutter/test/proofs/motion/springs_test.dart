import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../vectors.dart';
import 'curves_test.dart' show leanRatio;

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

  final proofs = File('../proofs/RepsilonProofs/Motion/Springs.lean')
      .readAsStringSync();

  test('every spring from rest is done from the time Lean proves on', () {
    final bounds = {
      for (final m in RegExp(r'\("(\w+)", (\d+)\)').allMatches(
        RegExp(r'def settleBoundMs[^=]+:=\s+(\[[\s\S]+?\])\n\n')
            .firstMatch(proofs)![1]!,
      ))
        m[1]!: int.parse(m[2]!),
    };
    expect(bounds.keys, springs.keys);
    for (final MapEntry(:key, value: ms) in bounds.entries) {
      final sim = SpringSimulation(springs[key]!, 0, 1, 0);
      for (var t = ms; t <= ms + 3000; t++) {
        expect(sim.isDone(t / 1000), isTrue, reason: '$key at $t ms');
      }
    }
  });

  test('every spring overshoots from rest as far as Lean proves', () {
    final swings = {
      for (final m in RegExp(
        r'theorem (\w+)_overshoots_by_\w+ :\s+([\d.]+) < \w+\.roots\.swing ∧ '
        r'\w+\.roots\.swing < ([\d.]+)',
      ).allMatches(proofs))
        m[1]!: (double.parse(m[2]!), double.parse(m[3]!)),
    };
    expect(swings.keys, {'land', 'bloom', 'follow', 'magnify', 'pages'});
    for (final MapEntry(:key, value: s) in springs.entries) {
      final sim = SpringSimulation(s, 0, 1, 0);
      final peak = [for (var t = 0; t <= 3000; t++) sim.x(t / 1000)]
          .reduce(math.max);
      final (_, roots) = _roots(s);
      if (swings[key] case (final lo, final hi)) {
        final half = sim.x(math.pi / roots.first) - 1;
        expect(half, inExclusiveRange(lo, hi), reason: key);
        expect(peak - 1, lessThanOrEqualTo(half + 1e-12), reason: key);
      } else {
        expect(peak, lessThanOrEqualTo(1 + 1e-12), reason: key);
      }
    }
  });

  test('the springs rounded past critical run within a millionth of an '
      'exact critical spring', () {
    for (final s in [Motion.highlight, Motion.swell, Motion.zoom]) {
      final sim = SpringSimulation(s, 0, 1, 0);
      final rho = math.sqrt(s.stiffness);
      for (var t = 0; t <= 3000; t++) {
        final exact = 1 + (-1 - rho * t / 1000) * math.exp(-rho * t / 1000);
        expect(sim.x(t / 1000), moreOrLessEquals(exact, epsilon: 1e-6));
      }
    }
  });

  test('every SpringCurve lands on exactly 1, dividing by a spring end '
      'Lean bounds', () {
    expect(proofs, contains('theorem every_spring_curve_ends_on_one'));
    final ends = {
      for (final m in RegExp(
        r'theorem \w+_spring_ends_its_curve_within_\w+ :\s+'
        r'\|(\w+)\.endJump \(([\d /]+)\)\| ≤ ([\d /]+) :=',
      ).allMatches(proofs))
        m[1]!: (leanRatio(m[2]!), leanRatio(m[3]!)),
    };
    final apps = {
      'pages': (Motion.pagesSettle, Motion.pagesCurve),
      'land': (Motion.landSettle, SpringCurve(Motion.land, Motion.landSettle)),
      'follow': (
        const Duration(milliseconds: 350),
        SpringCurve(Motion.follow, const Duration(milliseconds: 350)),
      ),
    };
    expect(ends.keys, apps.keys);
    for (final MapEntry(:key, value: (at, bound)) in ends.entries) {
      final (settle, curve) = apps[key]!;
      expect(settle.inMicroseconds / 1e6, at, reason: key);
      final end = SpringSimulation(springs[key]!, 0, 1, 0).x(at);
      expect((1 - end).abs(), lessThanOrEqualTo(bound), reason: key);
      expect(
        curve.transform(1 - 1e-12),
        moreOrLessEquals(1, epsilon: 1e-9),
        reason: key,
      );
    }
  });

  final curves = {
    'pagesCurve': Motion.pagesCurve,
    'water land': SpringCurve(Motion.land, Motion.landSettle),
    'desk thumb': SpringCurve(Motion.follow, const Duration(milliseconds: 350)),
  };

  for (final name in curves.keys) {
    test('$name ends within a thousandth of where it lands', () {
      expect(
        curves[name]!.transform(1 - 1e-9),
        moreOrLessEquals(1, epsilon: Tolerance.defaultTolerance.distance),
      );
    });
  }

  test('the + menu springs, stepped frame by frame, stop only once they '
      'stay done', () {
    for (final s in [Motion.magnify, Motion.bloom, Motion.collapse]) {
      var (value, velocity, frames) = (0.0, 0.0, 0);
      while (true) {
        final sim = SpringSimulation(s, value, 1, velocity);
        velocity = sim.dx(1 / 60);
        value = sim.x(1 / 60);
        frames++;
        if (springRests(s, value - 1, velocity, sim.tolerance)) break;
      }
      final exact = SpringSimulation(s, 0, 1, 0);
      for (var t = (frames * 1000 / 60).ceil(); t <= 3000; t++) {
        expect(exact.isDone(t / 1000), isTrue, reason: '$s at $t ms');
      }
    }
  });
}
