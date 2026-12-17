import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/history/charts.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/log/week.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'fixtures.dart';

final opened = <String>[];
final lifts = <String>[];

Widget historyOf(Recorder r, FakePick pick) => Live(
  r,
  (s) => HistoryScreen(
    state: s,
    now: () => now,
    apply: r.apply,
    pickTime: pick.call,
    onOpen: opened.add,
    onExercise: lifts.add,
  ),
);

Future<void> showHistory(
  WidgetTester tester,
  Recorder r, {
  FakePick? pick,
  String view = 'Week',
}) async {
  surface(tester, 360, 2400);
  await tester.pumpWidget(app(historyOf(r, pick ?? FakePick(null))));
  await tester.pumpAndSettle();
  if (view != 'Week') {
    await tester.tapAt(tester.getCenter(find.text(view).first));
    await tester.pumpAndSettle();
  }
}

var backs = 0;

Widget sessionOf(Recorder r, String id, FakePick pick) => Live(
  r,
  (s) => SessionScreen(
    state: s,
    session:
        s.sessions.where((x) => x.id == id).firstOrNull ??
        s.oneOffs[id] ??
        s.sessions.first,
    apply: r.apply,
    pickTime: pick.call,
    onBack: () => backs++,
    onExercise: lifts.add,
    today: now.date,
  ),
);

Future<void> showSession(
  WidgetTester tester,
  Recorder r,
  String id, {
  FakePick? pick,
}) async {
  surface(tester, 360, 800);
  await tester.pumpWidget(app(sessionOf(r, id, pick ?? FakePick(null))));
  await tester.pumpAndSettle();
}

Finder row(String text) => find.ancestor(
  of: find.text(text).first,
  matching: find.byType(SwipeToDelete),
);

