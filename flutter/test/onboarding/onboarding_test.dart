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
import 'package:repsilon/ui/theme.dart';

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
    final program = Programs.all[1];
    await launch(tester, rig);
    final steps = <String>[];
    void step(String t) {
      expect(title(t), findsOneWidget);
      steps.add(rig.prefs.onboarding!);
    }

    step('Have a log already?');
    await tapText(tester, 'Skip');

    step('Program');
    await tapText(tester, program.name);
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

    step('Goals');
    await tapText(tester, 'Continue');
    step('Reminders');
    await tapText(tester, 'Continue');
    step('Appearance');
    await tapText(tester, 'Finish setup');

    expect(steps, [for (final s in OnboardingStep.values) s.saved]);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.model.state.programId, program.id);
  });

  testWidgets('onboarding.step-meter.label: one node "Step N of 8", a heading '
      'title, and Back and Leave setup', (tester) async {
    final semantics = tester.ensureSemantics();
    await at(tester, OnboardingStep.goals);
    expect(find.bySemanticsLabel('Step 6 of 8'), findsOneWidget);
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
    final program = Programs.all[2];
    await tapText(tester, program.name);
    await tapText(tester, 'Continue');
    expect(title('Starting weights'), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(title('Program'), findsOneWidget);
    expect(rig.model.state.programId, program.id);
    expect(rig.prefs.onboarding, 'Program');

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
    expect(left('Reminders'), greaterThan(Space.lg));
    expect(left('Goals'), lessThan(Space.lg));
    expect(left('Goals'), greaterThan(-360 / 3));
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(left('Reminders'), Space.lg);
    expect(title('Goals'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(left('Goals'), lessThan(Space.lg));
    expect(left('Reminders'), greaterThan(Space.lg));
    await settle(tester);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.text('Continue').last);
    await tester.pump();
    await tester.pump();
    expect(title('Goals'), findsNothing);
    expect(left('Reminders'), Space.lg);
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
      expect(title('Program'), findsOneWidget);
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
      expect(title('Program'), findsOneWidget);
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
    await typeFiveRms(tester);
    await tapText(tester, 'Continue');
    expect(title('Your body'), findsOneWidget);
  });

  group('onboarding.starting-weights', () {
    testWidgets('Continue waits for every 5RM; Skip writes nothing', (
      tester,
    ) async {
      final rig = await at(tester, OnboardingStep.startingWeights);
      expect(
        find.text('Skip, and the app asks for them before your first workout.'),
        findsOneWidget,
      );
      await tapText(tester, 'Continue');
      expect(title('Starting weights'), findsOneWidget);
      await tapText(tester, 'Skip');
      expect(title('Your body'), findsOneWidget);
      expect(rig.lines, isEmpty);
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

  testWidgets('onboarding.body-weight: today\'s weigh-in is edited, not '
      'doubled', (tester) async {
    final log = Store(started())
      ..dispatch(now, (s) => Commands.logBodyWeight(s, null, now, 180));
    final rig = await at(tester, OnboardingStep.bodyWeight, log: log.bytes);
    expect(find.text('180.0'), findsOneWidget);
    await tapLabel(tester, 'Lighter');
    await tapText(tester, 'Save 179.9 lb');
    expect(rig.model.state.bodyWeights.values.single.lb, 179.9);
    expect(title('Goals'), findsOneWidget);
  });

  testWidgets('onboarding.goals: the cardio goal steps through Settings', (
    tester,
  ) async {
    final rig = await at(tester, OnboardingStep.goals);
    final before = rig.prefs.cardioGoalMin;
    await tapLabel(tester, 'Larger weekly cardio goal');
    expect(rig.prefs.cardioGoalMin, greaterThan(before));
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

  testWidgets(
    'onboarding.look: a theme applies at once; Finish setup ends it',
    (tester) async {
      final rig = await at(tester, OnboardingStep.look);
      expect(find.text('You can change it later in Settings.'), findsOneWidget);
      await tapText(tester, 'Light');
      expect(rig.prefs.theme.mode.name, 'light');
      final p = RepsilonTheme.of(tester.element(find.byType(OnboardingScreen)));
      expect(p.dark, isFalse);
      await tapText(tester, 'Finish setup');
      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );
}
