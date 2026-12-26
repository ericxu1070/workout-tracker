import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/week_numbers.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

Future<void> show(WidgetTester tester, AppState state, {MuscleView? view}) =>
    pumpWhole(tester, home(state, view: view ?? MuscleView.sets), 360);

Finder said(String label) => find.bySemanticsLabel(label);

AppState after(AppState s, List<Event> events) =>
    events.fold(s, (s, e) => s.apply(Entry(0, now, e)));

/// [child] under an overlay, for the sheets it opens.
Widget sheets(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Overlay(initialEntries: [OverlayEntry(builder: (_) => child)]),
);

void main() {
  setUp(taps.clear);

  testWidgets('the date is the large title, the streak beside it', (
    tester,
  ) async {
    await show(tester, demo);
    expect(find.text('Thursday'), findsOneWidget);
    expect(find.text('March 14'), findsOneWidget);
    final days = streak(demo, const [], now.toLocalDate()).days;
    expect(days, 25);
    expect(find.text('25 day streak'), findsOneWidget);
  });

  testWidgets('a tap on the streak says what today still needs, and each row '
      'opens where it is logged', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (row, tap) in [
      ('Meal', 'Meals'),
      ('Water', 'Water'),
      ('Weigh-in', 'Weigh-in'),
    ]) {
      taps.clear();
      await pumpWhole(tester, sheets(home(AppState())), 360);
      expect(
        tester.getSemantics(
          said('No streak yet. Needs meal, water, weigh-in.'),
        ),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(find.text('No streak yet'));
      await tester.pumpAndSettle();
      final sheet = find.byType(Sheet);
      expect(
        tester.widget<SheetTitle>(find.byType(SheetTitle)).title,
        'Today still needs',
      );
      expect(find.semantics.byLabel(row), findsOneWidget);
      await tester.tap(find.descendant(of: sheet, matching: find.text(row)));
      await tester.pumpAndSettle();
      expect(taps, [tap]);
      expect(find.text('Today still needs'), findsNothing);
    }
    semantics.dispose();
  });

  testWidgets('a tap on the streak of a day with nothing left says today '
      'counts', (tester) async {
    expect(streak(demo, const [], now.toLocalDate()).today.done, isTrue);
    await pumpWhole(tester, sheets(home(demo)), 360);
    await tester.tap(find.text('25 day streak'));
    await tester.pumpAndSettle();
    expect(find.text('Today counts'), findsOneWidget);
  });

  testWidgets('today counts the meals passed in, and not an estimate whose '
      'photo is gone', (tester) async {
    expect(demo.foodEstimates, isNotEmpty);
    await show(tester, demo);
    expect(find.text('No meals yet'), findsOneWidget);
    final meals = [now.plusSeconds(-3600)];
    await pumpWhole(tester, home(demo, meals: meals), 360);
    expect(find.text('25 day streak'), findsOneWidget);
    expect(find.text('1\u00a0meal'), findsOneWidget);
  });

  testWidgets('today\'s card names the next workout, its lifts and muscles, '
      'and Start calls back', (tester) async {
    await show(tester, demo);
    final day = demo.nextDay;
    expect(find.text('Next workout'), findsOneWidget);
    expect(find.text(day.title), findsOneWidget);
    expect(
      find.text(demo.exercisesOf(day).map((e) => e.name).join(', ')),
      findsOneWidget,
    );
    expect(find.textContaining('Hamstrings'), findsOneWidget);
    await tester.tap(find.text('Start workout'));
    expect(taps, ['Start']);
  });

  testWidgets('after a workout today it reads Done for today and offers '
      'Train again', (tester) async {
    final done = fold(demoLog(now, trainedToday: true));
    await show(tester, done);
    expect(find.text('Done for today'), findsOneWidget);
    expect(find.text('Start workout'), findsNothing);
    expect(find.textContaining(' · 11\u00a0sets'), findsOneWidget);
    await tester.tap(find.text('Train again'));
    expect(taps, ['Start']);
  });

  testWidgets('Upcoming sits under today\'s workout, names the one after it, '
      'and opens Upcoming (ADR 112)', (tester) async {
    await show(tester, fold(demoLog(now)));
    final today = tester.getRect(find.text('Start workout'));
    final row = tester.getRect(find.text('Upcoming'));
    expect(row.top, greaterThan(today.bottom));
    expect(find.textContaining(RegExp(r'^Then Workout ')), findsOneWidget);
    await tester.tap(find.text('Upcoming'));
    expect(taps, ['Upcoming']);
  });

  testWidgets('Done for today names the workout and counts a quick log '
      'apart, since a quick log is not a workout', (tester) async {
    final done = after(fold(demoLog(now, trainedToday: true)), [
      ...Commands.quickLog(
        fold(demoLog(now, trainedToday: true)),
        'Push-up',
        3,
        10,
        null,
        now,
      ),
    ]);
    final title = done.workoutsOn(now.toLocalDate()).single.title;
    await show(tester, done);
    expect(find.text('Done for today'), findsOneWidget);
    expect(
      find.text('$title · 11\u00a0sets · 1\u00a0quick\u00a0log'),
      findsOneWidget,
    );
  });

  testWidgets('a quick log alone leaves the next workout to start', (
    tester,
  ) async {
    final quick = after(
      demo,
      Commands.quickLog(demo, 'Push-up', 3, 10, null, now),
    );
    await show(tester, quick);
    expect(find.text('Done for today'), findsNothing);
    expect(find.text('Next workout'), findsOneWidget);
    expect(find.text('Start workout'), findsOneWidget);
  });

  testWidgets('the weigh-in row shows the day\'s first weigh-in, as every '
      'other screen counts it', (tester) async {
    final later = after(demo, [
      ...Commands.logBodyWeight(demo, null, now.plusSeconds(60), 180.4),
    ]);
    expect(later.dailyBodyWeight()[now.toLocalDate()], 182.2);
    await show(tester, later);
    expect(find.text('182.2\u00a0lb'), findsOneWidget);
    expect(find.text('180.4\u00a0lb'), findsNothing);
  });

  testWidgets('Cardio\'s card writes its minutes as the Cardio page does', (
    tester,
  ) async {
    final ran = after(demo, [
      ...Commands.logCardio(
        demo,
        null,
        Activities.of('running')!,
        now.plusSeconds(-600),
        18,
        null,
        null,
        null,
        now,
      ),
    ]);
    await show(tester, ran);
    expect(find.text('${Fmt.minutes(18)} this week'), findsOneWidget);
    expect(Fmt.minutes(18), '<1 min');
  });

  testWidgets('an open workout offers Resume workout', (tester) async {
    final open = fold([
      ...demoLog(now),
      LogCodec.encode(
        Entry(
          9999,
          now,
          const SessionStart(sessionId: 'open', program: 'gzclp', day: 'B2'),
        ),
      ),
    ]);
    await show(tester, open);
    expect(find.text('Workout in progress'), findsOneWidget);
    expect(find.text('Start workout'), findsNothing);
    await tester.tap(find.text('Resume workout'));
    expect(taps, ['Start']);
  });

  testWidgets('the week strip runs Monday to Sunday, filled on trained days', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, demo);
    expect(said('Monday, trained'), findsOneWidget);
    expect(said('Tuesday, not trained'), findsOneWidget);
    expect(said('Wednesday, trained'), findsOneWidget);
    expect(said('Thursday, today, not trained'), findsOneWidget);
    expect(said('Sunday, ahead'), findsOneWidget);
    for (final d in ['11', '12', '13', '14', '15', '16', '17']) {
      expect(find.text(d), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('a trained today keeps its number on its fill and a gap inside '
      'its ring at 320 dp and 200% text', (tester) async {
    final state = fold(demoLog(now, trainedToday: true));
    await tester.pumpWidget(home(state, width: 320, scale: 2));
    final p = Palettes.of(true, Tint.iris);
    final fill = tester.getRect(
      find
          .ancestor(
            of: find.text('14'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is ShapeDecoration &&
                  (w.decoration as ShapeDecoration).color == p.trained,
            ),
          )
          .first,
    );
    final ring = tester.getRect(
      find
          .ancestor(of: find.text('14'), matching: find.byType(Container))
          .first,
    );
    final number = tester.getRect(find.text('14'));
    expect(ring.width - fill.width, 4 * Sizes.focusRing);
    expect(number.width, lessThanOrEqualTo(fill.width * 0.85 + 0.01));
    expect(number.center.dx, moreOrLessEquals(fill.center.dx, epsilon: 0.1));
  });

  testWidgets('this week\'s numbers: sets, volume, PRs and days against the '
      'plan, GZCLP 3 a week', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, demo);
    final n = demo.weekNumbers(now.toLocalDate());
    expect(n.sets, 22);
    expect(said('Sets: 22'), findsOneWidget);
    expect(
      said('Volume: ${thousands(n.volume.round())}\u00a0lb'),
      findsOneWidget,
    );
    expect(said('PRs: ${n.records}'), findsOneWidget);
    expect(demo.program.id, 'gzclp');
    expect(said('Days trained: 2 of\u00a03'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Days trained counts against the workouts a week the setup '
      'planned', (tester) async {
    final semantics = tester.ensureSemantics();
    final planned = demo.apply(
      Entry(
        demo.lastSeq + 1,
        now,
        const ProgramChosen(program: 'gzclp', perWeek: 2),
      ),
    );
    await show(tester, planned);
    expect(said('Days trained: 2 of\u00a02'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Muscles switches between Sets, Recovery and Untrained', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, demo);
    expect(said('0 to 10\u00a0sets'), findsOneWidget);
    expect(find.text('Front and side delts'), findsOneWidget);
    await tester.tap(find.text('Recovery').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(said('100% to 0% recovered'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('0% recovered'), findsOneWidget);
    expect(find.textContaining('back in ~'), findsOneWidget);
    await tester.tap(find.text('Untrained').first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(said('Today to 14 days or more'), findsOneWidget);
    expect(find.text('Calves'), findsNWidgets(2));
    expect(find.text('6\u00a0days'), findsOneWidget);
    expect(find.text('No sets yet'), findsNWidgets(2));
    semantics.dispose();
  });

  testWidgets('the year chart says its workout days and opens on this week, '
      'scrolling where a year does not fit', (tester) async {
    final semantics = tester.ensureSemantics();
    final today = now.toLocalDate();
    final days = demo
        .dailySeconds(now)
        .entries
        .where((e) => YearView.lifting.minutes(e.value) > 0)
        .where((e) => !e.key.isBefore(yearStart(today)))
        .where((e) => !e.key.isAfter(today))
        .length;
    expect(days, 11);
    for (final width in [320.0, 360.0]) {
      await pumpWhole(tester, home(demo, width: width), width);
      expect(
        said('Past year: ${plural(days, 'day')} with a workout'),
        findsOneWidget,
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(YearChart),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scroll.position.pixels, 0, reason: '$width');
      expect(scroll.position.maxScrollExtent, greaterThan(0), reason: '$width');
    }
    await pumpWhole(tester, home(demo, width: 1000), 1000);
    expect(
      find.descendant(
        of: find.byType(YearChart),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
    );
    await show(tester, AppState());
    expect(said('Past year: 0\u00a0days with a workout'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('today\'s tracking shows the weigh-in, water and meals and '
      'each calls back', (tester) async {
    await pumpWhole(
      tester,
      home(demo, meals: [now.plusSeconds(-3600), now.plusSeconds(-60)]),
      360,
    );
    expect(find.text('182.2\u00a0lb'), findsOneWidget);
    expect(find.text('1,000 of 2,500\u00a0ml'), findsOneWidget);
    expect(find.text('2\u00a0meals'), findsOneWidget);
    for (final row in ['Weigh-in', 'Water', 'Meals']) {
      await tester.tap(find.text(row));
    }
    expect(taps, ['Weigh-in', 'Water', 'Meals']);
  });

  testWidgets('Stretching and Cardio are two cards, each calling back', (
    tester,
  ) async {
    await show(tester, demo);
    expect(find.text('10 min this week'), findsOneWidget);
    expect(find.text('No cardio yet this week'), findsOneWidget);
    await tester.tap(find.text('Stretching').last);
    await tester.tap(find.text('Cardio').last);
    expect(taps, ['Stretching', 'Cardio']);
  });

  testWidgets('the tab bar draws four tabs and the Track button', (
    tester,
  ) async {
    await show(tester, demo);
    final semantics = tester.ensureSemantics();
    for (final t in ['Home', 'Progress', 'Exercises', 'Account', 'Track']) {
      expect(said(t), findsOneWidget, reason: t);
    }
    await tester.tap(said('Track'));
    await tester.tap(said('Progress'), warnIfMissed: false);
    semantics.dispose();
    expect(taps, ['Track', 'Progress']);
  });

  testWidgets('Track takes taps to its 64 dp edge, and the pill dragged onto '
      'it picks no tab', (tester) async {
    await show(tester, demo);
    final track = tester.getRect(find.bySemanticsLabel('Track'));
    expect(track.width, 64);
    await tester.tapAt(track.centerLeft + const Offset(2, 0));
    await tester.pumpAndSettle();
    expect(taps, ['Track']);
    final home = tester.getCenter(find.text('Home').first);
    await tester.timedDragFrom(
      home,
      Offset(track.center.dx - home.dx, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(taps.where((t) => t != 'Home' && t != 'Track'), isEmpty);
  });

  testWidgets('an empty log reads No X yet everywhere', (tester) async {
    final empty = AppState();
    await show(tester, empty);
    for (final text in [
      'No streak yet',
      'Next workout',
      'No workouts yet this week',
      'No sets yet this week',
      'No weigh-in yet',
      'No water yet',
      'No meals yet',
      'No stretching yet this week',
      'No cardio yet this week',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    for (final view in [MuscleView.recovery, MuscleView.untrained]) {
      await show(tester, empty, view: view);
      expect(find.text('No sets yet'), findsOneWidget, reason: view.label);
    }
  });

  testWidgets('a two-year log shows the same week as a short one', (
    tester,
  ) async {
    final long = fold(demoLog(now, weeks: 104));
    expect(long.sessions.length, greaterThan(300));
    await show(tester, long);
    final n = long.weekNumbers(now.toLocalDate());
    expect(n.sets, demo.weekNumbers(now.toLocalDate()).sets);
    expect(find.text('Done for today'), findsNothing);
  });
}
