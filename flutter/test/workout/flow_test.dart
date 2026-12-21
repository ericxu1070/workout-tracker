import 'package:flutter/widgets.dart';

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/strength_state.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/workout/format.dart';
import 'package:repsilon/workout/lifting.dart';
import 'package:repsilon/workout/top_sets.dart';

import 'harness.dart';

List<Exercise> prescribed(Host h) => [
  for (final ex in h.state.sessionExercises()) h.prefs.plates.prescribe(ex),
];

Exercise named(Host h, String name) =>
    prescribed(h).firstWhere((e) => e.name == name);

List<String> logSet(
  Host h,
  Exercise ex,
  int i, {
  int? reps,
  int? weight,
  int? right,
}) => lines(
  Commands.logSet(
    h.state,
    ex,
    i,
    reps ?? ex.scheme.reps,
    weight ?? Commands.setWeight(h.state, ex, i)!,
    h.clock,
    h.restTargets,
    right: right,
  ),
);

/// Logs [ex]'s sets [from] to [to] as prescribed, a minute apart, checking
/// each write against Commands.logSet on the state before the tap.
Future<void> logSets(
  WidgetTester tester,
  Host h,
  Exercise ex, {
  int from = 1,
  int? to,
}) async {
  for (var i = from; i <= (to ?? ex.scheme.sets); i++) {
    h.wait(60);
    final want = logSet(h, ex, i);
    await tapWrite(tester, 'Log ${ex.name} set $i');
    expect(h.batches.last, want, reason: '${ex.name} set $i');
    await answerEffort(tester);
  }
}

Future<void> logAll(WidgetTester tester, Host h) async {
  for (final ex in prescribed(h)) {
    await logSets(tester, h, ex);
  }
}

Future<void> start(WidgetTester tester, Host h) async {
  final want = lines(Commands.start(h.state, h.clock));
  await tapText(tester, 'Start or log');
  await tapText(tester, 'Start workout');
  expect(h.batches.last, want);
  expect(h.state.active, isNotNull);
}

/// Ends the workout from the bar, through End workout? when sets are left.
Future<void> end(WidgetTester tester, Host h, {bool confirm = false}) async {
  if (find.text('Skip rest', findRichText: true).evaluate().isNotEmpty) {
    await tapText(tester, 'Skip rest');
  }
  await tapText(tester, 'End workout');
  if (confirm) {
    expect(find.text('End workout?', findRichText: true), findsOneWidget);
    await guard(tester);
    await tapText(tester, 'End workout', last: true);
  }
}

/// A custom split day of a barbell lift, a one-sided move, a hold and a
/// one-sided hold, as SetRowCheckTest builds it.
Host mixed() {
  final h = gzclp();
  h.seed(Commands.copySplit(h.state, 'full_body', 'Mixed'));
  final id = h.state.customPrograms.keys.single;
  h.seed(Commands.chooseProgram(h.state, id));
  for (final ex in ['squat', 'barbell_row', 'face_pull']) {
    h.seed(Commands.removeSplitExercise(h.state, id, 'a', ex));
  }
  for (final name in ['Pistol squat', 'Plank', 'Side plank']) {
    h.seed(Commands.addSplitExercise(h.state, id, 'a', name));
  }
  for (final ex in h.state.exercisesOf(h.state.nextDay)) {
    h.seed(Commands.startingWeight(h.state, ex, ex.id == 'bench' ? 100 : 0));
  }
  return h;
}

/// Writes a whole workout of the next day, every set at RPE 6, a day ago.
void easyWorkout(Host h) {
  h.seed(Commands.start(h.state, h.clock));
  for (final ex in prescribed(h)) {
    for (var i = 1; i <= ex.scheme.sets; i++) {
      h.wait(60);
      h.seed(
        Commands.logSet(
          h.state,
          ex,
          i,
          ex.scheme.reps,
          Commands.setWeight(h.state, ex, i)!,
          h.clock,
          h.restTargets,
          rpe: 6,
        ),
      );
    }
  }
  h.seed(Commands.end(h.state, h.clock, null));
  h.wait(86400);
}

