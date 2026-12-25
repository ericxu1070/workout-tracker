import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/components.dart';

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
}
