import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';

import '../vectors.dart';

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

List<Object?> _outcome(Simulation? sim) => switch (sim) {
  null => ['rest', null],
  ScrollSpringSimulation(type: SpringType.underDamped) => ['page', sim.x(1e3)],
  ScrollSpringSimulation(type: SpringType.overDamped) => ['edge', sim.x(1e3)],
  ClampingScrollSimulation() => ['fling', null],
  _ => ['other', sim],
};

void main() {
  test('a let-go of the pages lands where the Lean model says', () {
    final physics = const PageScrollPhysics()
        .applyTo(const SpringPages())
        .applyTo(
          const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
        );
    final rows = (leanVectors('motion_pages')['ballistic']! as List)
        .cast<List<Object?>>();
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
        'page' => (at! as int) * _q(vp),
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
}
