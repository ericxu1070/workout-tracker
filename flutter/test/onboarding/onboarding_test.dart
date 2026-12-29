import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/plan_file.dart' show PlanProblem;

import '../log/digest.dart';
import '../log/full_program.dart';

import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/settings_ui/day_planner.dart';
import 'package:repsilon/history/history_math.dart' show MuscleGroup;
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/settings_ui/rows.dart' show CheckRow;
import 'package:repsilon/ui/muscle_map.dart' show MuscleMap;
import 'package:repsilon/settings_ui/program_builder.dart'
    show Place, ProgramBuilder, programDraft;
import 'package:repsilon/ui/sheets.dart' show Sheet;
import 'package:repsilon/exercises/library.dart' show FigureRow;

import 'dart:convert';

import 'package:repsilon/ui/components.dart' show Tag, VisualTile;
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';
import 'package:repsilon/settings_ui/program_builder.dart';

import '../account/account_model_test.dart' show Server;
import 'harness.dart';
import '../number_input.dart';

const fiveRms = {
  Lift.squat: '225',
  Lift.bench: '155',
  Lift.deadlift: '275',
  Lift.ohp: '105',
};

Future<void> typeFiveRms(WidgetTester tester) async {
  for (final MapEntry(:key, :value) in fiveRms.entries) {
    final f = find.descendant(
      of: find.bySemanticsLabel('${key.label} 5-rep max'),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(f);
    await tester.enterText(f, value);
    await tester.pump();
  }
}

/// The app opened on [step] of a setup under way, over [log].
Future<Rig> at(
  WidgetTester tester,
  OnboardingStep step, {
  List<int> log = const [],
  bool signedIn = false,
  Server? server,
  bool allowed = true,
}) async {
  final store = MemoryStore();
  Prefs(store).onboarding = step.saved;
  final rig = Rig(
    log: log,
    prefStore: store,
    signedIn: signedIn,
    server: server,
    allowed: allowed,
  );
  await launch(tester, rig);
  return rig;
}

/// Taps the top bar's Back, not a "Back" muscle on Change workouts.
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').hitTestable().first);
  await settle(tester);
}

/// The log as [rig]'s setup would leave it, its own lines after it.
AppState planned(Rig rig) => SetupDraft(rig.prefs).over(rig.model.state);

/// [rig]'s setup opened on Your plan, the plan of [goal] and [time] at
/// [place] in its own log.
Future<Rig> onPlan(
  WidgetTester tester, {
  String goal = 'bulk',
  String time = 'normal',
  Place place = Place.gym,
  String level = 'regular',
}) async {
  final store = MemoryStore();
  Prefs(store)
    ..onboarding = 'Program'
    ..level = level
    ..bodyGoal = goal
    ..weekTime = time
    ..place = place.name;
  final rig = Rig(prefStore: store);
  SetupDraft(rig.prefs).apply(
    Commands.chooseProgram(
      rig.model.state,
      planFor(
        Level.values.byName(level),
        Aim.of(goal),
        WeekTime.of(time)!,
        place,
      ).program,
    ),
  );
  await launch(tester, rig);
  return rig;
}

/// The setup's step log so far, each line decoded.
List<Map<String, dynamic>> stepLines(WidgetTester tester) => [
  for (final l
      in tester
          .widget<OnboardingScreen>(find.byType(OnboardingScreen))
          .flow
          .log
          .lines)
    jsonDecode(l) as Map<String, dynamic>,
];

/// Taps Continue on Change workouts until it closes.
Future<void> walkDays(WidgetTester tester) async {
  while (find.byType(WorkoutsPage).evaluate().isNotEmpty) {
    final done = find.text('Done').hitTestable();
    await tapShown(tester, done.evaluate().isEmpty ? 'Continue' : 'Done');
  }
}

/// Taps the first [text] on screen, past copies a closed list still holds.
Future<void> tapShown(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).hitTestable().first);
  await settle(tester);
}

