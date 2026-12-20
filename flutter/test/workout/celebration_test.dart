import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/workout/format.dart';

import 'flow_test.dart' show logSet, mixed;
import 'harness.dart';

/// A GZCLP log with one finished workout of every lift at 50 lb, and the
/// next one started: a heavier set of a lift done before is a record.
Host lifted() {
  final h = gzclp();
  void weigh() {
    for (
      var ex = Commands.missingWeight(h.state);
      ex != null;
      ex = Commands.missingWeight(h.state)
    ) {
      h.seed(Commands.startingWeight(h.state, ex, 50));
    }
  }

  for (var k = 0; k < 4; k++) {
    weigh();
    final next = h.state.exercisesOf(h.state.nextDay);
    if (next.any((e) => h.state.pastBest(e.id) != null)) break;
    h.seed(Commands.start(h.state, h.clock));
    for (final ex in h.state.sessionExercises()) {
      h.seed(
        Commands.logSet(
          h.state,
          ex,
          1,
          ex.scheme.reps,
          50,
          h.clock,
          h.restTargets,
        ),
      );
    }
    h.wait(2400);
    h.seed(Commands.end(h.state, h.clock, null));
    h.wait(2 * 86400);
  }
  weigh();
  h.seed(Commands.start(h.state, h.clock));
  return h;
}

Streak streakOf(int days, Day through, {bool workout = false}) =>
    Streak(days, DayNeeds(through, true, true, true, workout), null);

final day = Day(2030, 3, 29);

Future<void> stage(WidgetTester tester, Host h, {bool still = false}) => tester
    .pumpWidget(page(h, (context) => const SizedBox.expand(), still: still));

