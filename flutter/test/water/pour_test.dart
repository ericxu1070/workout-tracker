import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'recorder.dart';
import 'water_test.dart' show open, thumb, wait410;

const _frame = Duration(microseconds: 16667);

Finder _painted<T>() => find.byWidgetPredicate(
  (w) => w is CustomPaint && (w.painter is T || w.foregroundPainter is T),
);

Pour? _pour(WidgetTester tester) => _painted<PourPainter>().evaluate().isEmpty
    ? null
    : (tester.widget<CustomPaint>(_painted<PourPainter>()).painter!
              as PourPainter)
          .pour;

double _level(WidgetTester tester) =>
    (tester.widget<CustomPaint>(_painted<CupPainter>()).painter! as CupPainter)
        .fill();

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
    expect(pour.drops, closeTo(0, 1e-9));
    await tester.pump(const Duration(milliseconds: 200));
    expect(pour.drops, closeTo(200 / 620, 1e-9));
    expect(pour.ring, before);
    await tester.pump(const Duration(milliseconds: 160));
    expect(pour.ring, greaterThan(before));
    await tester.pump(const Duration(milliseconds: 300));
    expect(pour.drops, isNull);
    await tester.pumpAndSettle();
    expect(pour.ring, closeTo(1330 / 2600, 1e-9));
    expect(pour.goal, isNull);
  });

  testWidgets('water.pour: a log while the outline settles aims the drops at '
      'the settled cup and ring', (tester) async {
    await open(tester);
    for (final (ml, middle) in [(100, 0.5), (1000, 0.43), (700, 0.5)]) {
      await wait410(tester);
      await tester.tapAt(thumb(tester, ml));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final moving = tester.getRect(find.byType(WaterCup));
      await tester.tap(find.text('Log ${WaterLog.formatVolume(ml)}'));
      await tester.pump();
      final pour = _pour(tester)!;
      final (from, to) = (pour.from!, pour.to!);
      await tester.pumpAndSettle();
      final over = tester.getTopLeft(
        find
            .ancestor(of: _painted<PourPainter>(), matching: find.byType(Stack))
            .first,
      );
      final cup = tester.getRect(find.byType(WaterCup));
      expect(cup.height, isNot(closeTo(moving.height, 1)), reason: '$ml ml');
      expect(
        over + from,
        within(
          distance: 0.01,
          from: cup.bottomLeft + Offset(cupSide * middle, 0),
        ),
        reason: '$ml ml',
      );
      final ring = tester.getRect(
        find.descendant(
          of: find.byType(WaterRing),
          matching: _painted<RingPainter>(),
        ),
      );
      expect(
        over + to,
        within(distance: 0.01, from: ring.center),
        reason: '$ml ml',
      );
    }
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
    await tester.pump(const Duration(milliseconds: 500));
    expect(pour.goal, isNull);
    await tester.pump(const Duration(milliseconds: 100));
    expect(pour.goal, allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(pour.goal, isNull);
    expect(pour.ring, 1);
  });

  testWidgets('water.pour: with Remove animations no drops fall, no ticker '
      'runs, the cup stays empty and the ring shows the new total at once', (
    tester,
  ) async {
    await open(tester, reduced: true);
    expect(_painted<PourPainter>(), findsNothing);
    expect(_level(tester), 0);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    expect(_ring(tester).pour, isNull);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    expect(_level(tester), 0);
    await tester.pump(_frame);
    expect(_ring(tester).frac, closeTo(1330 / 2600, 1e-9));
    expect(_painted<PourPainter>(), findsNothing);
    expect(_level(tester), 0);
  });

  testWidgets('water.pour: Log fills the empty cup over 200 ms, then it '
      'drains as the drops fall, frame by frame, and ends empty', (
    tester,
  ) async {
    await open(tester);
    expect(_level(tester), 0);
    await tester.tap(find.text('Log 250 ml'));
    await tester.pump();
    final pour = _pour(tester)!;
    final rise = <double>[];
    final fall = <double>[];
    for (var ms = 0.0; ms < 1000; ms += _frame.inMicroseconds / 1000) {
      await tester.pump(_frame);
      final at = ms + _frame.inMicroseconds / 1000;
      final shown = _level(tester);
      if (at < 200) {
        rise.add(shown);
        expect(pour.drops, closeTo(0, 1e-9), reason: '$at ms');
      } else if (at > 216 && at < 620) {
        fall.add(shown);
        expect(pour.drops, greaterThan(0), reason: '$at ms');
      } else if (at >= 620) {
        expect(shown, 0, reason: '$at ms');
      }
    }
    expect(rise.first, greaterThan(0));
    expect(rise.last, greaterThan(0.95));
    for (var i = 1; i < rise.length; i++) {
      expect(rise[i], greaterThan(rise[i - 1]));
    }
    expect(fall.first, allOf(greaterThan(0.75), lessThan(1)));
    expect(fall.last, lessThan(0.01));
    for (var i = 1; i < fall.length; i++) {
      expect(fall[i], lessThan(fall[i - 1]));
    }
    await tester.pumpAndSettle();
    expect(_level(tester), 0);
  });

  testWidgets('water.pour: a pour drains from where the finger left it as '
      'the drops start falling', (tester) async {
    await open(tester);
    final box = tester.getRect(find.byType(WaterCup));
    final g = await tester.startGesture(box.bottomCenter - const Offset(0, 4));
    await g.moveBy(const Offset(0, -20));
    await tester.pump();
    await g.moveTo(box.center);
    await tester.pump();
    final held = _level(tester);
    expect(held, closeTo(0.5, 0.02));
    await g.up();
    await tester.pump();
    expect(_level(tester), held);
    await tester.pump(_frame);
    expect(_pour(tester)!.drops, greaterThan(0));
    expect(_level(tester), allOf(greaterThan(0), lessThan(held)));
    await tester.pump(Motion.drain);
    expect(_level(tester), 0);
  });

  testWidgets('water.pour: once the log lands, its frames rebuild nothing', (
    tester,
  ) async {
    await open(tester);
    // A screen reader's tap shows no press, so every frame here is the pour's.
    tester.semantics.tap(find.semantics.byLabel('Log 250 ml'));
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
