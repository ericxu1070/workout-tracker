import 'dart:io';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../vectors.dart';

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

List<Object?> _outcome(Simulation? sim) => switch (sim) {
  null => ['rest', null],
  ScrollSpringSimulation(type: SpringType.underDamped) => ['page', sim.x(1e3)],
  ScrollSpringSimulation(type: SpringType.criticallyDamped) => [
    'land',
    sim.x(1e3),
  ],
  ScrollSpringSimulation(type: SpringType.overDamped) => ['edge', sim.x(1e3)],
  ClampingScrollSimulation() => ['fling', null],
  _ => ['other', sim],
};

void main() {
  final physics = const SpringPages().applyTo(
    const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
  );
  final rows = (leanVectors('motion_pages')['ballistic']! as List)
      .cast<List<Object?>>();

  test('every SpringPages page view snaps its pages itself', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      if (!src.contains('const SpringPages()')) continue;
      expect(src, contains('pageSnapping: false'), reason: f.path);
    }
  });

  test('a let-go of the pages lands where the Lean model says', () {
    expect(physics.spring, same(Motion.pages));
    expect(rows, hasLength(2 * 4 * 12 * 9 * 3));
    for (final [vp, n as int, px, v, dpr, out] in rows) {
      final [kind as String, at] = out! as List;
      final metrics = FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: n * _q(vp),
        pixels: _q(px),
        viewportDimension: _q(vp),
        axisDirection: AxisDirection.right,
        devicePixelRatio: _q(dpr),
      );
      final want = switch (kind) {
        'page' || 'land' => (at! as int) * _q(vp),
        'edge' => _q(at),
        _ => null,
      };
      expect(
        _outcome(physics.createBallisticSimulation(metrics, _q(v))),
        [kind, want],
        reason: 'vp ${_q(vp)} pages $n px ${_q(px)} v ${_q(v)} dpr ${_q(dpr)}',
      );
    }
  });

  test('a page settle stays inside the scroll range', () {
    for (final [vp, n as int, px, v, dpr, _] in rows) {
      final max = n * _q(vp);
      if (_q(px) < 0 || _q(px) > max) continue;
      final sim = physics.createBallisticSimulation(
        FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: max,
          pixels: _q(px),
          viewportDimension: _q(vp),
          axisDirection: AxisDirection.right,
          devicePixelRatio: _q(dpr),
        ),
        _q(v),
      );
      if (sim is! ScrollSpringSimulation) continue;
      for (var ms = 0; ms <= 2000; ms++) {
        expect(
          sim.x(ms / 1000),
          inInclusiveRange(0, max),
          reason: 'vp ${_q(vp)} pages $n px ${_q(px)} v ${_q(v)} at $ms ms',
        );
      }
    }
  });
}