/// How far the step on screen is scrolled.
double scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(OnboardingScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

/// Whether the choice tile reading [text] is the one selected.
bool checked(WidgetTester tester, String text) => tester
    .widgetList<VisualTile>(find.byType(VisualTile))
    .any((t) => t.label == text && t.selected == true);

Color colorOf(WidgetTester tester, String text) => tester
    .widget<RichText>(find.text(text, findRichText: true).last)
    .text
    .style!
    .color!;

void main() {
  group('onboarding.shown-when', () {
    testWidgets('a new install starts at Account and saves it', (tester) async {
      final rig = Rig();
      await launch(tester, rig);
      expect(title('Have a log already?'), findsOneWidget);
      expect(rig.prefs.onboarding, 'Account');
    });

    testWidgets('a log with a program start skips it for good', (tester) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(rig.prefs.onboarding, Onboarding.done);
    });

    testWidgets('a carried-over "done" skips it over an empty log', (
      tester,
    ) async {
      final store = MemoryStore();
      Prefs(store).onboarding = 'done';
      await launch(tester, Rig(prefStore: store));
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a killed app resumes at the saved step name with every '
        'answer kept; a step that left setup resumes as done, one Your plan '
        'took in resumes on Your plan, and an unknown name restarts', (
      tester,
    ) async {
      final store = MemoryStore();
      Prefs(store)
        ..onboarding = 'Time'
        ..level = 'noob'
        ..bodyGoal = 'bulk';
      final rig = Rig(prefStore: store);
      await launch(tester, rig);
      expect(title('Time a week'), findsOneWidget);
      await goBack(tester);
      expect(title('Your goal'), findsOneWidget);
      expect(checked(tester, 'Bigger'), isTrue);
      await goBack(tester);
      expect(checked(tester, 'Noob · Lv 0'), isTrue);
      expect(rig.prefs.level, 'noob');

      for (final cut in ['Body', 'BodyWeight', 'Reminders', 'Look']) {
        final s = MemoryStore();
        Prefs(s).onboarding = cut;
        final r = Rig(prefStore: s);
        await launch(tester, r);
        expect(find.byType(HomeScreen), findsOneWidget, reason: cut);
        expect(r.prefs.onboarding, Onboarding.done, reason: cut);
      }

      for (final moved in ['Days', 'StartingWeights', 'Finish']) {
        final s = MemoryStore();
        Prefs(s)
          ..onboarding = moved
          ..weekTime = 'normal';
        await launch(tester, Rig(prefStore: s));
        expect(title('Your plan'), findsOneWidget, reason: moved);
      }

      final unknown = MemoryStore();
      Prefs(unknown).onboarding = 'Welcome';
      await launch(tester, Rig(prefStore: unknown));
      expect(title('Have a log already?'), findsOneWidget);
    });
  });

  testWidgets('onboarding.step-order, onboarding.log-at-finish: a first '
      'launch walks Account, Level, Goal, Time a week, Where do you train and '
      'Your plan to the first workout; nothing is written to the log before '
      'Start first workout, Change workouts and Starting weights included, '
      'and the first workout asks nothing', (tester) async {
    final rig = Rig();
    await launch(tester, rig);
    final steps = <String>[];
    void step(String t) {
      expect(title(t), findsOneWidget);
      steps.add(rig.prefs.onboarding!);
    }

    step('Have a log already?');
    await tapText(tester, 'Start fresh');

    step('Your level');
    await tapText(tester, 'Noob · Lv 0');
    expect(rig.prefs.level, 'noob');
    await tapText(tester, 'Continue');

    step('Your goal');
    await tapText(tester, 'Bigger');
    expect(rig.prefs.bodyGoal, 'bulk');
    await tapText(tester, 'Continue');

    step('Time a week');
    await tapText(tester, 'Normal');
    expect(rig.prefs.weekTime, 'normal');
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Continue');

    step('Where do you train?');
    await tapText(tester, 'Gym');
    expect(rig.prefs.place, 'gym');
    await tapText(tester, 'Continue');

    step('Your plan');
    expect(find.text('Full body'), findsWidgets);
    await tapText(tester, 'Change workouts');
    expect(title('Which muscles?'), findsOneWidget);
    await tapText(tester, 'Calves');
    await walkDays(tester);
    expect(find.text('My full body'), findsWidgets);
    await tapText(tester, 'Starting weights');
    await tester.tap(find.bySemanticsLabel(RegExp('^Heavier ')).first);
    await settle(tester);
    await tapText(tester, 'Done');
    expect(rig.lines, isEmpty);
    expect(rig.store.bytes, isEmpty);

    await tapText(tester, 'Start first workout');
    await settle(tester);

    expect(steps, [for (final s in OnboardingStep.values) s.saved]);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.prefs.setupDraft, isEmpty);
    expect(rig.model.state.started, isTrue);
    expect(rig.model.state.program.name, 'My full body');
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(find.textContaining('5RM'), findsNothing);
    expect(find.textContaining('Starting weight'), findsNothing);
  });

  testWidgets('onboarding.step-meter.label: one node "Step N of 6", a heading '
      'title, and Back and Leave setup', (tester) async {
    final semantics = tester.ensureSemantics();
    await at(tester, OnboardingStep.goals);
    expect(find.bySemanticsLabel('Step 3 of 6'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Leave setup'), findsOneWidget);
    expect(
      tester.getSemantics(title('Your goal')),
      matchesSemantics(label: 'Your goal', isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('onboarding.back: Back at every step and screen goes to the one '
      'before with its answer kept, Your plan keeps its scroll, and the first '
      'step has no Back', (tester) async {
    final rig = await at(tester, OnboardingStep.level);
    await tapText(tester, 'Hacker · Lv 99');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Bigger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'More');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Home');
    await tapText(tester, 'Continue');
    expect(title('What do you have at home?'), findsOneWidget);
    await tapText(tester, 'Light weights');
    await tapText(tester, 'Continue');
    expect(title('Your plan'), findsOneWidget);
    await tester.drag(find.byType(OnboardingScreen), const Offset(0, -300));
    await settle(tester);
    final planScroll = scrolled(tester);
    expect(planScroll, greaterThan(0));

    await goBack(tester);
    expect(title('What do you have at home?'), findsOneWidget);
    expect(checked(tester, 'Light weights'), isTrue);
    await tapText(tester, 'Continue');
    expect(scrolled(tester), planScroll);

    for (final (back, check) in [
      ('Place', 'Light weights'),
      ('Place', 'Home'),
      ('Time', 'More'),
      ('Goals', 'Bigger'),
      ('Level', 'Hacker · Lv 99'),
    ]) {
      await goBack(tester);
      expect(rig.prefs.onboarding, back);
      expect(checked(tester, check), isTrue, reason: back);
    }
    expect(planned(rig).programId, 'ppl');
    expect(rig.lines, isEmpty);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(title('Have a log already?'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsNothing);
  });

  testWidgets('onboarding.leave: Leave setup asks once, saying what is kept, '
      'and lands on Home; Home\'s Finish setup card resumes at the step left, '
      'stays after a relaunch, and Not now puts it away', (tester) async {
    final store = MemoryStore();
    Prefs(store)
      ..onboarding = 'Goals'
      ..level = 'regular';
    final rig = Rig(prefStore: store);
    await launch(tester, rig);
    await tapText(tester, 'Leaner');
    await tapLabel(tester, 'Leave setup');
    expect(find.text('Leave setup?'), findsOneWidget);
    expect(find.text('Kept: Regular, Leaner'), findsOneWidget);
    await tapText(tester, 'Cancel');
    expect(title('Your goal'), findsOneWidget);

    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Leave');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Finish setup'), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.prefs.bodyGoal, 'loseWeight');
    expect(rig.prefs.profileDue, isFalse);
    expect(rig.lines, isEmpty);

    await launch(tester, Rig(prefStore: store));
    expect(find.text('Finish setup'), findsOneWidget);
    await tapText(tester, 'Finish setup');
    expect(title('Your goal'), findsOneWidget);
    expect(checked(tester, 'Leaner'), isTrue);

    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Leave');
    await tapText(tester, 'Not now');
    expect(find.text('Finish setup'), findsNothing);
    expect(Prefs(store).setupLeft, isNull);
  });

  testWidgets('onboarding.slide: forward slides in from the right over 300 ms, '
      'back from the left; nothing moves with animations off', (tester) async {
    final rig = await at(tester, OnboardingStep.level);
    rig.model.changeSettings((p) => p.level = 'regular');
    await settle(tester);
    double left(String t) => tester.getTopLeft(title(t)).dx;

    await tester.tap(find.text('Continue').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(left('Your goal'), greaterThan(Space.lg));
    expect(left('Your level'), lessThan(Space.lg));
    expect(left('Your level'), greaterThan(-360 / 3));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(left('Your goal'), Space.lg);
    expect(title('Your level'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(left('Your level'), lessThan(Space.lg));
    expect(left('Your goal'), greaterThan(Space.lg));
    await settle(tester);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.text('Continue').last);
    await tester.pump();
    await tester.pump();
    expect(title('Your level'), findsNothing);
    expect(left('Your goal'), Space.lg);
  });

  group('onboarding.account', () {
    testWidgets('signed out: Start fresh, the primary, and Sign in', (
      tester,
    ) async {
      await at(tester, OnboardingStep.account);
      expect(find.text('Start fresh'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Start fresh')).dy,
        lessThanOrEqualTo(tester.getCenter(find.text('Sign in')).dy),
      );
      expect(find.text('Restore from a sync folder'), findsOneWidget);
    });

    testWidgets('onboarding.account.signed-in: who, a check, the backup line, '
        'and Continue', (tester) async {
      final rig = await at(tester, OnboardingStep.account, signedIn: true);
      expect(find.text('Sam Lifter'), findsOneWidget);
      expect(find.text('sam@​example.​com'), findsOneWidget);
      expect(find.text('Your log is backed up as you train.'), findsNothing);
      await tapText(tester, 'Continue');
      expect(title('Your level'), findsOneWidget);
      expect(rig.account.ui.signedIn, isTrue);
    });

    testWidgets('onboarding.account.notice: an error shows in red', (
      tester,
    ) async {
      final rig = await at(
        tester,
        OnboardingStep.account,
        server: Server()..offline = true,
      );
      await tapText(tester, 'Sign in');
      const said = 'No connection, so you are not signed in.';
      expect(find.text(said), findsOneWidget);
      expect(colorOf(tester, said), Palettes.fallback.red);
      await tapText(tester, 'Start fresh');
      expect(tester.takeException(), isNull);
      expect(title('Your level'), findsOneWidget);
      expect(rig.account.ui.notice, isNull);
    });

    testWidgets('onboarding.account.offer-restore: a backup unlike the empty '
        'phone offers Start fresh and Restore backup; the restore lands on '
        'Home with the backup\'s digest', (tester) async {
      final backup = Store(started())
        ..dispatch(
          now.minusDays(1),
          (s) => Commands.logBodyWeight(s, null, now.minusDays(1), 181.4),
        );
      final lines = logLines(backup.bytes);
      final rig = await at(
        tester,
        OnboardingStep.account,
        server: Server(backup: lines),
      );
      await tapText(tester, 'Sign in');
      expect(rig.account.ui.backup, BackupState.diverged);
      expect(find.text('Start fresh'), findsOneWidget);
      expect(
        find.text(
          'You have a backup of ${lines.length} entries. Restore it to use it on this phone.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Restore backup');
      await settle(tester);

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Finish setup'), findsNothing);
      expect(rig.prefs.onboarding, Onboarding.done);
      final want = Store(backup.bytes)..dispatch(now, Commands.merge);
      final phone = logLines(await rig.model.bytes());
      expect(digest(phone, now.date), digest(logLines(want.bytes), now.date));
      expect(phone.take(lines.length), lines);
    });
  });

  testWidgets('onboarding.account.restore-folder: a folder restore that '
      'never loaded does not end the setup once the program starts', (
    tester,
  ) async {
    await at(tester, OnboardingStep.account);
    await tapText(tester, 'Restore from a sync folder');
    await tapText(tester, 'Start fresh');
    expect(title('Your level'), findsOneWidget);
  });

  testWidgets('onboarding.level: three cards with their one-line meaning; '
      'Continue waits for a pick', (tester) async {
    final rig = await at(tester, OnboardingStep.level);
    for (final l in Level.values) {
      expect(find.text('${l.label} · Lv ${l.lv}'), findsOneWidget);
      expect(find.text(l.meaning), findsOneWidget);
    }
    await tapText(tester, 'Continue');
    expect(title('Your level'), findsOneWidget);
    await tapText(tester, 'Regular · Lv 50');
    expect(rig.prefs.level, 'regular');
    await tapText(tester, 'Continue');
    expect(title('Your goal'), findsOneWidget);
  });

  group('onboarding.starting-weights', () {
    testWidgets('one list of every exercise at its starting weight, the light '
        'start; a stepper moves by the plate step; I know my 5RMs fills a '
        'lift\'s rows; nothing is needed, and the start writes the weights '
        'shown', (tester) async {
      final rig = await onPlan(tester, goal: 'stronger', time: 'less');
      expect(planned(rig).programId, 'gzclp');
      await tapText(tester, 'Starting weights');
      expect(title('Starting weights'), findsOneWidget);
      expect(find.text('Squat T1'), findsOneWidget);
      expect(find.text('Squat T2'), findsOneWidget);
      expect(find.bySemanticsLabel('Squat T1 5-rep max'), findsNothing);
      await tapLabel(tester, 'Heavier Squat T1');
      await tapLabel(tester, 'Heavier Squat T1');
      expect(find.text('55 lb'), findsOneWidget);

      await tapText(tester, 'I know my 5RMs');
      const bench = 'Bench press 5-rep max';
      await typeNumber(tester, bench, '22.5');
      expect(find.text('A 5RM is 20 to 1500 lb.'), findsOneWidget);
      await typeNumber(tester, bench, '155');
      expect(find.text('A 5RM is 20 to 1500 lb.'), findsNothing);
      await tapText(tester, 'Done');
      expect(find.byType(StartingWeightsPage), findsNothing);
      await tester.dragUntilVisible(
        title('55 lb'),
        find.byType(Scrollable).last,
        const Offset(0, -200),
      );
      expect(rig.lines, isEmpty);

      await tapText(tester, 'Start first workout');
      final want = Store()
        ..dispatch(
          now,
          (s) => Commands.startProgram(
            s,
            {Lift.bench: 155},
            {Commands.weightKey('squat', Tier.t1): 55},
          ),
        );
      expect(rig.lines.take(logLines(want.bytes).length), logLines(want.bytes));
      expect(rig.model.state.fiveRm['bench'], 155);
      expect(rig.model.state.fiveRm['squat'], 45);
      for (final day in rig.model.state.program.days) {
        expect(Commands.missingWeight(rig.model.state, day), isNull);
      }
    });

    testWidgets('a Hacker meets the 5RM rows first', (tester) async {
      await onPlan(tester, level: 'hacker');
      await tapText(tester, 'Starting weights');
      expect(find.bySemanticsLabel('Squat 5-rep max'), findsOneWidget);
    });

    for (final (level, goal, program, first) in [
      (
        'noob',
        'loseWeight',
        'bbr',
        ['barbell_row 3x5+', 'bench 3x5+', 'squat 3x5+'],
      ),
      (
        'hacker',
        'stronger',
        'wendler',
        [
          'ohp 1x5+',
          'ohp 5x5',
          'dip 3x12',
          'chin_up 3x12',
          'hanging_leg_raise 3x12',
        ],
      ),
    ]) {
      testWidgets('a $level\'s plan, $program, goes through Starting weights '
          'to its first workout, which asks nothing', (tester) async {
        final rig = await onPlan(tester, goal: goal, level: level);
        expect(planned(rig).programId, program);
        await tapText(tester, 'Starting weights');
        await tapText(tester, 'Done');
        await tapText(tester, 'Start first workout');
        await settle(tester);
        final state = rig.model.state;
        expect(state.programId, program);
        expect([
          for (final e in state.sessionExercises()) '${e.id} ${e.scheme.label}',
        ], first);
        for (final day in state.program.days) {
          expect(Commands.missingWeight(state, day), isNull);
        }
        expect(find.byType(WorkoutFlow), findsOneWidget);
        expect(find.textContaining('5RM'), findsNothing);
        expect(find.textContaining('Starting weight'), findsNothing);
      });
    }
  });

  for (final broken in ['{"weights":{"squ', '[]', '{"weights":7}', '7']) {
    testWidgets('setup opens with $broken stored for its starting weights, '
        'and keeps its plan', (tester) async {
      final rig = await onPlan(tester);
      final plan = planned(rig).programId;
      final log = rig.lines;
      await rig.prefStore.put('setup_weights', broken);
      final again = Rig(prefStore: rig.prefStore);
      await launch(tester, again);
      expect(tester.takeException(), isNull);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(planned(again).programId, plan);
      expect(again.lines, log);
    });
  }

  test('a bad starting weight or 5RM beside good ones leaves the good ones, '
      'and they save and load again', () async {
    final store = MemoryStore();
    await store.put(
      'setup_weights',
      '{"weights":{"a":50,"b":"x","c":null},'
          '"fiveRm":{"${Lift.squat.id}":"225","${Lift.bench.id}":7,"no":"1"}}',
    );
    final draft = SetupDraft(Prefs(store));
    expect(draft.weights, {'a': 50});
    expect(draft.fiveRms, {Lift.squat: '225'});
    draft.setWeight('d', 60);
    final again = SetupDraft(Prefs(store));
    expect(again.weights, {'a': 50, 'd': 60});
    expect(again.fiveRms, {Lift.squat: '225'});
    again.clear();
    expect(store['setup_weights'], '');
  });

  testWidgets('onboarding.finish: Later ends setup on Home, the program '
      'started light, and Start workout there asks nothing', (tester) async {
    final rig = await onPlan(tester, goal: 'stronger', time: 'less');
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.prefs.profileDue, isTrue);
    expect(find.text('Finish setup'), findsNothing);
    final want = Store()..dispatch(now, Commands.setupLight);
    expect(rig.lines, logLines(want.bytes));
    await tapText(tester, 'Start workout');
    expect(find.byType(SessionScreen), findsOneWidget);
  });

  testWidgets('onboarding.program-later: setup left before Program, Start '
      'workout starts GZCLP light and opens its first set (ADR 88)', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.account);
    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Leave');
    await tapText(tester, 'Start workout');
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(rig.model.state.programId, 'gzclp');
    expect(rig.model.state.active, isNotNull);
    expect(find.text('Starting weights'), findsNothing);
  });

  testWidgets('onboarding.program-left: a plan picked, then setup left, is '
      'the program Start workout on Home opens', (tester) async {
    final rig = await onPlan(tester);
    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Leave');
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Start workout');
    expect(rig.model.state.programId, 'upper_lower');
    expect(rig.prefs.setupDraft, isEmpty);
  });

  testWidgets('onboarding.goals: Stronger, Bigger and Leaner write the body '
      'goal; a Recomp shows as Leaner; No goal is chosen in their place', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.goals);
    expect(find.text('Continue'), findsOneWidget);
    for (final (label, goal) in [
      ('Stronger', 'stronger'),
      ('Bigger', 'bulk'),
      ('Leaner', 'loseWeight'),
    ]) {
      await tapText(tester, label);
      expect(rig.prefs.bodyGoal, goal);
    }
    rig.model.changeSettings((p) => p.bodyGoal = 'recomp');
    await settle(tester);
    expect(
      tester
          .widgetList<VisualTile>(find.byType(VisualTile))
          .singleWhere((t) => t.selected == true)
          .label,
      'Leaner',
    );
    await tapText(tester, 'No goal');
    expect(rig.prefs.bodyGoal, Aim.none);
    await tapText(tester, 'Continue');
    expect(title('Time a week'), findsOneWidget);
    expect(rig.lines, isEmpty);
  });

  testWidgets('onboarding.time: each goal and time puts its plan\'s program '
      'in use in the setup\'s own log, and each card says its days and '
      'hours', (tester) async {
    final rig = await at(tester, OnboardingStep.time);
    for (final aim in [null, ...Aim.values]) {
      rig.model.changeSettings((p) => p.bodyGoal = aim?.goal.name);
      await settle(tester);
      for (final t in WeekTime.values) {
        expect(
          find.text(timeLine(rig.model.state, aim, t)),
          findsOneWidget,
          reason: '$aim $t',
        );
        await tapText(tester, t.label);
        expect(
          planned(rig).programId,
          planFor(Level.regular, aim, t).program,
          reason: '$aim $t',
        );
      }
    }
    expect(rig.lines, isEmpty);
  });

  testWidgets('onboarding.plan.week: Your plan states the plan\'s days a '
      'week; a Change workouts change keeps them in "My GZCLP"', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Stronger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Less');
    expect(find.text('2 to 3 days, 1 to 1.5 hours a week'), findsOneWidget);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Gym');
    await tapText(tester, 'Continue');
    expect(title('Your plan'), findsOneWidget);
    expect(
      find.textContaining('2 days a week, about 41 min each'),
      findsOneWidget,
    );
    expect(find.textContaining('cardio'), findsNothing);
    await tapText(tester, 'Change workouts');
    await tapText(tester, 'Calves');
    await walkDays(tester);
    final own = planned(rig).program;
    expect(own.name, 'My GZCLP');
    expect(own.days, hasLength(4));
    expect(planned(rig).workoutsAWeek, 2);
    await tapText(tester, 'Later');
    expect(rig.model.state.program.name, 'My GZCLP');
    expect(rig.model.state.workoutsAWeek, 2);
  });

  testWidgets('onboarding.plan.cardio: Leaner\'s and no goal\'s plans hold '
      'their cardio inside the time a week and say its days and minutes; the '
      'cardio goal follows the plan', (tester) async {
    final rig = await at(tester, OnboardingStep.goals);
    Future<void> toPlan() async {
      await tapText(tester, 'Continue');
      await tapText(tester, 'Gym');
      await tapText(tester, 'Continue');
    }

    Future<void> toGoal() async {
      for (var i = 0; i < 3; i++) {
        await goBack(tester);
      }
    }

    await tapText(tester, 'Leaner');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, 30);
    await toPlan();
    expect(
      find.textContaining('3 days of lifting a week, about 36 min each'),
      findsOne,
    );
    expect(find.textContaining('1 day of cardio, 30 min\n'), findsOne);
    await toGoal();
    await tapText(tester, 'No goal');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, 50);
    await toPlan();
    expect(
      find.textContaining('2 days of lifting a week, about 36 min each'),
      findsOne,
    );
    expect(find.textContaining('2 days of hard cardio, 25 min each'), findsOne);
    await toGoal();
    await tapText(tester, 'Bigger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, Prefs.cardioGoalDefault);
  });

  group('onboarding.place', () {
    testWidgets('Gym or Home, and at home what is there; Continue waits for '
        'a pick', (tester) async {
      final rig = await at(tester, OnboardingStep.place);
      expect(title('Where do you train?'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(title('Where do you train?'), findsOneWidget);
      await tapText(tester, 'Gym');
      expect(rig.prefs.place, 'gym');
      await tapText(tester, 'Home');
      expect(rig.prefs.place, 'bodyweight');
      await tapText(tester, 'Continue');
      expect(title('What do you have at home?'), findsOneWidget);
      for (final p in Place.values.where((p) => p.home)) {
        await tapText(tester, p.label);
        expect(rig.prefs.place, p.name);
        expect(checked(tester, p.label), isTrue);
      }
      await tapText(tester, 'Continue');
      expect(title('Your plan'), findsOneWidget);
    });

    testWidgets('Bodyweight only: each exercise the gear does not allow is '
        'swapped on Your plan for one that trains the same muscle, saying '
        'which it replaced, and Change workouts offers only what fits', (
      tester,
    ) async {
      final rig = await onPlan(tester, place: Place.bodyweight);
      final gear = {...Place.bodyweight.gear};
      final fitted = fold(
        planned(rig),
        fitPlace(planned(rig), Place.bodyweight).events,
      );
      expect(fitted.program.name, 'My upper, lower');
      for (final d in fitted.program.days) {
        for (final s in fitted.slots(fitted.program, d)) {
          expect(fitsGear(fitted.builtins, s.ex, gear), isTrue, reason: s.ex);
        }
      }
      expect(find.textContaining('In place of '), findsWidgets);
      expect(find.text('My upper, lower'), findsOneWidget);

      await tapText(tester, 'Change workouts');
      await tapShown(tester, 'Continue');
      final offered = tester
          .widgetList<FigureRow>(find.byType(FigureRow))
          .map((r) => r.id);
      expect(offered, isNotEmpty);
      for (final id in offered) {
        expect(fitsGear(fitted.builtins, id, gear), isTrue, reason: id);
      }
      await walkDays(tester);
      expect(rig.lines, isEmpty);
    });

    testWidgets('at the gym the preset stays a preset', (tester) async {
      final rig = await onPlan(tester);
      expect(fitPlace(planned(rig), Place.gym).events, isEmpty);
      expect(find.textContaining('In place of '), findsNothing);
    });
  });

  testWidgets('onboarding.program: Your plan shows each workout with a small '
      'body map, its muscles and each exercise at its starting weight; a '
      'weight opens Starting weights', (tester) async {
    final rig = await onPlan(tester);
    final program = planned(rig).program;
    expect(program.id, 'upper_lower');
    expect(find.byType(MuscleMap), findsNWidgets(program.days.length));
    for (final d in ['Upper A', 'Lower A', 'Upper B', 'Lower B']) {
      expect(find.text(d), findsOneWidget, reason: d);
    }
    expect(find.text('45 lb'), findsWidgets);
    await tapText(tester, '45 lb');
    expect(title('Starting weights'), findsOneWidget);
  });

  testWidgets('onboarding.program.counts: each workout counts its exercises '
      'per muscle, "Back 2", and the week sums them under "Each week" '
      '(Eric 2026-12-17)', (tester) async {
    final rig = await onPlan(tester);
    final state = planned(rig);
    final program = state.program;
    String chips(Map<MuscleGroup, int> n) =>
        [for (final MapEntry(:key, :value) in n.entries) '${key.label} $value']
            .join(', ');
    String shown(Finder within) => [
      for (final t in tester.widgetList<Tag>(
        find.descendant(of: within, matching: find.byType(Tag)),
      ))
        t.text,
    ].join(', ');
    final rows = find.byType(MuscleCounts);
    expect(rows, findsNWidgets(program.days.length + 1));
    expect(find.text('Each week'), findsOneWidget);
    expect(
      shown(rows.first),
      chips(
        muscleCounts(state.builtins, [
          for (final d in program.days)
            for (final s in state.slots(program, d)) s.ex,
        ]),
      ),
    );
    expect(shown(rows.at(1)), 'Chest 1, Back 2, Shoulders 1, Arms 1');
    for (final (i, d) in program.days.indexed) {
      expect(
        shown(rows.at(i + 1)),
        chips(
          muscleCounts(state.builtins, [
            for (final s in state.slots(program, d)) s.ex,
          ]),
        ),
        reason: d.title,
      );
    }

    await tapText(tester, 'Change workouts');
    expect(title('Which muscles?'), findsOneWidget);
    expect(
      shown(find.byType(MuscleCounts)),
      'Chest 1, Back 2, Shoulders 1, Arms 1',
    );
  });

  test('muscleCounts counts an exercise once per group its primary muscles '
      'fall in, in group order, and leaves out groups none trains', () {
    const b = Builtins();
    expect(muscleCounts(b, const []), isEmpty);
    expect(muscleCounts(b, const ['squat']), {MuscleGroup.legs: 1});
    expect(
      muscleCounts(b, const [
        'squat',
        'deadlift',
        'bench',
      ]).entries.map((e) => (e.key, e.value)),
      [(MuscleGroup.chest, 1), (MuscleGroup.pull, 1), (MuscleGroup.legs, 2)],
    );
  });

  testWidgets('onboarding.program.others: See other programs opens a sheet '
      'listing every program once, and a pick there is Your plan\'s checked '
      'pick', (tester) async {
    final rig = await onPlan(tester);
    await tapText(tester, 'See other programs');
    final sheet = find.byType(Sheet);
    for (final p in Programs.all) {
      expect(
        find.descendant(of: sheet, matching: find.text(p.name)),
        findsOneWidget,
        reason: p.id,
      );
    }
    await tester.tap(
      find.descendant(of: sheet, matching: find.text('Bro split')),
    );
    await settle(tester);
    expect(planned(rig).programId, 'bro');
    expect(find.text('Programs').hitTestable(), findsNothing);
    final row = tester
        .widgetList<CheckRow>(find.byType(CheckRow))
        .where((r) => r.text == 'Bro split');
    expect(row.where((r) => r.on), hasLength(1));
    expect(rig.lines, isEmpty);
  });

  testWidgets('onboarding.days: Change workouts walks each workout; untouched '
      'it keeps the preset, a change makes one program of your own, and a '
      'second walk with no change keeps it as it is', (tester) async {
    final rig = await onPlan(tester);
    await tapText(tester, 'Change workouts');
    expect(title('Which muscles?'), findsOneWidget);
    await walkDays(tester);
    expect(planned(rig).programId, 'upper_lower');
    expect(planned(rig).customPrograms, isEmpty);

    await tapText(tester, 'Change workouts');
    await tapText(tester, 'Calves');
    await walkDays(tester);
    final own = planned(rig).customPrograms.keys.single;
    expect(planned(rig).programId, own);
    final lines = rig.prefs.setupDraft;

    await tapText(tester, 'Change workouts');
    await walkDays(tester);
    expect(rig.prefs.setupDraft, lines);
    expect(rig.lines, isEmpty);
  });

  testWidgets('onboarding.too-long: Change workouts keeps nothing '
      'too long to back up; the change stays on screen until it is '
      'discarded', (tester) async {
    final store = MemoryStore();
    Prefs(store).onboarding = 'Program';
    final rig = Rig(prefStore: store);
    SetupDraft(rig.prefs)
        .apply(Commands.saveProgram(planned(rig), fullProgram(), use: true));
    await launch(tester, rig);
    final kept = rig.prefs.setupDraft;
    await tester.dragUntilVisible(
      find.text('Change workouts'),
      find.byType(OnboardingScreen),
      const Offset(0, -500),
      maxIteration: 200,
    );
    await tapText(tester, 'Change workouts');
    await tapText(tester, 'Calves');
    while (find.text('Continue').hitTestable().evaluate().isNotEmpty) {
      await tapShown(tester, 'Continue');
    }
    await tapShown(tester, 'Done');
    expect(title('Too long to save'), findsOneWidget);
    expect(rig.prefs.setupDraft, kept);
    await tapShown(tester, 'Keep editing');
    expect(find.byType(WorkoutsPage), findsOneWidget);
    await tapShown(tester, 'Done');
    await tapShown(tester, 'Discard');
    expect(find.byType(WorkoutsPage), findsNothing);
    expect(rig.prefs.setupDraft, kept);
  });

  testWidgets('onboarding.days-place: where the place does not offer every '
      'exercise of your program, Back from Change workouts writes only what '
      'you changed, and Discard nothing', (tester) async {
    Future<Rig> atHome(Program Function(AppState) own) async {
      final store = MemoryStore();
      Prefs(store)
        ..onboarding = 'Program'
        ..place = Place.homeGym.name;
      final rig = Rig(prefStore: store);
      final state = planned(rig);
      SetupDraft(rig.prefs)
          .apply(Commands.saveProgram(state, own(state), use: true));
      await launch(tester, rig);
      await tester.dragUntilVisible(
        find.text('Change workouts'),
        find.byType(OnboardingScreen),
        const Offset(0, -500),
        maxIteration: 200,
      );
      return rig;
    }

    var rig = await atHome((s) {
      final draft = programDraft(s, 'upper_lower');
      return Program('', 'Mine', draft.days, draft.from);
    });
    var kept = rig.prefs.setupDraft;
    await tapText(tester, 'Change workouts');
    await goBack(tester);
    expect(find.byType(WorkoutsPage), findsNothing);
    expect(rig.prefs.setupDraft, kept);
    await tapText(tester, 'Change workouts');
    await tapText(tester, 'Calves');
    await goBack(tester);
    expect(find.byType(WorkoutsPage), findsNothing);
    expect(rig.prefs.setupDraft, isNot(kept));

    await tester.pumpWidget(const SizedBox());
    rig = await atHome((s) {
      final full = fullProgram(
        over: -20,
        moves: (id) => fitsGear(s.builtins, id, {...Place.homeGym.gear}),
      );
      final [first, ...days] = full.days;
      return Program(full.id, full.name, [
        ProgramDay(first.id, first.title, [
          const Slot('leg_curl', Tier.custom, Wave(3, [8, 8, 8])),
          ...first.slots.skip(1),
        ]),
        ...days,
      ], full.from);
    });
    kept = rig.prefs.setupDraft;
    await tapText(tester, 'Change workouts');
    await tapText(tester, 'Calves');
    await goBack(tester);
    expect(title('Too long to save'), findsOneWidget);
    await tapShown(tester, 'Discard');
    expect(find.byType(WorkoutsPage), findsNothing);
    expect(rig.prefs.setupDraft, kept);
  });

  testWidgets('onboarding.too-long-own: Build your own is measured with the '
      'setup it is saved over', (tester) async {
    const from = 'chest_back_arms_legs';
    final store = MemoryStore();
    Prefs(store).onboarding = 'Program';
    final rig = Rig(prefStore: store);
    SetupDraft(rig.prefs).apply(Commands.chooseProgram(planned(rig), from));
    await launch(tester, rig);
    final kept = rig.prefs.setupDraft;
    await tapText(tester, 'Build your own');
    final build = tester
        .widget<ProgramBuilder>(find.byType(ProgramBuilder))
        .onBuilt!;
    Program own(int over) {
      final p = fullProgram(over: over, from: from);
      return Program('', p.name, p.days);
    }

    expect(() => build(own(1)), throwsA(isA<PlanProblem>()));
    expect(rig.prefs.setupDraft, kept);
    build(own(0));
    await settle(tester);
    expect(planned(rig).program.name, 'Full');
  });

  test('a preset grown too long to copy keeps its exercises at home', () {
    var state = fold(AppState(), Commands.chooseProgram(AppState(), 'bro'));
    for (final m in Catalog.all) {
      if (m.id == 'push_up') continue;
      for (final d in state.program.days) {
        state = fold(
          state,
          Commands.addExercise(state, state.program, d, m.name),
        );
      }
    }
    final fit = fitPlace(state, Place.homeGym);
    expect(fit.swapped, isEmpty);
  });

  testWidgets('onboarding.next-once: a second tap on a step that already '
      'slid away does not skip the next step, and Start first workout writes '
      'once', (tester) async {
    final rig = await at(tester, OnboardingStep.account);
    var c = tester.getCenter(find.text('Start fresh').last);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(c);
    await settle(tester);
    expect(title('Your level'), findsOneWidget);
    expect(rig.lines, isEmpty);

    final plan = await onPlan(tester, goal: 'stronger', time: 'less');
    c = tester.getCenter(find.text('Start first workout').last);
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(c);
    await settle(tester);
    final want = logLines((Store()..dispatch(now, Commands.setupLight)).bytes);
    expect(plan.lines.take(want.length), want);
    expect(plan.lines.skip(want.length), hasLength(1));
    expect(plan.lines.last, contains('"type":"session_start"'));
  });

  testWidgets('onboarding.program.build-own: Build your own opens the '
      'builder at its review with the setup\'s answers filled in; backing out '
      'untouched asks nothing; the program saved is the setup\'s pick, '
      'written only at the start', (tester) async {
    final rig = await onPlan(tester);
    await tapText(tester, 'Build your own');
    expect(find.byType(OnboardingScreen).hitTestable(), findsNothing);
    expect(title('Your program'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^4\W+workouts'), findRichText: true),
      findsOneWidget,
    );
    await tester.dragUntilVisible(
      title('Where you train'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    expect(title('Gym'), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.text('Discard this program?'), findsNothing);
    expect(find.byType(OnboardingScreen).hitTestable(), findsOneWidget);

    await tapText(tester, 'Build your own');
    await tester.enterText(find.byType(EditableText).first, 'Mine');
    await tester.pump();
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(find.byType(OnboardingScreen).hitTestable(), findsOneWidget);
    expect(rig.prefs.onboarding, 'Program');
    expect(planned(rig).program.name, 'Mine');
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Start first workout');
    expect(rig.model.state.started, isTrue);
    expect(rig.model.state.program.name, 'Mine');
    for (final day in rig.model.state.program.days) {
      expect(Commands.missingWeight(rig.model.state, day), isNull);
    }
  });

  testWidgets('onboarding.measure: the step log marks Start fresh skipped, No '
      'goal finished with its kind, each Back, each screen of Change '
      'workouts, Build your own and its discard, and Your plan finished as '
      'it ends the setup; never a weight', (tester) async {
    final rig = Rig();
    await launch(tester, rig);
    late List<Map<String, dynamic>> lines;
    await tapText(tester, 'Start fresh');
    await tapText(tester, 'Regular · Lv 50');
    await tapText(tester, 'Continue');
    await tapText(tester, 'No goal');
    await tapText(tester, 'Continue');
    await goBack(tester);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Gym');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Change workouts');
    await walkDays(tester);
    await tapText(tester, 'Build your own');
    await tapLabel(tester, 'Back');
    lines = stepLines(tester);
    await tapText(tester, 'Later');
    await rig.model.bytes();
    String line(Map<String, dynamic> l) =>
        [l['step'], ?l['screen'], ?l['sub'], l['mark'], ?l['answer']].join(' ');
    final said = lines.map(line).toList();
    expect(said.take(9), [
      'Account shown',
      'Account skipped',
      'Level shown',
      'Level finished regular',
      'Goals shown',
      'Goals finished none',
      'Time shown',
      'Time back',
      'Goals shown',
    ]);
    expect(said, contains('Program Days 0 shown'));
    expect(said, contains('Program Days 1 shown'));
    expect(said, contains('Program Days back'));
    expect(said, contains('Program Build shown'));
    expect(said, contains('Program Build discarded'));
    for (final l in lines) {
      expect(
        l.keys.toSet().difference({
          'at',
          'step',
          'screen',
          'sub',
          'mark',
          'answer',
          'level',
        }),
        isEmpty,
      );
    }
    expect(rig.prefs.onboarding, Onboarding.done);
  });
}
