import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import '../../looks.dart';

double _lowest(Simulation sim) =>
    [for (var ms = 0; ms <= 2000; ms++) sim.x(ms / 1000)].reduce(math.min);

void main() {
  testWidgets('a let-go sheet springs back to open without passing it, '
      'and never rises past where it was let go', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        builder: (context, _) => RepsilonTheme(
          palette: darkLook,
          child: Stack(
            children: [
              Sheet(
                visible: true,
                onDismiss: () {},
                children: const [SheetTitle('Sheet', body: 'Synthetic')],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double top() => tester.getTopLeft(find.text('Sheet')).dy;
    final open = top();
    for (final moves in const [
      [20.0, 60.0, -10.0, -10.0, -10.0],
      [-20.0, -30.0, -30.0, -30.0],
    ]) {
      var at8 = Duration.zero;
      final g = await tester.startGesture(tester.getCenter(find.text('Sheet')));
      for (final dy in moves) {
        at8 += const Duration(milliseconds: 8);
        await g.moveBy(Offset(0, dy), timeStamp: at8);
        await tester.pump(const Duration(milliseconds: 8));
      }
      final at = top();
      await g.up(timeStamp: at8);
      final tops = [at];
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        tops.add(top());
      }
      expect(tops.reduce(math.min), greaterThan(math.min(at, open) - 0.5));
      expect(tops.last, closeTo(open, 0.5));
    }
  });

  test('the undo bar springs back from any drag without rising past its '
      'place', () {
    for (var drag = 0.0; drag <= 200; drag += 12.5) {
      final sim = SpringSimulation(Motion.sheetSettle, drag, 0, 0);
      expect(_lowest(sim), greaterThanOrEqualTo(0), reason: '$drag');
    }
  });

  test('a row let go comes to rest on its target within 1.5 s', () {
    for (final to in [0.0, -SwipeToDelete.action, -360.0]) {
      for (final x in [-300.0, -76.0, -20.0, 0.0, 30.0]) {
        for (final v in [-4000.0, -500.0, 0.0, 500.0, 4000.0]) {
          final sim = SpringSimulation(SwipeToDelete.spring, x, to, v);
          expect(sim.isDone(1.5), isTrue, reason: '$x to $to at $v');
          final past = to - _lowest(sim);
          final bound = (v + 20 * (x - to)).abs() / (20 * math.e);
          if (x >= to) {
            expect(past, lessThanOrEqualTo(bound + 1e-9), reason: '$x $to $v');
          }
        }
      }
    }
  });

  test('a spring stepped frame by frame, as the + menu steps it, follows '
      'one spring', () {
    for (final spring in [Motion.magnify, Motion.bloom, Motion.collapse]) {
      final whole = SpringSimulation(spring, 0, 1, 0);
      var (value, velocity) = (0.0, 0.0);
      for (var frame = 1; frame <= 60; frame++) {
        final sim = SpringSimulation(spring, value, 1, velocity);
        if (sim.isDone(1 / 60)) break;
        velocity = sim.dx(1 / 60);
        value = sim.x(1 / 60);
        expect(value, moreOrLessEquals(whole.x(frame / 60), epsilon: 1e-9));
        expect(velocity, moreOrLessEquals(whole.dx(frame / 60), epsilon: 1e-7));
      }
    }
  });

  test('a desk fling never turns back, slows down, and stops where it '
      'said', () {
    final physics = const ClampingScrollPhysics().applyTo(
      const ClampingScrollPhysics(parent: RangeMaintainingScrollPhysics()),
    );
    for (final v in [-6000.0, -800.0, 120.0, 900.0, 7000.0]) {
      final sim = physics.createBallisticSimulation(
        FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 5000,
          pixels: 2500,
          viewportDimension: 800,
          axisDirection: AxisDirection.down,
          devicePixelRatio: 1,
        ),
        v,
      )!;
      expect(sim, isA<ClampingScrollSimulation>());
      final end = sim.x(100);
      var (x, speed) = (sim.x(0), sim.dx(0).abs());
      for (var ms = 1; ms <= 5000; ms++) {
        final (nx, ns) = (sim.x(ms / 1000), sim.dx(ms / 1000).abs());
        expect(v > 0 ? nx >= x : nx <= x, isTrue, reason: '$v at $ms');
        expect(ns, lessThanOrEqualTo(speed), reason: '$v at $ms');
        expect(
          (nx - 2500).abs(),
          lessThanOrEqualTo((end - 2500).abs() + 1e-9),
          reason: '$v at $ms',
        );
        (x, speed) = (nx, ns);
      }
      expect(x, end);
      expect(speed, 0);
    }
  });
}