void main() {
  setUp(() {
    opened.clear();
    lifts.clear();
    backs = 0;
  });

  testWidgets('history.screen: titled Progress like its tab (W6); Week, '
      'Month and All switch the pages', (tester) async {
    await showHistory(tester, recorder());
    expect(find.text('Progress'), findsOneWidget);
    expect(find.text('History'), findsNothing);
    expect(find.text('This week'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('Month').first));
    await tester.pumpAndSettle();
    expect(find.text('March 2030'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('All').first));
    await tester.pumpAndSettle();
    expect(find.text('Search workouts'), findsOneWidget);
  });

  testWidgets('history.week.totals: each change has a sign and says what it '
      'is against, zero included', (tester) async {
    final r = recorder();
    await showHistory(tester, r);
    final w = r.state.week(now.date.monday);
    final lift = minutesChange(w.gymSec, w.prevGymSec);
    expect(lift, matches(RegExp('^[+−]')));
    expect(find.text('$lift vs week before'), findsOneWidget);
    final changes = tester
        .widgetList<Txt>(find.byType(Txt))
        .map((t) => t.text)
        .where((t) => t.endsWith(' vs week before'))
        .toList();
    expect(changes.length, greaterThanOrEqualTo(3));
    for (final c in changes) {
      expect(c, matches(RegExp('^[+−±]')));
    }
    expect(vsWeekBefore(signedMinutes(0)), '±0 min vs week before');
    expect(vsWeekBefore(signedMinutes(29)), '±0 min vs week before');
    expect(vsWeekBefore(signedMinutes(-150)), '−2 min vs week before');
    expect(find.text('Change from the week before'), findsNothing);
  });

  testWidgets('history.week.nav: Week before, then back to this week', (
    tester,
  ) async {
    await showHistory(tester, recorder());
    await tester.tap(find.bySemanticsLabel('Week before'));
    await tester.pumpAndSettle();
    expect(find.text('Last week'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Week after'));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets('history.month.grid: Previous month and the month numbers', (
    tester,
  ) async {
    await showHistory(tester, recorder(), view: 'Month');
    expect(find.text('Sessions'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('February 2030'), findsOneWidget);
  });

  testWidgets('history.month.average: a kind with nothing this month says '
      'No X yet, the house wording for missing data', (tester) async {
    await showHistory(tester, empty(), view: 'Month');
    expect(find.text('None'), findsNothing);
    for (final t in [
      'No workouts yet',
      'No sessions yet',
      'No stretches yet',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
  });

  testWidgets('history.all.empty', (tester) async {
    await showHistory(tester, empty(), view: 'All');
    expect(find.text('No workouts yet'), findsOneWidget);
    expect(
      find.text('Workouts and cardio show up here once you finish them.'),
      findsOneWidget,
    );
    expect(find.text('Search workouts'), findsNothing);
  });

  testWidgets('history.all.average and history.all.list', (tester) async {
    final r = recorder();
    await showHistory(tester, r, view: 'All');
    final workouts = r.state.sessions.where((s) => !s.quick).length;
    expect(
      find.text(
        workouts > 16 ? 'average of the last 16 workouts' : 'average workout',
      ),
      findsOneWidget,
    );
    final cardio = r.state.cardio.length;
    expect(
      find.text('$workouts workouts · 1 quick log · $cardio cardio sessions'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^$workouts workouts')),
      findsOneWidget,
    );
    await tester.tap(find.textContaining('Push-up').first);
    await tester.pumpAndSettle();
    expect(opened, [r.state.oneOffs.keys.single]);
  });

  testWidgets('history.all.search: exercise, cardio name, and no match', (
    tester,
  ) async {
    final r = recorder();
    await showHistory(tester, r, view: 'All');
    final field = find.byType(EditableText);
    await tester.enterText(field, 'running');
    await tester.pumpAndSettle();
    expect(
      find.text('${r.state.cardio.length} cardio sessions'),
      findsOneWidget,
    );
    await tester.enterText(field, 'push ups');
    await tester.pumpAndSettle();
    expect(find.text('1 quick log'), findsOneWidget);
    await tester.enterText(field, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No workouts match “zzz”'), findsOneWidget);
  });

  testWidgets('history.all.swipe-delete and sheets.delete.no-undo: writes '
      'what Commands.delete does, with no undo', (tester) async {
    final r = recorder();
    await showHistory(tester, r, view: 'All');
    final before = r.state;
    final id = before.oneOffs.keys.single;
    await swipe(tester, row(before.oneOffs[id]!.title));
    expect(find.text('Delete this workout?'), findsOneWidget);
    await tester.tap(find.text('Delete workout'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.delete(before, WorkoutDeletion(id)), now),
    );
    expect(find.text('Deleted session'), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('a cardio delete from All undoes to the same history', (
    tester,
  ) async {
    final s = seed();
    final r = recorder(s);
    final was = history(s, r);
    await showHistory(tester, r, view: 'All');
    final before = r.state;
    final run = before.cardio.values.reduce(
      (a, b) => a.startedAt.isAfter(b.startedAt) ? a : b,
    );
    await swipe(tester, row(run.name));
    expect(find.text('Delete this session?'), findsOneWidget);
    await tester.tap(find.text('Delete session'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.delete(before, CardioDeletion(run.id)), now),
    );
    expect(r.state.cardio.containsKey(run.id), isFalse);
    expect(find.text('Deleted session'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(history(s, r), was);
  });

  testWidgets('a cardio edit saves what Commands.logCardio does', (
    tester,
  ) async {
    final r = recorder();
    await showHistory(tester, r, view: 'All');
    final before = r.state;
    final run = before.cardio.values.reduce(
      (a, b) => a.startedAt.isAfter(b.startedAt) ? a : b,
    );
    await tester.tap(find.text(run.name).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save cardio'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(
        Commands.logCardio(
          before,
          run.id,
          Activity(run.activity, run.name),
          run.startedAt,
          run.durationSec,
          run.distanceM,
          run.rpe,
          run.notes,
          now,
        ),
        now,
      ),
    );
  });

  testWidgets('session.screen: Duration, and the time sheet edits the start', (
    tester,
  ) async {
    final r = recorder();
    final pick = FakePick((hour: 5, minute: 30));
    await showSession(tester, r, 'run1', pick: pick);
    final before = r.state;
    final s = before.sessions.firstWhere((x) => x.id == 'run1');
    expect(find.text('Duration'), findsOneWidget);
    expect(find.text('6:00 AM – 7:00 AM'), findsNothing);
    await tester.tap(find.text('Duration'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('Change start time')));
    await tester.pumpAndSettle();
    expect(pick.asked, [(hour: 6, minute: 0)]);
    await tester.tap(find.text('Save duration'));
    await tester.pumpAndSettle();
    final start = Stamp(
      s.startedAt.date,
      5 * 3600 + 30 * 60,
      s.startedAt.offset,
    );
    expect(
      r.lines(),
      asLines(Commands.editSession(before, 'run1', 5400, start), now),
    );
  });

  testWidgets('the time sheet edits the end, and keeps the start', (
    tester,
  ) async {
    final r = recorder();
    await showSession(tester, r, 'run1', pick: FakePick((hour: 6, minute: 45)));
    final before = r.state;
    final s = before.sessions.firstWhere((x) => x.id == 'run1');
    await tester.tap(find.text('Duration'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('Change end time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save duration'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.editSession(before, 'run1', 2700, s.startedAt), now),
    );
  });

  testWidgets('session.left-running: red at 15 minutes or more', (
    tester,
  ) async {
    await showSession(tester, recorder(), 'run1');
    expect(find.text('After the last set'), findsOneWidget);
    final red = RepsilonTheme.of(
      tester.element(find.text('After the last set')),
    ).red;
    final after = tester.widget<Txt>(
      find.ancestor(of: find.text('51 min'), matching: find.byType(Txt)),
    );
    expect(after.color, red);
  });

  testWidgets('session.sets: alike sets fold, and open to each set', (
    tester,
  ) async {
    await showSession(tester, recorder(), 'run1');
    expect(find.text('Overhead press · T1 5×3'), findsOneWidget);
    expect(find.text('2 × 3 at 95 lb'), findsOneWidget);
    expect(find.text('Set 2').hitTestable(), findsNothing);
    await tester.tap(find.text('2 × 3 at 95 lb'));
    await tester.pumpAndSettle();
    expect(find.text('Set 2'), findsOneWidget);
    expect(find.text('4:00 rest'), findsOneWidget);
  });

  testWidgets('session.top-sets: one row per lift, a tap opens it', (
    tester,
  ) async {
    await showSession(tester, recorder(), 'top1');
    expect(find.text('After the last set'), findsNothing);
    expect(find.text('245 lb × '), findsOneWidget);
    await tester.tap(find.text('Squat'));
    await tester.pumpAndSettle();
    expect(lifts, ['squat']);
  });

  testWidgets('session.swipe-delete: the only exercise leaves the page', (
    tester,
  ) async {
    final r = recorder();
    await showSession(tester, r, 'run1');
    final before = r.state;
    await swipe(
      tester,
      find.ancestor(
        of: find.text('2 × 3 at 95 lb'),
        matching: find.byType(SwipeToDelete),
      ),
    );
    expect(
      find.text('Delete Overhead press from this workout?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete exercise'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(
        Commands.delete(before, ExerciseDeletion('run1', 'ohp', 't1')),
        now,
      ),
    );
    expect(backs, 1);
  });

  testWidgets('charts.a11y: the bars read as one sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    await showHistory(tester, recorder(), view: 'All');
    final chart = tester.getSemantics(
      find
          .descendant(
            of: find.byType(ChartPick),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(
      chart.label,
      matches(RegExp(r'^\d+ workouts, \w+.\d+ to \w+.\d+, .* latest ')),
    );
    expect(chart.getSemanticsData().customSemanticsActionIds, hasLength(2));
    semantics.dispose();
  });

  testWidgets('shell.pages-spring: a tap on the switch springs the pages '
      'there in 200 ms; a swipe settles on the same spring', (tester) async {
    await showHistory(tester, recorder());
    final pages = tester.widget<PageView>(find.byType(PageView));
    expect(pages.physics, isA<SpringPages>());
    expect(
      (pages.physics! as SpringPages).spring.stiffness,
      Motion.pages.stiffness,
    );
    await tester.tapAt(tester.getCenter(find.text('Month').first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(pages.controller!.page, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(pages.controller!.page, 1);
  });

  testWidgets('shell.pages-hold: a swiped row holds the pages and dims the '
      'header, where a tap only closes it', (tester) async {
    final r = recorder();
    await showHistory(tester, r, view: 'All');
    final before = r.state;
    final id = before.oneOffs.keys.single;
    double dim() => tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byWidgetPredicate(
                  (w) => w is ColoredBox && w.child == null,
                ),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    expect(dim(), 0);
    await swipe(tester, row(before.oneOffs[id]!.title));
    expect(find.text('Delete this workout?'), findsOneWidget);
    expect(dim(), 1);
    PageView pages() => tester.widget<PageView>(find.byType(PageView));
    expect(pages().physics, isA<NeverScrollableScrollPhysics>());
    await tester.tapAt(tester.getCenter(find.text('Week').first));
    await tester.pumpAndSettle();
    expect(find.text('Delete this workout?'), findsNothing);
    expect(pages().controller!.page, 2);
    expect(pages().physics, isA<SpringPages>());
    expect(dim(), 0);
    expect(r.lines(), isEmpty);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(pages().controller!.page, 1);
  });
}
