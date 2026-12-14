import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'recorder.dart';
import 'water_test.dart' show open, wait410;

const _frame = Duration(microseconds: 16667);

Finder _painted<T>() => find.byWidgetPredicate(
  (w) => w is CustomPaint && (w.painter is T || w.foregroundPainter is T),
);

Pour? _pour(WidgetTester tester) => _painted<PourPainter>().evaluate().isEmpty
    ? null
    : (tester.widget<CustomPaint>(_painted<PourPainter>()).painter!
              as PourPainter)
          .pour;

RingPainter _ring(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(WaterRing),
                matching: _painted<RingPainter>(),
              ),
            )
            .painter!
        as RingPainter;

Future<void> _goal(WidgetTester tester, int goalMl) async {
  surface(tester, 360, 1100);
  final log = Recorder(() => now, waterSeed);
  await tester.pumpWidget(
    app(
      Live(
        log,
        (state) => WaterScreen(
          state: state,
          day: today,
          today: today,
          now: () => now,
          apply: log.apply,
          goalMl: goalMl,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('water.pour: drops fall from the cup into the ring, which holds '
      'until they land and then fills', (tester) async {
    await open(tester);
    final before = _ring(tester).frac;
    expect(_pour(tester)!.drops, isNull);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    final pour = _pour(tester)!;
    final over = tester.getTopLeft(
      find
          .ancestor(of: _painted<PourPainter>(), matching: find.byType(Stack))
          .first,
    );
    expect(
      over + pour.from!,
      tester.getRect(find.byType(WaterCup)).bottomCenter,
    );
    expect(
      over + pour.to!,
      tester
          .getRect(
            find.descendant(
              of: find.byType(WaterRing),
              matching: _painted<RingPainter>(),
            ),
          )
          .center,
    );
    expect(_ring(tester).frac, closeTo(1330 / 2600, 1e-9));
    expect(pour.drops, 0);
    expect(pour.ring, before);
    await tester.pump(const Duration(milliseconds: 200));
    expect(pour.drops, closeTo(200 / 620, 1e-9));
    expect(pour.ring, before);
    await tester.pump(const Duration(milliseconds: 230));
    expect(pour.ring, greaterThan(before));
    await tester.pump(const Duration(milliseconds: 200));
    expect(pour.drops, isNull);
    await tester.pumpAndSettle();
    expect(pour.ring, closeTo(1330 / 2600, 1e-9));
    expect(pour.goal, isNull);
  });

  testWidgets('water.pour: a tap on the cup and a pour of it drop too; Undo '
      'moves the ring at once, with no drops', (tester) async {
    await open(tester);
    await tester.tap(find.byType(WaterCup));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pour(tester)!.drops, isNotNull);
    await tester.pumpAndSettle();
    await wait410(tester);

    final box = tester.getRect(find.byType(WaterCup));
    final g = await tester.startGesture(box.bottomCenter - const Offset(0, 4));
    await g.moveBy(const Offset(0, -20));
    await tester.pump();
    await g.moveTo(box.center);
    await tester.pump();
    expect(_pour(tester)!.drops, isNull);
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_pour(tester)!.drops, isNotNull);
    await tester.pumpAndSettle();

    final pour = _pour(tester)!;
    final before = pour.ring;
    await tester.tap(find.textContaining('Undo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(pour.drops, isNull);
    expect(pour.ring, lessThan(before));
  });

  testWidgets('water.pour: a log that reaches the goal sends a ring out from '
      'the day ring as the drops land', (tester) async {
    await _goal(tester, 1300);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    final pour = _pour(tester)!;
    await tester.pump(const Duration(milliseconds: 300));
    expect(pour.goal, isNull);
    await tester.pump(const Duration(milliseconds: 100));
    expect(pour.goal, allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(pour.goal, isNull);
    expect(pour.ring, 1);
  });

  testWidgets('water.pour: with Remove animations no drops fall, no ticker '
      'runs and the ring shows the new total at once', (tester) async {
    await open(tester, reduced: true);
    expect(_painted<PourPainter>(), findsNothing);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(_ring(tester).pour, isNull);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    await tester.pump(_frame);
    expect(_ring(tester).frac, closeTo(1330 / 2600, 1e-9));
    expect(_painted<PourPainter>(), findsNothing);
  });

  testWidgets('water.pour: once the log lands, its frames rebuild nothing', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    await tester.pump(_frame);
    final rebuilt = <String>[];
    debugOnRebuildDirtyWidget = (e, _) => rebuilt.add('${e.widget}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var i = 0; i < 60; i++) {
      await tester.pump(_frame);
    }
    debugOnRebuildDirtyWidget = null;
    expect(_pour(tester)!.drops, isNull);
    expect(rebuilt, isEmpty);
  });
}
