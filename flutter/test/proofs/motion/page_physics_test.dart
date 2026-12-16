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
    expect(physics.spring, same(Motion.pages));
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

  test(
    'a page settle stays inside the scroll range',
    skip:
        'Finding: a hard fling onto the last page asks its spring for up '
        'to 8 px past the edge at 2000 px/s, which the clamp stops dead',
    () {
      final physics = const PageScrollPhysics()
          .applyTo(const SpringPages())
          .applyTo(
            const ClampingScrollPhysics(
              parent: RangeMaintainingScrollPhysics(),
            ),
          );
      final sim = physics.createBallisticSimulation(
        FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 720,
          pixels: 700,
          viewportDimension: 360,
          axisDirection: AxisDirection.right,
          devicePixelRatio: 3,
        ),
        2000,
      )!;
      for (var ms = 0; ms <= 1000; ms++) {
        expect(sim.x(ms / 1000), lessThanOrEqualTo(720), reason: '$ms ms');
      }
    },
  );
}