void main() {
  test('a milestone plays once across launches', () {
    final seen = CelebrationPrefs(MemoryStore());
    final a = Celebrations(seen);
    a.streak(streakOf(6, day));
    expect(a.queue, isEmpty);
    a.streak(streakOf(7, day));
    a.streak(streakOf(7, day));
    expect(a.queue, [const MilestoneCelebration(7, 0, '2030-03-29:7')]);
    final b = Celebrations(seen);
    b.streak(streakOf(7, day));
    expect(b.queue, hasLength(1));
    b.started(b.queue.first);
    expect(seen.milestone, '2030-03-29:7');
    b.finished(b.queue.first);
    final c = Celebrations(seen);
    c.streak(streakOf(7, day));
    expect(c.queue, isEmpty);
    c.streak(streakOf(14, day.plusDays(7)));
    expect((c.queue.single as MilestoneCelebration).step, 1);
    c.started(c.queue.single);
    c.finished(c.queue.single);
    final d = Celebrations(seen);
    d.streak(streakOf(7, day.plusDays(7)));
    expect(d.queue, isEmpty);
    d.streak(streakOf(14, day.plusDays(14)));
    expect(d.queue, isEmpty);
    d.streak(streakOf(7, day.plusDays(30)));
    expect((d.queue.single as MilestoneCelebration).step, 0);
  });

  test('a seen value it cannot read plays the milestone', () {
    final seen = CelebrationPrefs(MemoryStore())..milestone = 'x';
    final c = Celebrations(seen)..streak(streakOf(7, day));
    expect(c.queue, hasLength(1));
  });

  testWidgets(
    'a record plays from the tapped check while the next set takes taps',
    (tester) async {
      final h = lifted();
      await open(tester, h);
      final ex = h.state.sessionExercises().firstWhere(
        (e) => h.state.pastBest(e.id) != null,
      );
      final w = Commands.setWeight(h.state, ex, 1)!;
      final want = logSet(h, ex, 1);
      await tapWrite(tester, 'Log ${ex.name} set 1');
      expect(h.batches.last, want);
      expect(
        h.celebrations.queue.single.words,
        'New record: ${ex.name} ${lb(w)}',
      );
      expect(
        (h.celebrations.queue.single as RecordCelebration).at,
        tester.getCenter(find.bySemanticsLabel('Clear ${ex.name} set 1')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(partyKey), findsOneWidget);
      h.wait(60);
      final next = logSet(h, ex, 2);
      await tapWrite(tester, 'Log ${ex.name} set 2');
      expect(h.batches.last, next);
      expect(find.bySemanticsLabel('Clear ${ex.name} set 2'), findsOneWidget);
      expect(h.celebrations.queue, isNotEmpty);
      await tester.pump(Duration(milliseconds: Ladder.record.durationMs + 200));
      expect(h.celebrations.queue, isEmpty);
      expect(find.byKey(partyKey), findsNothing);
      await close(tester);
    },
  );

  testWidgets('Remove animations shows the still version', (tester) async {
    final h = lifted();
    await open(tester, h, still: true);
    final ex = h.state.sessionExercises().firstWhere(
      (e) => h.state.pastBest(e.id) != null,
    );
    await tapWrite(tester, 'Log ${ex.name} set 1');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(stillKey), findsOneWidget);
    expect(find.byKey(partyKey), findsNothing);
    expect(find.text('New record', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(milliseconds: stillRecordMs));
    expect(find.byKey(stillKey), findsNothing);
    await close(tester);
  });

  testWidgets('a lift never logged before sets no record', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    await tapWrite(tester, 'Log Squat set 1');
    expect(h.celebrations.queue, isEmpty);
    await close(tester);
  });

  testWidgets('a hold longer than every earlier one is a record', (
    tester,
  ) async {
    final h = mixed();
    h.seed(Commands.quickLog(h.state, 'Plank', 1, 30, null, h.clock));
    h.wait(86400);
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    await type(tester, 'Plank set 1 seconds', '45');
    await tapWrite(tester, 'Log Plank set 1');
    expect(h.celebrations.queue.single.words, 'New record: Plank × 45 s');
    await tester.pump(const Duration(seconds: 2));
    await close(tester);
  });

  testWidgets('a record on a milestone day plays first, then the milestone', (
    tester,
  ) async {
    final h = Host(AppState());
    await stage(tester, h);
    h.celebrations
      ..record('New record: Squat 245 lb', const Offset(300, 600))
      ..streak(streakOf(7, day));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(partyKey), findsOneWidget);
    expect(h.celebrations.queue.first, isA<RecordCelebration>());
    await tester.pump(Duration(milliseconds: Ladder.record.durationMs + 200));
    expect(h.celebrations.queue.single, isA<MilestoneCelebration>());
    expect(find.text('day streak', findRichText: true), findsOneWidget);
    await tester.pump(
      Duration(milliseconds: Ladder.milestone(0).durationMs + 200),
    );
    expect(h.celebrations.queue, isEmpty);
    expect(find.byKey(partyKey), findsNothing);
  });

  testWidgets('a still milestone shows for 3.2 s', (tester) async {
    final h = Host(AppState());
    await stage(tester, h, still: true);
    h.celebrations.streak(streakOf(112, day));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(stillKey), findsOneWidget);
    expect(find.text('112', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(milliseconds: stillMilestoneMs - 100));
    expect(find.byKey(stillKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(stillKey), findsNothing);
  });

  group('the streak line', () {
    Future<void> line(WidgetTester tester, Streak s) async {
      final h = Host(AppState());
      await tester.pumpWidget(
        page(h, (context) => StreakRow(streakOf: (_) => s, now: () => h.clock)),
      );
    }

    final today = monday.date;
    for (final (s, text, label) in [
      (
        Streak(12, DayNeeds(today, true, false, false, false), null),
        '12 day streak · Needs water, weigh-in',
        '12 day streak. Needs water, weigh-in.',
      ),
      (
        Streak(13, DayNeeds(today, true, true, true, true), null),
        '13 day streak · Today counts, workout done',
        '13 day streak. Today counts, workout done.',
      ),
      (
        Streak(13, DayNeeds(today, true, true, true, false), null),
        '13 day streak · Today counts',
        '13 day streak. Today counts.',
      ),
      (
        Streak(0, DayNeeds(today, false, false, false, false), 12),
        'Streak ended at 12 days · Needs meal, water, weigh-in',
        'Streak ended at 12 days. Needs meal, water, weigh-in.',
      ),
      (
        Streak(0, DayNeeds(today, false, true, true, false), 1),
        'Streak ended at 1 day · Needs meal',
        'Streak ended at 1 day. Needs meal.',
      ),
      (
        Streak(0, DayNeeds(today, false, false, false, false), null),
        'No streak yet · Needs meal, water, weigh-in',
        'No streak yet. Needs meal, water, weigh-in.',
      ),
    ]) {
      testWidgets(text, (tester) async {
        await line(tester, s);
        expect(find.text(text, findRichText: true), findsOneWidget);
        expect(find.bySemanticsLabel(label), findsOneWidget);
      });
    }

    testWidgets('re-reads the streak at midnight', (tester) async {
      final h = Host(AppState(), Stamp(today, 86390, monday.offset));
      final asked = <Day>[];
      await tester.pumpWidget(
        page(
          h,
          (context) => StreakRow(
            streakOf: (d) {
              asked.add(d);
              return streakOf(3, d);
            },
            now: () => h.clock,
          ),
        ),
      );
      expect(asked.toSet(), {today});
      h.wait(11);
      await tester.pump(const Duration(seconds: 11));
      expect(asked.last, today.plusDays(1));
      await tester.pumpWidget(const SizedBox());
    });
  });
}