void main() {
  testWidgets('a full GZCLP day: start, every set, end', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    await logAll(tester, h);
    final want = lines(Commands.end(h.state, h.clock, null));
    await end(tester, h);
    expect(h.batches.last, want);
    expect(h.state.active, isNull);
    expect(h.batches, hasLength(13));
    await close(tester);
  });

  testWidgets('a logged set starts the rest; Skip rest ends it', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await logSets(tester, h, squat, to: 1);
    expect(h.alarms.rest?.label, 'Rest after Squat set 1');
    final sec = Commands.restSec(squat.tier, squat.scheme.reps, h.restTargets)!;
    expect(
      h.alarms.rest?.end,
      DateTime.fromMillisecondsSinceEpoch((h.clock.epochSecond + sec) * 1000),
    );
    expect(find.text('Skip rest', findRichText: true), findsOneWidget);
    await tapText(tester, 'Skip rest');
    expect(h.alarms.rest, isNull);
    expect(find.text('End workout', findRichText: true), findsOneWidget);
    await close(tester);
  });

  testWidgets('a missed AMRAP moves the T1 to its next stage', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await logSets(tester, h, squat, to: 4);
    h.wait(60);
    await type(tester, 'Squat set 5 reps', '2');
    final want = logSet(h, squat, 5, reps: 2);
    await tapWrite(tester, 'Log Squat set 5');
    expect(h.batches.last, want);
    final ended = lines(Commands.end(h.state, h.clock, null));
    await end(tester, h, confirm: true);
    expect(h.batches.last, ended);
    expect(
      h.state.exercises(h.state.program, h.state.program.days[0]).first.scheme,
      Schemes.t1[1],
    );
    await close(tester);
  });

  testWidgets('a single can be marked a max attempt, and only a single', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    expect(find.bySemanticsLabel('Squat set 1 max attempt'), findsNothing);
    await type(tester, 'Squat set 1 reps', '1');
    await tapLabel(tester, 'Squat set 1 max attempt');
    await tapWrite(tester, 'Log Squat set 1');
    expect(h.batches.last.single, contains('"actual_reps":1'));
    expect(h.batches.last.single, contains('"max_attempt":true'));
    await close(tester);
  });

  testWidgets('a failed last T1 stage asks for a new 5RM and resets', (
    tester,
  ) async {
    final h = gzclp();
    h.seed([
      ProgressionEvent(
        exercise: 'squat',
        tier: 't1',
        kindId: ChangeKind.stageChange.id,
        fromWeight: 190,
        toWeight: 190,
        fromStage: Schemes.t1[1].label,
        toStage: Schemes.t1[2].label,
      ),
    ]);
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    expect(squat.scheme, Schemes.t1[2]);
    await logSets(tester, h, squat, to: 9);
    h.wait(60);
    await h.write(
      Commands.logSet(h.state, squat, 10, 0, squat.weight!, h.clock, {}),
    );
    await tester.pump();
    await end(tester, h, confirm: true);
    expect(find.text('New 5RM for squat', findRichText: true), findsOneWidget);
    await tapLabel(tester, 'Increase 5RM');
    await tapLabel(tester, 'Increase 5RM');
    final rm = Commands.fiveRmGuess(h.state, squat) + 10;
    final want = lines(Commands.end(h.state, h.clock, rm));
    await guard(tester);
    await tapText(tester, 'End workout', last: true);
    expect(h.batches.last, want);
    expect(
      want.any((l) => l.contains('"five_rm":$rm')),
      isTrue,
      reason: '$want',
    );
    expect(h.state.active, isNull);
    await close(tester);
  });

  testWidgets('a cycle-program day', (tester) async {
    final h = gzclp();
    h.seed(Commands.chooseProgram(h.state, 'bro'));
    for (final ex in h.state.exercisesOf(h.state.nextDay)) {
      h.seed(Commands.startingWeight(h.state, ex, 95));
    }
    await open(tester, h);
    await start(tester, h);
    expect(prescribed(h).every((e) => e.tier == Tier.cycle), isTrue);
    await logAll(tester, h);
    final want = lines(Commands.end(h.state, h.clock, null));
    await end(tester, h);
    expect(h.batches.last, want);
    await close(tester);
  });

  testWidgets('a custom split day, with a one-sided set and a timed hold', (
    tester,
  ) async {
    final h = mixed();
    await open(tester, h);
    await start(tester, h);
    expect(prescribed(h).map((e) => e.tier).toSet(), {Tier.custom});
    await logSets(tester, h, named(h, 'Bench press'));

    final pistol = named(h, 'Pistol squat');
    h.wait(60);
    await type(tester, 'Pistol squat set 1 left reps', '6');
    await type(tester, 'Pistol squat set 1 right reps', '5');
    final sided = logSet(h, pistol, 1, reps: 6, right: 5);
    await tapWrite(tester, 'Log Pistol squat set 1');
    expect(h.batches.last, sided);
    expect(sided.single, contains('"left":6'));

    final plank = named(h, 'Plank');
    await tapLabel(tester, 'Start timer, Plank set 1');
    await tester.pump(const Duration(seconds: 41));
    await tapLabel(tester, 'Stop timer, Plank set 1');
    final held = int.parse(
      (tester.widget(
        find.descendant(
          of: find.bySemanticsLabel('Plank set 1 seconds'),
          matching: find.byType(EditableText),
        ),
      ) as EditableText).controller.text,
    );
    expect(held, inInclusiveRange(41, 42));
    final hold = logSet(h, plank, 1, reps: held);
    await tapWrite(tester, 'Log Plank set 1');
    expect(h.batches.last, hold);
    await close(tester);
  });

  testWidgets('double tap on a set writes one set (ADR 34)', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    final want = logSet(h, squat, 1);
    final before = h.batches.length;
    await guard(tester);
    final at = tester.getCenter(find.bySemanticsLabel('Log Squat set 1'));
    final clock = Stopwatch()..start();
    await tester.tapAt(at);
    await tester.tapAt(at);
    await tester.pump();
    expect(find.bySemanticsLabel('Clear Squat set 1'), findsOneWidget);
    await tester.tapAt(at);
    expect(clock.elapsedMilliseconds, lessThan(400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.batches.length - before, 1);
    expect(h.batches.last, want);
    expect(
      h.batches.expand((b) => b).where((l) => l.contains('"type":"set_clear"')),
      isEmpty,
    );
    await close(tester);
  });

  testWidgets('a cleared set offers Undo, which writes it back', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await logSets(tester, h, squat, to: 1);
    final saved = h.state.active!.sets.values.single;
    h.wait(30);
    final cleared = lines(Commands.clearSet(h.state, squat, 1));
    await tapWrite(tester, 'Clear Squat set 1');
    expect(h.batches.last, cleared);
    expect(h.alarms.rest, isNull);
    expect(
      find.text('Cleared Squat set 1', findRichText: true),
      findsOneWidget,
    );
    final restored = lines(Commands.restoreSet(h.state, saved.event));
    await tapText(tester, 'Undo');
    expect(h.batches.last, restored);
    expect(h.state.active!.sets.values.single.ts, saved.ts);
    await tester.pump(const Duration(seconds: 9));
    await close(tester);
  });

  testWidgets('shell.undo-bar: End workout sits above the bar and takes '
      'taps while it shows, at 320 dp and 200% text', (tester) async {
    final h = gzclp();
    await open(tester, h, width: 320, height: 640, scale: 2);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await logSets(tester, h, squat, to: 1);
    h.wait(30);
    await tapWrite(tester, 'Clear Squat set 1');
    expect(
      find.text('Cleared Squat set 1', findRichText: true),
      findsOneWidget,
    );
    final bar = tester.getRect(
      find
          .descendant(
            of: find.byType(UndoBar),
            matching: find.byType(PhysicalShape),
          )
          .first,
    );
    final end = find
        .ancestor(
          of: find.text('End workout'),
          matching: find.byType(Pressable),
        )
        .first;
    expect(tester.getRect(end).overlaps(bar), isFalse);
    expect(find.text('End workout').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await close(tester);
  });

  testWidgets('a swap, from the search', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await tapText(tester, 'Swap');
    expect(find.text('Swap squat', findRichText: true), findsOneWidget);
    await type(tester, 'Search exercises', 'Leg press');
    final want = lines(Commands.swap(h.state, squat, 'Leg press'));
    expect(want, isNotEmpty);
    await guard(tester);
    await tapText(tester, 'Swap for Leg press');
    expect(h.batches.last, want);
    expect(find.text('In place of Squat', findRichText: true), findsOneWidget);
    await close(tester);
  });

  String typed(WidgetTester tester, String label) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.bySemanticsLabel(label),
          matching: find.byType(EditableText),
        ),
      )
      .controller
      .text;

  String shown(WidgetTester tester, String label) {
    final f = tester.widget<NumberField>(
      find.byWidgetPredicate((w) => w is NumberField && w.label == label),
    );
    return f.value.isEmpty ? f.placeholder : f.value;
  }

  Future<Exercise> swapped(WidgetTester tester, Host h) async {
    await open(tester, h);
    await start(tester, h);
    final bench = named(h, 'Bench press');
    await h.write(Commands.swap(h.state, bench, 'Dumbbell bench press'));
    await tester.pumpAndSettle();
    final ex = h.state.sessionExercises().firstWhere(
      (e) => e.swappedFrom == bench.id,
    );
    expect(ex.weight, isNull);
    return ex;
  }

  testWidgets('a swapped-in exercise with no weight offers Set weight, which '
      'fills its sets and writes nothing', (tester) async {
    final h = gzclp();
    final ex = await swapped(tester, h);
    final written = h.batches.length;
    for (var i = 1; i <= ex.scheme.sets; i++) {
      expect(shown(tester, '${ex.name} set $i weight'), '');
    }
    await tapLabel(tester, 'Change ${ex.name} weight');
    expect(find.text('${ex.name} weight', findRichText: true), findsOneWidget);
    final w = Commands.nextWeight(h.state, ex, h.prefs.plates);
    await guard(tester);
    await tapText(tester, 'Save $w lb');
    expect(h.batches, hasLength(written));
    expect(
      find.descendant(
        of: find.bySemanticsLabel('Change ${ex.name} weight'),
        matching: find.text('$w lb', findRichText: true),
      ),
      findsOneWidget,
    );
    for (var i = 1; i <= ex.scheme.sets; i++) {
      expect(typed(tester, '${ex.name} set $i weight'), '');
      expect(shown(tester, '${ex.name} set $i weight'), '$w');
    }
    await close(tester);
  });

  testWidgets('a weight typed in a set fills the empty sets below it, not '
      'those above or one already typed', (tester) async {
    final h = gzclp();
    final ex = await swapped(tester, h);
    await type(tester, '${ex.name} set 1 weight', '50');
    expect(shown(tester, '${ex.name} set 2 weight'), '50');
    expect(shown(tester, '${ex.name} set 3 weight'), '50');
    expect(typed(tester, '${ex.name} set 2 weight'), '');
    await type(tester, '${ex.name} set 1 weight', '');
    expect(shown(tester, '${ex.name} set 2 weight'), '');
    await type(tester, '${ex.name} set 3 weight', '40');
    await type(tester, '${ex.name} set 2 weight', '55');
    expect(shown(tester, '${ex.name} set 1 weight'), '');
    expect(shown(tester, '${ex.name} set 3 weight'), '40');
    await type(tester, '${ex.name} set 1 weight', '50');
    expect(shown(tester, '${ex.name} set 2 weight'), '55');
    expect(shown(tester, '${ex.name} set 3 weight'), '40');
    await close(tester);
  });

  testWidgets('sheets.suggestions: a typed name lists matches; a tap swaps', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await tapText(tester, 'Swap');
    await type(tester, 'Search exercises', 'squ');
    final picks = find.descendant(
      of: find.byType(Suggestions),
      matching: find.byType(GroupRow),
    );
    expect(picks.evaluate().length, inInclusiveRange(1, 4));
    final pick = tester
        .widgetList<Txt>(
          find.descendant(
            of: find.byType(Suggestions),
            matching: find.byType(Txt),
          ),
        )
        .first
        .text;
    final want = lines(Commands.swap(h.state, squat, pick));
    await guard(tester);
    await tester.tap(picks.first);
    await tester.pump();
    expect(h.batches.last, want);
    await close(tester);
  });

  testWidgets('sheets.swap-create: a new name asks first, then creates it', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final squat = named(h, 'Squat');
    await tapText(tester, 'Swap');
    await type(tester, 'Search exercises', 'Zercher squat');
    final want = lines(Commands.swap(h.state, squat, 'Zercher squat'));
    final before = h.batches.length;
    await tapText(tester, 'Create “Zercher squat”');
    expect(
      find.text('Create “Zercher squat”?', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.text(
        'Adds it as a new exercise and swaps it in for this workout.',
        findRichText: true,
      ),
      findsNothing,
    );
    expect(h.batches, hasLength(before));
    await tapText(tester, 'Cancel');
    expect(find.text('Swap squat', findRichText: true), findsOneWidget);
    await tapText(tester, 'Create “Zercher squat”');
    await guard(tester);
    await tapText(tester, 'Create', last: true);
    expect(h.batches.last, want);
    expect(find.text('In place of Squat', findRichText: true), findsOneWidget);
    await close(tester);
  });

  testWidgets('workout.start-menu.dismiss: a tap on the dimmed page or Back '
      'closes the pane and gives focus back to the button', (tester) async {
    final h = gzclp();
    await open(tester, h);
    Finder button() => find.ancestor(
      of: find.text(startOrLog, findRichText: true),
      matching: find.byWidgetPredicate(
        (w) => w is Focus && w.focusNode == FocusManager.instance.primaryFocus,
      ),
    );
    await tapText(tester, startOrLog);
    expect(find.text('Quick log', findRichText: true), findsOneWidget);
    await tester.tapAt(const Offset(180, 200));
    await tester.pumpAndSettle();
    expect(find.text('Quick log', findRichText: true), findsNothing);
    expect(button(), findsWidgets);

    await tapText(tester, startOrLog);
    expect(find.text('Quick log', findRichText: true), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Quick log', findRichText: true), findsNothing);
    expect(button(), findsWidgets);
    expect(h.state.active, isNull);
    await close(tester);
  });

  testWidgets('top sets: a line, an added exercise, Finish', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await tapText(tester, 'Start or log');
    final top = lines(Commands.startTop(h.state, h.clock));
    await tapText(tester, 'Log top sets');
    expect(h.batches.last, top);
    expect(find.text('Top sets', findRichText: true), findsOneWidget);

    final squat = topLines(h.state, const []).first;
    h.wait(300);
    final first = lines(
      Commands.logSet(
        h.state,
        squat,
        1,
        squat.scheme.reps,
        squat.weight!,
        h.clock,
        h.restTargets,
        sets: squat.scheme.sets,
      ),
    );
    await tapWrite(tester, 'Log Squat top set');
    expect(h.batches.last, first);

    await tapText(tester, 'Add exercise');
    await type(tester, 'Search exercises', 'Plank');
    await tapText(tester, 'Plank', last: true);
    final plank = topLines(h.state, ['plank']).last;
    expect(plank.scheme, const Scheme(3, 30, false));
    h.wait(300);
    final weight =
        Commands.lastTop(h.state, 'plank')?.weight ??
        Commands.suggestWeight(h.state, 'plank', 30);
    final added = lines(
      Commands.logSet(
        h.state,
        Exercise(
          plank.id,
          plank.name,
          plank.tier,
          Scheme(3, math.min(30, 30), false),
          plank.weight,
        ),
        1,
        30,
        weight,
        h.clock,
        h.restTargets,
        sets: 3,
      ),
    );
    await tapWrite(tester, 'Log Plank top set');
    expect(h.batches.last, added);

    await tapText(tester, 'Finish');
    expect(find.text('How long?', findRichText: true), findsOneWidget);
    final est = Commands.topDurationSec([
      for (final s in h.state.active!.sets.values) s.event,
    ]);
    final done = lines(Commands.endTop(h.state, h.clock, est));
    await guard(tester);
    await tapText(tester, 'Save workout');
    expect(h.batches.last, done);
    expect(h.state.active, isNull);
    await close(tester);
  });

  testWidgets('a one-off set from Quick log', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Quick log');
    await type(tester, 'Search exercises', 'Pull');
    await tapText(tester, 'Pull-up');
    expect(find.text('Log 1 × 10', findRichText: true), findsOneWidget);
    final want = lines(
      Commands.quickLog(h.state, 'Pull-up', 1, 10, null, h.clock),
    );
    await guard(tester);
    await tapText(tester, 'Log 1 × 10');
    expect(h.batches.last, want);
    expect(h.state.oneOffs, hasLength(1));
    await close(tester);
  });

  testWidgets('a quick log says Saved with Undo, which clears only the '
      'sets it wrote', (tester) async {
    final h = gzclp();
    h.seed(Commands.quickLog(h.state, 'Push-up', 2, 20, null, h.clock));
    final earlier = h.state.oneOffs.keys.single;
    await open(tester, h);
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Quick log');
    await tapText(tester, 'Push-up');
    await type(tester, 'Search exercises', 'Pull');
    await tapText(tester, 'Pull-up');
    await guard(tester);
    await tapText(tester, 'Log 1 × 10');
    final written = h.state.oneOffs.keys.where((id) => id != earlier).single;
    expect(
      find.text('Saved Pull-up · 1 × 10', findRichText: true),
      findsOneWidget,
    );
    await tapText(tester, 'Undo');
    expect(h.batches.last, lines([OneOffCleared(id: written)]));
    expect(h.state.oneOffs.keys, [earlier]);
    await tester.pump(const Duration(seconds: 9));
    await close(tester);
  });

  testWidgets('still lifting after hours: Finish ends at the last set '
      '(ADR 35)', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    await logSets(tester, h, named(h, 'Squat'), to: 1);
    final last = h.state.active!.sets.values.single.ts;
    h.wait(stillLiftingAfterSec + 60);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Still lifting?', findRichText: true), findsOneWidget);
    final want = lines(Commands.end(h.state, last, null));
    await guard(tester);
    await tapText(tester, 'Finish workout');
    expect(h.batches.last, want);
    expect(
      h.state.sessions.last.durationSec,
      Stamp.secondsBetween(h.state.sessions.last.startedAt, last),
    );
    await close(tester);
  });

  testWidgets('still lifting: Keep going leaves it open and stops asking', (
    tester,
  ) async {
    final h = gzclp();
    await open(tester, h);
    await start(tester, h);
    final writes = h.batches.length;
    h.wait(stillLiftingAfterSec + 60);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('Started, no sets logged', findRichText: true),
      findsOneWidget,
    );
    await tapText(tester, 'Keep going');
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Still lifting?', findRichText: true), findsNothing);
    expect(h.batches, hasLength(writes));
    expect(h.state.active, isNotNull);
    await close(tester);
  });

  testWidgets('Start fills a missing weight light, with the start, and asks '
      'nothing (ADR 88)', (tester) async {
    final h = Host(AppState());
    h.seed(
      Commands.setup({
        Lift.squat: 225,
        Lift.bench: 155,
        Lift.deadlift: 275,
        Lift.ohp: 105,
      }, 'gzclp'),
    );
    await open(tester, h);
    final missing = Commands.missingWeight(h.state)!;
    expect(missing.name, 'Lat pulldown');
    final light = Commands.lightDay(h.state, h.prefs.plates);
    expect(
      lines(light),
      lines(
        Commands.startingWeight(
          h.state,
          missing,
          Commands.nextWeight(h.state, missing, h.prefs.plates),
        ),
      ),
    );
    final lit = light.fold(h.state, (s, e) => s.apply(Entry(0, h.clock, e)));
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Start workout');
    expect(find.text('Starting weight for lat pulldown'), findsNothing);
    expect(h.batches, [
      [...lines(light), ...lines(Commands.start(lit, h.clock))],
    ]);
    expect(h.state.active, isNotNull);
    await close(tester);
  });

  testWidgets('Use takes the suggested weight', (tester) async {
    final h = gzclp();
    easyWorkout(h);
    easyWorkout(h);
    final squat = h.state
        .exercisesOf(h.state.nextDay)
        .firstWhere((e) => e.name == 'Squat');
    final w = h.state.strengthSuggestion(squat)!;
    expect(h.state.shouldSuggest(squat, w), isTrue);
    final want = lines(Commands.editWeight(h.state, squat, w));
    await open(tester, h);
    await guard(tester);
    await tapText(tester, 'Use ${lb(w)}');
    expect(h.batches.last, want);
    expect(find.textContaining('Use ', findRichText: true), findsNothing);
    expect(find.text(lb(w), findRichText: true), findsOneWidget);
    await close(tester);
  });

  testWidgets('Upcoming opens from the lifting screen', (tester) async {
    final h = gzclp();
    await open(tester, h);
    await tapText(tester, 'Upcoming');
    expect(find.text('After that', findRichText: true), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.text('Start or log', findRichText: true), findsOneWidget);
    await close(tester);
  });
}
