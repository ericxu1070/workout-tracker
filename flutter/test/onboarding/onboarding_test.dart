import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/body_goal.dart' show programReasons;
import 'package:repsilon/settings_ui/setup_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart' show BirthYear;
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import '../account/account_model_test.dart' show Server;
import 'harness.dart';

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

/// Taps the first [text] on screen, past copies a closed list still holds.
Future<void> tapShown(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).hitTestable().first);
  await settle(tester);
}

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

    testWidgets('a killed app resumes at the saved Kotlin step name, and an '
        'unknown name restarts', (tester) async {
      await at(tester, OnboardingStep.bodyWeight);
      expect(title('Body weight'), findsOneWidget);

      final store = MemoryStore();
      Prefs(store).onboarding = 'Welcome';
      await launch(tester, Rig(prefStore: store));
      expect(title('Have a log already?'), findsOneWidget);
    });
  });

  testWidgets('onboarding.step-order, onboarding.writes-through: a first '
      'launch walks every step to Home, each answer written as Settings '
      'writes it', (tester) async {
    final rig = Rig();
    final want = Store();
    final program = Programs.of('full_body');
    await launch(tester, rig);
    final steps = <String>[];
    void step(String t) {
      expect(title(t), findsOneWidget);
      steps.add(rig.prefs.onboarding!);
    }

    step('Have a log already?');
    await tapText(tester, 'Skip');

    step('Goals');
    await tapText(tester, 'Get stronger');
    expect(rig.prefs.bodyGoal, 'stronger');
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Continue');

    step('Program');
    await tapShown(tester, program.name);
    want.dispatch(now, (s) => Commands.chooseProgram(s, program.id));
    expect(rig.lines, logLines(want.bytes));
    await tapText(tester, 'Continue');

    step('Starting weights');
    await typeFiveRms(tester);
    await tapText(tester, 'Continue');
    want.dispatch(
      now,
      (s) => Commands.setup({
        for (final MapEntry(:key, :value) in fiveRms.entries)
          key: int.parse(value),
      }, program.id),
    );
    expect(rig.lines, logLines(want.bytes));

    step('Your body');
    await tapText(tester, 'Female');
    expect(rig.prefs.bodyFemale, isTrue);
    await tapText(tester, 'Continue');

    step('Body weight');
    expect(find.text('170.0'), findsOneWidget);
    await tapLabel(tester, 'Heavier');
    await tapLabel(tester, 'Heavier');
    await tapText(tester, 'Save 172.0 lb');
    want.dispatch(now, (s) => Commands.logBodyWeight(s, null, now, 172));
    expect(rig.lines, logLines(want.bytes));

    step('Reminders');
    await tapText(tester, 'Finish setup');

    expect(steps, [for (final s in OnboardingStep.values) s.saved]);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.model.state.programId, program.id);
  });

  testWidgets('onboarding.step-meter.label: one node "Step N of 7", a heading '
      'title, and Back and Leave setup', (tester) async {
    final semantics = tester.ensureSemantics();
    await at(tester, OnboardingStep.goals);
    expect(find.bySemanticsLabel('Step 2 of 7'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Leave setup'), findsOneWidget);
    expect(
      tester.getSemantics(title('Goals')),
      matchesSemantics(label: 'Goals', isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('onboarding.back: Back and the system Back go to the previous '
      'step with its answer kept; the first step has no Back', (tester) async {
    final rig = await at(tester, OnboardingStep.program);
    final program = Programs.of('full_body');
    await tapShown(tester, program.name);
    await tapText(tester, 'Continue');
    expect(title('Starting weights'), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(title('Program'), findsOneWidget);
    expect(rig.model.state.programId, program.id);
    expect(rig.prefs.onboarding, 'Program');

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(title('Goals'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(title('Have a log already?'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsNothing);
  });

  testWidgets('onboarding.leave: Leave setup ends it for good, keeping every '
      'answer, on Home', (tester) async {
    final rig = await at(tester, OnboardingStep.body);
    await tapText(tester, 'Female');
    await tapLabel(tester, 'Leave setup');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.prefs.bodyFemale, isTrue);
  });

  testWidgets('onboarding.slide: forward slides in from the right over 300 ms, '
      'back from the left; nothing moves with animations off', (tester) async {
    await at(tester, OnboardingStep.goals);
    double left(String t) => tester.getTopLeft(title(t)).dx;

    await tester.tap(find.text('Continue').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(left('Program'), greaterThan(Space.lg));
    expect(left('Goals'), lessThan(Space.lg));
    expect(left('Goals'), greaterThan(-360 / 3));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(left('Program'), Space.lg);
    expect(title('Goals'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(left('Goals'), lessThan(Space.lg));
    expect(left('Program'), greaterThan(Space.lg));
    await settle(tester);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.text('Continue').last);
    await tester.pump();
    await tester.pump();
    expect(title('Goals'), findsNothing);
    expect(left('Program'), Space.lg);
  });

  group('onboarding.account', () {
    testWidgets('signed out: Skip and Sign in, and the Google line', (
      tester,
    ) async {
      await at(tester, OnboardingStep.account);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        find.text(
          'Uses your Google account. You can sign in later in Settings.',
        ),
        findsOneWidget,
      );
      expect(find.text('Restore from a sync folder'), findsOneWidget);
    });

    testWidgets('onboarding.account.signed-in: who, a check, the backup line, '
        'and Continue', (tester) async {
      final rig = await at(tester, OnboardingStep.account, signedIn: true);
      expect(find.text('Sam Lifter'), findsOneWidget);
      expect(find.text('sam@​example.​com'), findsOneWidget);
      expect(find.text('Your log is backed up as you train.'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(title('Goals'), findsOneWidget);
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
      expect(colorOf(tester, said), Palettes.darkBlue.red);
      await tapText(tester, 'Skip');
      expect(tester.takeException(), isNull);
      expect(title('Goals'), findsOneWidget);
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
    await tapText(tester, 'Skip');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue');
    await typeFiveRms(tester);
    await tapText(tester, 'Continue');
    expect(title('Your body'), findsOneWidget);
  });

  group('onboarding.starting-weights', () {
    testWidgets('Continue waits for every 5RM, saying so; a decimal is kept '
        'as typed, never read as whole pounds; Skip starts light', (
      tester,
    ) async {
      final rig = await at(tester, OnboardingStep.startingWeights);
      const light =
          'Skip to start light: the empty bar, 95 lb on the deadlift. The '
          'program adds weight as you go.';
      expect(find.text(light), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(title('Starting weights'), findsOneWidget);
      final squat = find.descendant(
        of: find.bySemanticsLabel('Squat 5-rep max'),
        matching: find.byType(EditableText),
      );
      await tester.enterText(squat, '22.5');
      await tester.pump();
      expect(find.text('22.5'), findsOneWidget);
      expect(find.text('Enter all four 5RMs to continue.'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(title('Starting weights'), findsOneWidget);
      await tester.enterText(squat, '');
      await tester.pump();
      expect(find.text('Enter all four 5RMs to continue.'), findsNothing);
      await tapText(tester, 'Skip');
      expect(title('Your body'), findsOneWidget);
      final want = Store()..dispatch(now, Commands.setupLight);
      expect(rig.lines, logLines(want.bytes));
      expect(rig.model.state.started, isTrue);
    });

    testWidgets('onboarding.starting-weights.first-workout: setup finished '
        'with no weights, the first workout starts with nothing asked', (
      tester,
    ) async {
      final rig = await at(tester, OnboardingStep.goals);
      await tapText(tester, 'Bulk');
      await tapText(tester, 'Continue');
      await tapText(tester, 'Continue');
      await tapText(tester, 'Skip');
      await tapText(tester, 'Continue');
      await tapText(tester, 'Skip');
      await tapText(tester, 'Finish setup');
      expect(find.byType(HomeScreen), findsOneWidget);

      await tapText(tester, 'Start workout');
      expect(find.byType(SetupScreen), findsNothing);
      expect(find.byType(WorkoutFlow), findsOneWidget);
      await tapText(tester, 'Start or log');
      await tapText(tester, 'Start workout');
      expect(rig.model.state.active?.program.id, 'upper_lower');
      expect(find.textContaining('5RM'), findsNothing);
      expect(find.textContaining('Starting weight'), findsNothing);
      expect(
        rig.model.state.sessionExercises().map((e) => e.weight),
        everyElement(isNotNull),
      );
    });

    testWidgets('onboarding.starting-weights.started: a restored log lists '
        'each 5RM read-only', (tester) async {
      await at(tester, OnboardingStep.startingWeights, log: started());
      expect(find.text('225 lb'), findsOneWidget);
      expect(find.text('105 lb'), findsOneWidget);
      expect(
        find.text("Change a lift's weight from the Workout tab."),
        findsOneWidget,
      );
      expect(find.text('Skip'), findsNothing);
      expect(find.byType(EditableText), findsNothing);
    });
  });

  testWidgets('onboarding.body: Gender, Build and Birth year write at once', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.body);
    await tapText(tester, 'Bodybuilder');
    expect(rig.prefs.bodyBuild, 'bodybuilder');
    await tapLabel(tester, 'Earlier birth year');
    expect(rig.prefs.birthYear, now.date.year - 30);
    expect(
      find.text('Optional: compares your lifts with lifters your age.'),
      findsOneWidget,
    );
  });

  testWidgets('onboarding.birth-year: held steppers repeat and speed up; '
      'the year types, and a year out of range or none cannot be saved', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.body);
    final earlier = find.bySemanticsLabel('Earlier birth year').last;
    await tester.ensureVisible(earlier);
    await tester.pump();
    final g = await tester.startGesture(tester.getCenter(earlier));
    await tester.pump(const Duration(milliseconds: 400 + 70 * 13 + 35 * 10));
    await g.up();
    await settle(tester);
    expect(rig.prefs.birthYear, now.date.year - 30 - 23);

    Future<void> typeYear(String v) async {
      await tester.enterText(
        find.descendant(
          of: find.byType(BirthYear),
          matching: find.byType(EditableText),
        ),
        v,
      );
      await tester.pump();
    }

    const plain = 'Enter a year from 1940 to 2017.';
    await typeYear('1985');
    expect(rig.prefs.birthYear, 1985);
    expect(find.text(plain), findsNothing);
    for (final bad in ['1900', '2020', '19', '']) {
      await typeYear(bad);
      expect(rig.prefs.birthYear, 1985, reason: bad);
      expect(find.text(plain), findsOneWidget, reason: bad);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    expect(find.text(plain), findsNothing);
    expect(find.text('1985'), findsOneWidget);
  });

  testWidgets('onboarding.body-weight.guess: with no weigh-in, Save waits '
      'for a move off the 170 lb guess', (tester) async {
    final rig = await at(tester, OnboardingStep.bodyWeight);
    await tapText(tester, 'Save 170.0 lb');
    expect(title('Body weight'), findsOneWidget);
    expect(rig.lines, isEmpty);
    await tapLabel(tester, 'Heavier');
    await tapLabel(tester, 'Lighter');
    await tapText(tester, 'Save 170.0 lb');
    expect(rig.model.state.bodyWeights.values.single.lb, 170);
    expect(title('Reminders'), findsOneWidget);
  });

  testWidgets('onboarding.program-later: setup left before Program, the '
      'first workout shows GZCLP and a tap changes it', (tester) async {
    final rig = await at(tester, OnboardingStep.account);
    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Start workout');
    final upperLower = find.text('Upper, lower');
    expect(upperLower.hitTestable(), findsNothing);
    await tester.ensureVisible(find.text('GZCLP').first);
    await tester.tap(find.text('GZCLP').first);
    await settle(tester);
    await tester.ensureVisible(upperLower);
    await settle(tester);
    expect(upperLower.hitTestable(), findsOneWidget);
    await tapText(tester, 'Upper, lower');
    expect(rig.model.state.programId, 'upper_lower');
    await typeFiveRms(tester);
    await tapText(tester, 'Start program');
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(rig.model.state.programId, 'upper_lower');
  });

  testWidgets('onboarding.body-weight: today\'s weigh-in is edited, not '
      'doubled', (tester) async {
    final log = Store(started())
      ..dispatch(now, (s) => Commands.logBodyWeight(s, null, now, 180));
    final rig = await at(tester, OnboardingStep.bodyWeight, log: log.bytes);
    expect(find.text('180.0'), findsOneWidget);
    await tapLabel(tester, 'Lighter');
    await tapText(tester, 'Save 179.9 lb');
    expect(rig.model.state.bodyWeights.values.single.lb, 179.9);
    expect(title('Reminders'), findsOneWidget);
  });

  testWidgets('onboarding.goals: the body goal and the cardio goal write as '
      'Settings writes them; a goal chooses its first suggested program', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.goals);
    final before = rig.prefs.cardioGoalMin;
    await tapLabel(tester, 'Larger weekly cardio goal');
    expect(rig.prefs.cardioGoalMin, greaterThan(before));
    expect(rig.prefs.bodyGoal, isNull);
    for (final g in ['Get stronger', 'Lose weight', 'Recomp', 'Bulk']) {
      expect(find.text(g), findsOneWidget);
    }
    await tapText(tester, 'Lose weight');
    expect(rig.prefs.bodyGoal, 'loseWeight');
    expect(rig.model.state.programId, 'full_body');
    await tapText(tester, 'Bulk');
    expect(rig.prefs.bodyGoal, 'bulk');
    expect(rig.model.state.programId, 'upper_lower');
    expect(rig.model.state.started, isFalse);
  });

  testWidgets('onboarding.reminders: turning one on asks for notifications', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.reminders, allowed: false);
    await tapLabel(tester, 'Stretch reminder');
    expect(rig.prefs.stretchReminder, isTrue);
    expect(rig.alarms.prompts, 1);
    expect(
      find.text('Turning one on asks to allow notifications.'),
      findsOneWidget,
    );
  });

  testWidgets('onboarding.look: the cut Appearance step resumes as done, '
      'and Reminders finishes setup', (tester) async {
    final store = MemoryStore();
    Prefs(store).onboarding = 'Look';
    final rig = Rig(prefStore: store);
    await launch(tester, rig);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);

    await at(tester, OnboardingStep.reminders);
    await tapText(tester, 'Finish setup');
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('onboarding.next-once: a second tap on a step that already '
      'slid away does not skip the next step', (tester) async {
    for (final (step, button, then, lines) in [
      (OnboardingStep.account, 'Skip', 'Goals', 0),
      (OnboardingStep.goals, 'Continue', 'Program', 0),
      (
        OnboardingStep.startingWeights,
        'Skip',
        'Your body',
        logLines((Store()..dispatch(now, Commands.setupLight)).bytes).length,
      ),
    ]) {
      final rig = await at(tester, step);
      final at0 = tester.getCenter(find.text(button).last);
      await tester.tapAt(at0);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at0);
      await settle(tester);
      expect(title(then), findsOneWidget, reason: step.name);
      expect(rig.lines, hasLength(lines), reason: step.name);
    }
    final rig = await at(tester, OnboardingStep.reminders);
    final end = tester.getCenter(find.text('Finish setup'));
    await tester.tapAt(end);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(end);
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
  });

  testWidgets('onboarding.program.suggested: the programs for the goal first, '
      'each with its reason; Show all programs lists every preset', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Bulk');
    await tapText(tester, 'Continue');
    expect(find.text('Suggested for your goal: bulk.'), findsOneWidget);
    for (final id in ['upper_lower', 'ppl']) {
      expect(
        find.text(Programs.of(id).name).hitTestable(),
        findsOneWidget,
        reason: id,
      );
      expect(find.text(programReasons[id]!), findsOneWidget, reason: id);
    }
    final bro = find.text('Bro split');
    expect(bro.hitTestable(), findsNothing);
    await tapText(tester, 'Show all programs');
    await tester.ensureVisible(bro);
    await settle(tester);
    expect(bro.hitTestable(), findsOneWidget);
    await tapText(tester, 'Bro split');
    expect(rig.model.state.programId, 'bro');
  });

  testWidgets('onboarding.program.build-own: Build your own program opens '
      'the program builder before the start, and the program saved is the '
      'one in use', (tester) async {
    final rig = await at(tester, OnboardingStep.program);
    await tapText(tester, 'Build your own program');
    expect(find.byType(OnboardingScreen).hitTestable(), findsNothing);
    expect(find.text('Name your program'), findsOneWidget);
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
    await tapText(tester, 'Add exercise');
    await tester.enterText(find.byType(EditableText), 'Squat');
    await tester.pump();
    await tapText(tester, 'Squat');
    await tapText(tester, 'Add 1\u00a0exercise');
    for (var i = 0; i < 3; i++) {
      await tapText(tester, 'Next');
    }
    await tapText(tester, 'Save program');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 410)),
    );
    await settle(tester);
    final made = rig.model.state.customPrograms.keys.single;
    expect(title('Program'), findsOneWidget);
    expect(rig.model.state.programId, made);
    expect(rig.model.state.started, isFalse);
    expect(find.text('Your own program'), findsOneWidget);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Skip');
    expect(rig.model.state.started, isTrue);
    for (final day in rig.model.state.program.days) {
      expect(Commands.missingWeight(rig.model.state, day), isNull);
    }
  });
}
