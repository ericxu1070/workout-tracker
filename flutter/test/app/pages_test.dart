import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch/stretch_writes.dart';
import 'package:repsilon/stretch_ui/player_screen.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/format.dart';

import '../stretch_ui/harness.dart' show FakeCoach;
import '../workout/harness.dart'
    show answer, guard, lines, tapLabel, tapText, tapWrite;

final now = Stamp(Day(2030, 3, 13), 18 * 3600, -8 * 3600);

/// A synthetic GZCLP log, a weight for every lift of the next day, and one
/// custom stretching routine.
List<int> seeded() {
  final s = Store();
  final at = now.minusDays(2);
  s.dispatch(
    at,
    (_) => Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, Programs.gzclp),
  );
  for (final ex in s.state.exercisesOf(s.state.nextDay)) {
    if (ex.weight == null) {
      s.dispatch(at, (st) => Commands.startingWeight(st, ex, 60));
    }
  }
  s.dispatch(
    at,
    (st) => Commands.newStretchRoutine(st, 'Desk reset', [
      StretchMoves.of('hips_pigeon')!,
    ]),
  );
  return s.bytes;
}

List<String> routines(AppState s) =>
    lines([for (final r in s.customStretches.values) r.toDefine()]);

List<String> sets(AppState s) => lines([
  for (final x in s.active?.sets.values ?? const <LoggedSet>[]) x.event,
]);

/// The app over [seeded], and a store that takes the same writes from
/// Commands, to compare with.
Future<(AppModel, Store)> launch(WidgetTester tester) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
  addTearDown(tester.view.reset);
  final bytes = seeded();
  final model = AppModel.memory(now, logLines(bytes));
  await tester.pumpWidget(
    Repsilon(
      model: model,
      coachOf: (_) => FakeCoach(),
      celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
    ),
  );
  await tester.pump();
  return (model, Store(List.of(bytes)));
}

/// Scrolls the page down until [text], below the fold, is built.
Future<void> below(WidgetTester tester, String text) =>
    tester.scrollUntilVisible(
      find.text(text, findRichText: true),
      300,
      scrollable: find.byType(Scrollable).last,
    );

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets("Home's Start opens the workout, its writes are Commands', "
      'and Back returns Home', (tester) async {
    final (model, want) = await launch(tester);
    await tapText(tester, 'Start workout');
    await tester.pump();
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);

    want.dispatch(now, (s) => Commands.start(s, now));
    expect(model.state.active?.id, want.state.active!.id);
    expect(model.state.active?.day.id, want.state.active!.day.id);

    final ex = model.prefs.plates.prescribe(
      model.state.sessionExercises().first,
    );
    final rest = {for (final t in Tier.values) t: model.prefs.rest(t.id)};
    want.dispatch(
      now,
      (s) => Commands.logSet(
        s,
        ex,
        1,
        ex.scheme.reps,
        Commands.setWeight(s, ex, 1)!,
        now,
        rest,
      ),
    );
    await tapWrite(tester, 'Log ${ex.name} set 1');
    expect(sets(model.state), sets(want.state));
    expect(sets(model.state), hasLength(1));
    expect(find.text('How was that set?'), findsOneWidget);
    await answer(tester, 'Good');
    expect(find.text('Get a buzz when rest is over'), findsOneWidget);
    await answer(tester, 'Not now');

    await back(tester);
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Resume workout', findRichText: true), findsOneWidget);
  });

  testWidgets("Home's Stretching opens the routines; a new one opens its "
      'page, a copy replaces its page, a deleted one closes its page', (
    tester,
  ) async {
    final (model, want) = await launch(tester);
    await tapText(tester, 'Stretching');
    await tester.pump();
    expect(find.byType(StretchScreen), findsOneWidget);

    want.dispatch(now, (s) => Commands.newStretchRoutine(s, 'Morning'));
    await tapText(tester, 'New routine');
    await tester.enterText(find.byType(EditableText), 'Morning');
    await tester.pump();
    await tapText(tester, 'Create routine');
    await tester.pump();
    expect(routines(model.state), routines(want.state));
    expect(find.byType(StretchRoutineScreen), findsOneWidget);
    expect(find.text('Morning', findRichText: true), findsWidgets);

    await back(tester);
    expect(find.byType(StretchScreen), findsOneWidget);

    final built = StretchRoutines.all(
      want.state,
      now.date,
    ).firstWhere((r) => !r.custom);
    await tapLabel(tester, 'Open ${built.name}');
    await tester.pump();
    expect(find.byType(StretchRoutineScreen), findsOneWidget);
    expect(find.text(built.name, findRichText: true), findsWidgets);

    want.dispatch(now, (s) => duplicateStretchRoutine(s, built));
    await below(tester, 'Duplicate routine');
    await tapText(tester, 'Duplicate routine');
    await tester.pump();
    expect(routines(model.state), routines(want.state));
    expect(find.text('My ${built.name}', findRichText: true), findsWidgets);

    final copy = want.state.customStretches.values.last;
    want.dispatch(now, (s) => const DeleteRoutine().events(s, copy.id));
    await tapText(tester, 'Edit');
    await below(tester, 'Delete routine');
    await tapText(tester, 'Delete routine');
    await tapText(tester, 'Delete routine', last: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(routines(model.state), routines(want.state));
    expect(find.byType(StretchRoutineScreen), findsNothing);
    expect(find.byType(StretchScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Open My ${built.name}'), findsNothing);

    await back(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('a deleted routine closes only its own page, even when the '
      'model changes as it slides out', (tester) async {
    final (model, _) = await launch(tester);
    await tapText(tester, 'Stretching');
    await tapLabel(tester, 'Open Desk reset');
    await tapText(tester, 'Edit');
    await below(tester, 'Delete routine');
    await tapText(tester, 'Delete routine');
    await guard(tester);
    await tester.tap(find.text('Delete routine', findRichText: true).last);
    for (var i = 0; i < 3; i++) {
      await tester.pump();
    }
    expect(model.state.customStretches, isEmpty);
    model.meals = [now];
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(StretchRoutineScreen), findsNothing);
    expect(find.byType(StretchScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('a routine page starts the player; leaving logs what was held '
      'and returns to the page', (tester) async {
    final (model, _) = await launch(tester);
    await tapText(tester, 'Stretching');
    await tapLabel(tester, 'Open Desk reset');
    await tapText(tester, 'Start routine');
    await tester.pump();
    expect(find.byType(StretchPlayerScreen), findsOneWidget);
    for (var i = 0; i < 36; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await back(tester);
    expect(find.byType(StretchPlayerScreen), findsNothing);
    expect(find.byType(StretchRoutineScreen), findsOneWidget);
    final logged = model.state.stretches.values.single;
    expect(logged.moves, ['hips_pigeon']);
    expect(logged.durationSec, 9);
  });

  testWidgets('a streak milestone plays as the app opens, once', (
    tester,
  ) async {
    final at = Stamp(Day(2030, 3, 10), 12 * 3600, -8 * 3600);
    final seen = MemoryStore();
    Future<void> open() async {
      await tester.pumpWidget(
        Repsilon(
          key: UniqueKey(),
          model: AppModel.memory(at, demoLog(at, weeks: 1)),
          celebrations: Celebrations(CelebrationPrefs(seen)),
        ),
      );
      await tester.pump();
    }

    await open();
    expect(find.text('day streak'), findsOneWidget);
    expect(find.byKey(partyKey), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byKey(partyKey), findsNothing);

    await open();
    expect(find.text('day streak'), findsNothing);
  });
}
