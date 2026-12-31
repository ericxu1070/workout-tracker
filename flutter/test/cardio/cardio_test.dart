import 'dart:ui' show Tristate;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/cardio/cardio_math.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/ui/pick_time.dart';
import 'package:repsilon/cardio/week_bars.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/ui/components.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import '../number_input.dart';

Future<Recorder> open(
  WidgetTester tester, {
  List<Event>? seed,
  Recorder? log,
  FakeAlarms? alarms,
  PickTime? pickTime,
  bool lifting = false,
  VoidCallback? onLifting,
}) async {
  surface(tester, 360, 1400);
  final r = log ?? Recorder(() => now, seed ?? cardioSeed);
  await tester.pumpWidget(
    app(
      cardio(
        r,
        alarms: alarms,
        pickTime: pickTime,
        lifting: lifting,
        onLifting: onLifting,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return r;
}

Recorder running(Stamp start, [String activity = 'running']) =>
    Recorder.timed(() => now, [
      for (final e in cardioSeed) (now, e),
      (
        start,
        CardioStart(
          entryId: 'c9',
          activity: activity,
          name: Activities.of(activity)?.name ?? activity,
        ),
      ),
    ]);

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> wait410(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

void main() {
  test('cardio.week-chart: every tick but 0 says its unit, in min to two '
      'hours and in hr past them', () {
    expect(weekAxis(40).ticks, [0, 15, 30, 45]);
    expect(weekAxis(40).labels, ['0', '15 min', '30 min', '45 min']);
    expect(weekAxis(150).labels, ['0', '1 hr', '2 hr', '3 hr']);
  });

  testWidgets('cardio.screen: the week against the goal, with calories', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('1 hr 13 min'), findsOneWidget);
    expect(find.text('of 2 hr 30 min'), findsOneWidget);
    expect(find.text('about 340 kcal'), findsWidgets);
  });

  testWidgets('cardio.empty: no cardio ever', (tester) async {
    await open(tester, seed: const []);
    expect(find.text('No sessions yet'), findsOneWidget);
    expect(find.text('Quick start'), findsNothing);
    expect(find.text('Sessions'), findsNothing);
    expect(find.text('Log past session'), findsOneWidget);
  });

  testWidgets('cardio.week-bars: one sentence, and a tap reads a week', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(
      find.bySemanticsLabel(
        'Cardio per week, Feb${' '}18 to this week, goal 2 hr 30 min, '
        '34 min to 1 hr 13 min, latest 1 hr 13 min',
      ),
      findsOneWidget,
    );
    final rect = tester.getRect(find.byType(WeekBars));
    await tester.tapAt(Offset(rect.right - 30, rect.bottom - 60));
    await tester.pump();
    expect(
      tester.getSemantics(find.byType(WeekBars)).value,
      'This week, 1 hr 13 min',
    );
    semantics.dispose();
  });

  testWidgets('cardio.quick-start: a tap starts that activity, once', (
    tester,
  ) async {
    final alarms = FakeAlarms();
    final log = await open(tester, alarms: alarms);
    final before = log.state;
    await tester.tap(find.text('Trail ride').first);
    await tester.tap(find.text('Trail ride').first);
    await tester.pump();
    expect(
      log.lines().take(1),
      asLines(
        Commands.startCardio(
          before,
          const Activity('trail_ride', 'Trail ride'),
          now,
        ),
        now,
      ),
    );
    expect(alarms.prompts, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.text('Stop cardio'), findsOneWidget);
  });

  testWidgets('cardio.start: while lifting it reads Back to workout', (
    tester,
  ) async {
    var back = 0;
    await open(tester, lifting: true, onLifting: () => back++);
    expect(find.text('Quick start'), findsNothing);
    await tester.tap(find.text('Back to workout'));
    expect(back, 1);
  });

  testWidgets('cardio.sessions: rows, pace and the edit sheet', (tester) async {
    await open(tester);
    expect(find.text('Sessions'), findsOneWidget);
    expect(
      find.text('Tue, Mar 12, 7:10 AM · 3.11 mi · 9:01 /mi'),
      findsOneWidget,
    );
    expect(find.text('28 min'), findsOneWidget);
    await tapText(tester, 'Tue, Mar 12, 7:10 AM · 3.11 mi · 9:01 /mi');
    expect(find.text('Edit session'), findsOneWidget);
    expect(numberIn(tester, 'Distance in mi'), '3.11');
    expect(find.text('7.5'), findsOneWidget);
    expect(find.text('Easy loop'), findsOneWidget);
  });

  testWidgets('cardio.activities: recent, all, search and a typed one', (
    tester,
  ) async {
    final alarms = FakeAlarms();
    final log = await open(tester, alarms: alarms);
    await tester.tap(find.text('Start cardio'));
    await tester.pumpAndSettle();
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'trail');
    await tester.pumpAndSettle();
    expect(find.text('Trail ride'), findsNWidgets(3));
    await tester.enterText(find.byType(EditableText), 'Kayak polo');
    await tester.pumpAndSettle();
    expect(find.text('Add “Kayak polo”'), findsOneWidget);
    final before = log.state;
    await tester.tap(find.text('Add “Kayak polo”'));
    await tester.pumpAndSettle();
    expect(
      log.lines(),
      asLines(
        Commands.startCardio(before, Activities.typed('Kayak polo')!, now),
        now,
      ),
    );
  });

  testWidgets(
    'cardio.run: the clock counts from the start and freezes at Stop',
    (tester) async {
      var t = now;
      final start = now.plusSeconds(-(10 * 60 + 5));
      final log = Recorder.timed(() => t, [
        for (final e in cardioSeed) (now, e),
        (
          start,
          const CardioStart(
            entryId: 'c9',
            activity: 'running',
            name: 'Running',
          ),
        ),
      ]);
      await open(tester, log: log);
      expect(find.text('10:05'), findsOneWidget);
      expect(find.text('Started 2:56 PM'), findsOneWidget);
      t = t.plusSeconds(3);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:08'), findsOneWidget);
      await tester.tap(find.text('Stop cardio'));
      await tester.pumpAndSettle();
      expect(find.text('Save running session'), findsOneWidget);
      t = t.plusSeconds(30);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('10:08'), findsNWidgets(2));
      expect(find.text('10:38'), findsNothing);
    },
  );

  testWidgets('cardio.stop-sheet.duration: an 18 s session reads 18 sec, '
      'not a clock that could mean 18 minutes', (tester) async {
    await open(tester, log: running(now.plusSeconds(-18)));
    await tester.tap(find.text('Stop cardio'));
    await tester.pumpAndSettle();
    expect(find.text('18'), findsOneWidget);
    expect(find.text(' sec'), findsOneWidget);
    expect(find.text('0:18'), findsOneWidget);
  });

  testWidgets('cardio.stop-sheet: Save writes Kotlin stopCardio, once', (
    tester,
  ) async {
    final log = running(now.plusSeconds(-(41 * 60 + 30)));
    await open(tester, log: log);
    final before = log.state;
    await tester.tap(find.text('Stop cardio'));
    await tester.pumpAndSettle();
    expect(find.text('41:30'), findsNWidgets(2));
    expect(find.text(' min'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    expect(numberIn(tester, 'Distance in mi'), isEmpty);
    await tester.tap(find.bySemanticsLabel('Decrease duration'));
    await tester.pumpAndSettle();
    expect(find.text('40:30'), findsOneWidget);
    expect(find.text('41:30'), findsOneWidget);
    await typeNumber(tester, 'Distance in mi', '4.25');
    await tester.pumpAndSettle();
    final rpe = tester.getRect(find.byType(StepSlider).last);
    await tester.tapAt(rpe.centerRight - const Offset(14, 0));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsWidgets);
    await tester.enterText(find.byType(EditableText).last, '  Hills ');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save cardio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save cardio'));
    await tester.tap(find.text('Save cardio'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(
      log.lines(),
      asLines(
        Commands.stopCardio(before, now, 40 * 60 + 30, 6840, 10, '  Hills '),
        now,
      ),
    );
    expect(find.text('Start cardio'), findsOneWidget);
  });

  testWidgets('cardio.stop-sheet: on a just-stopped session + and − are '
      'dimmed at their limits and do nothing', (tester) async {
    final semantics = tester.ensureSemantics();
    final log = running(now.plusSeconds(-18));
    await open(tester, log: log);
    await tester.tap(find.text('Stop cardio'));
    await tester.pumpAndSettle();
    for (final label in ['Increase duration', 'Decrease duration']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        isSemantics(
          label: label,
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      await tester.tap(find.bySemanticsLabel(label), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('0:18'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('cardio.stop-sheet: + stops at now and − at one minute', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = running(now.plusSeconds(-150));
    await open(tester, log: log);
    await tester.tap(find.text('Stop cardio'));
    await tester.pumpAndSettle();
    bool enabled(String label) =>
        tester
            .getSemantics(find.bySemanticsLabel(label))
            .flagsCollection
            .isEnabled ==
        Tristate.isTrue;
    expect(enabled('Increase duration'), isFalse);
    expect(enabled('Decrease duration'), isTrue);
    await tester.tap(find.bySemanticsLabel('Decrease duration'));
    await tester.pumpAndSettle();
    expect(find.text('1:30'), findsOneWidget);
    expect(enabled('Increase duration'), isTrue);
    await tester.tap(find.bySemanticsLabel('Decrease duration'));
    await tester.pumpAndSettle();
    expect(find.text('1:00'), findsOneWidget);
    expect(enabled('Decrease duration'), isFalse);
    semantics.dispose();
  });

  testWidgets('cardio.activities: a new user sees Running, Walking and '
      'Cycling first, then A to Z; recent ones leave that list', (
    tester,
  ) async {
    await open(tester, seed: const []);
    await tester.tap(find.text('Start cardio'));
    await tester.pumpAndSettle();
    expect(find.text('Recent'), findsNothing);
    final common = find.text('Common');
    expect(common, findsOneWidget);
    final all = tester.getTopLeft(find.text('All')).dy;
    final ys = [
      for (final name in ['Running', 'Walking', 'Cycling'])
        tester.getTopLeft(find.text(name).first).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()));
    expect(ys.last, lessThan(all));
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    await tester.tap(find.text('Start cardio'));
    await tester.pumpAndSettle();
    expect(find.text('Recent'), findsOneWidget);
    expect(find.text('Common'), findsOneWidget);
    for (final name in ['Running', 'Walking', 'Cycling']) {
      expect(
        find.descendant(
          of: find.byType(ActivitiesScreen),
          matching: find.text(name),
        ),
        findsNWidgets(2),
        reason: name,
      );
    }
  });

  testWidgets('cardio.stop-sheet.a11y: the spoken labels', (tester) async {
    final semantics = tester.ensureSemantics();
    final log = running(now.plusSeconds(-600));
    await open(tester, log: log);
    await tester.tap(find.text('Stop cardio'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Distance in mi'), findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('^Change end time')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Change start time')), findsNothing);
    semantics.dispose();
  });

  testWidgets('cardio.stop-sheet.past: 30 minutes ending now, any day', (
    tester,
  ) async {
    final asked = <LocalTime>[];
    final log = await open(
      tester,
      pickTime: picks((hour: 6, minute: 5), asked),
    );
    final before = log.state;
    await tapText(tester, 'Log past session');
    await tester.enterText(find.byType(EditableText).last, 'Rowing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rowing machine'));
    await tester.pumpAndSettle();
    expect(find.text('Log past session'), findsWidgets);
    expect(find.text('30:00'), findsOneWidget);
    expect(find.text('2:37'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Change start time')));
    await tester.pumpAndSettle();
    expect(asked.single, (hour: 14, minute: 37));
    await tester.tap(find.bySemanticsLabel(RegExp('^Change activity')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Walking');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walking').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Walking'), findsOneWidget);
    await tester.ensureVisible(find.text('Save cardio'));
    await tester.tap(find.text('Save cardio'));
    await tester.pumpAndSettle();
    final start = Stamp(today.minusDays(1), 6 * 3600 + 5 * 60, now.offset);
    expect(
      log.lines(),
      asLines(
        Commands.logCardio(
          before,
          null,
          Activities.of('walking')!,
          start,
          1800,
          null,
          null,
          '',
          now,
        ),
        now,
      ),
    );
  });

  testWidgets('cardio.stop-sheet.past: Day after stops at today', (
    tester,
  ) async {
    await open(tester);
    await tapText(tester, 'Log past session');
    await tester.enterText(find.byType(EditableText).last, 'Rowing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rowing machine'));
    await tester.pumpAndSettle();
    final after = tester.widget<MiniStep>(
      find.ancestor(
        of: find.bySemanticsLabel('Day after'),
        matching: find.byType(MiniStep),
      ),
    );
    expect(after.enabled, isFalse);
  });

  testWidgets('cardio.stop-sheet.time-pickers: an end before the start is the '
      'next day', (tester) async {
    final log = await open(tester, pickTime: picks((hour: 0, minute: 30)));
    final before = log.state;
    await tapText(tester, 'Log past session');
    await tester.enterText(find.byType(EditableText).last, 'Rowing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rowing machine'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Change end time')));
    await tester.pumpAndSettle();
    expect(find.text('9:53:00'), findsOneWidget);
    await tester.ensureVisible(find.text('Save cardio'));
    await tester.tap(find.text('Save cardio'));
    await tester.pumpAndSettle();
    final start = Stamp(today.minusDays(1), 14 * 3600 + 37 * 60, now.offset);
    expect(
      log.lines(),
      asLines(
        Commands.logCardio(
          before,
          null,
          Activities.of('rowing_machine')!,
          start,
          durationEndingAt(start, 0, 30, 86400),
          null,
          null,
          '',
          now,
        ),
        now,
      ),
    );
  });

  testWidgets('cardio.stop-sheet.delete: Delete cardio asks, then clears', (
    tester,
  ) async {
    final log = await open(tester);
    final before = log.state;
    await tapText(tester, 'Thu, Mar 14, 6:45 AM');
    await tester.ensureVisible(find.bySemanticsLabel('Delete cardio'));
    await tester.tap(find.bySemanticsLabel('Delete cardio'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Delete this session?'), findsOneWidget);
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();
    expect(log.lines(), asLines(Commands.clearCardio(before, 'c5'), now));
    expect(find.text('Thu, Mar 14, 6:45 AM'), findsNothing);
  });

  /// Deletes the session that started at 7:10 AM, the one with every field.
  Future<void> deleteFull(WidgetTester tester) async {
    await tester.tap(find.textContaining('7:10 AM'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.bySemanticsLabel('Delete cardio'));
    await tester.tap(find.bySemanticsLabel('Delete cardio'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();
  }

  testWidgets('cardio delete: Undo puts the session back, every field as it '
      'was, and a session started meanwhile runs on', (tester) async {
    (String, String, String, String, int, int?, double?, String?) fields(
      Recorder log,
    ) {
      final c = log.state.cardio['c4']!;
      return (
        c.id,
        c.activity,
        c.name,
        c.startedAt.format(),
        c.durationSec,
        c.distanceM,
        c.rpe,
        c.notes,
      );
    }

    final log = await open(tester);
    final was = fields(log);
    await deleteFull(tester);
    expect(log.state.cardio.containsKey('c4'), isFalse);
    expect(find.text('Deleted session'), findsOneWidget);
    await tester.tap(find.text('Trail ride').first);
    await tester.pumpAndSettle();
    expect(find.text('Stop cardio').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(fields(log), was);
    expect(log.state.cardioActive?.activity, 'trail_ride');
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('cardio delete: Undo goes away after 8 seconds', (tester) async {
    final log = await open(tester);
    await deleteFull(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Undo').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(log.state.cardio.containsKey('c4'), isFalse);
  });

  testWidgets('cardio delete: a double tap on Delete cardio only asks', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.tap(find.textContaining('7:10 AM'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.bySemanticsLabel('Delete cardio'));
    await tester.tap(find.bySemanticsLabel('Delete cardio'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();
    expect(log.calls, isEmpty);
    expect(find.text('Delete this session?'), findsOneWidget);
  });

  testWidgets('cardio edit: an unchanged Save writes nothing new', (
    tester,
  ) async {
    final log = await open(tester);
    await tapText(tester, 'Thu, Mar 14, 6:45 AM');
    await tester.ensureVisible(find.text('Save cardio'));
    await tester.tap(find.text('Save cardio'));
    await tester.pumpAndSettle();
    expect(log.lines(), isEmpty);
  });

  testWidgets('sheets.cardio-discard: Discard clears the running session', (
    tester,
  ) async {
    final log = running(now.plusSeconds(-300));
    await open(tester, log: log);
    final before = log.state;
    await tester.tap(find.bySemanticsLabel('Discard cardio'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Discard this session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(log.calls, isEmpty);
    await tester.tap(find.bySemanticsLabel('Discard cardio'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Discard session'));
    await tester.pumpAndSettle();
    expect(log.lines(), asLines(Commands.clearCardio(before, 'c9'), now));
  });

  testWidgets('a dropped second tap does nothing more', (tester) async {
    final log = await open(tester);
    log.dropping = true;
    await tester.tap(find.text('Trail ride').first);
    await tester.pumpAndSettle();
    expect(log.calls, isEmpty);
    expect(find.text('Start cardio'), findsOneWidget);
    await wait410(tester);
  });

  test('cardio math matches the Kotlin helpers', () {
    expect(distanceValue(5, DistanceUnit.mi), '5.0');
    expect(distanceValue(3.12, DistanceUnit.mi), '3.12');
    expect(distanceValue(1500, DistanceUnit.yd), '1,500');
    expect(distanceText(5000, DistanceUnit.mi), '3.11 mi');
    expect(distanceText(1509, DistanceUnit.yd), '1,650 yd');
    expect(cardioPace('running', DistanceUnit.mi, 5000, 1680), '9:01 /mi');
    expect(cardioPace('cycling', DistanceUnit.mi, 24140, 3720), '14.5 mph');
    expect(cardioPace('swimming', DistanceUnit.yd, 1509, 2460), '2:29 /100 yd');
    expect(cardioPace('rowing', DistanceUnit.m, 2000, 480), '2:00 /500 m');
    expect(distanceMax(DistanceUnit.mi, null, 0), 10);
    expect(distanceMax(DistanceUnit.mi, 24140, 0), closeTo(18.0, 1e-9));
    expect(distanceMax(DistanceUnit.m, null, 12000), 12000);
    final start = Stamp(today, 23 * 3600 + 10 * 60 + 15, now.offset);
    expect(durationEndingAt(start, 0, 20, 86400), 70 * 60);
    expect(durationEndingAt(start, 23, 10, 86400), 86400);
    expect(durationEndingAt(start, 23, 10, 30), 30);
    expect(
      cardioSheetTitle(CardioDraft(CardioRun('x', 'hiit', 'HIIT', now), 60)),
      'Save HIIT session',
    );
  });
}
