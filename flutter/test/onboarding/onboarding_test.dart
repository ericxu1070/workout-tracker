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
import 'package:repsilon/settings_ui/setup_screen.dart';
import 'package:repsilon/ui/components.dart' show VisualTile;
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

/// Taps the top bar's Back, not a "Back" muscle on Your days.
Future<void> goBack(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').first);
  await settle(tester);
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
        'answer kept; a step that left setup resumes as done, and an unknown '
        'name restarts', (tester) async {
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

      final unknown = MemoryStore();
      Prefs(unknown).onboarding = 'Welcome';
      await launch(tester, Rig(prefStore: unknown));
      expect(title('Have a log already?'), findsOneWidget);
    });
  });

  testWidgets('onboarding.step-order, onboarding.writes-through: a first '
      'launch walks every step to the first workout, each answer written as '
      'Settings writes it, and the first workout asks nothing', (tester) async {
    final rig = Rig();
    final want = Store();
    await launch(tester, rig);
    final steps = <String>[];
    void step(String t) {
      expect(title(t), findsOneWidget);
      steps.add(rig.prefs.onboarding!);
    }

    step('Have a log already?');
    await tapText(tester, 'Skip');

    step('Your level');
    await tapText(tester, 'Noob · Lv 0');
    expect(rig.prefs.level, 'noob');
    await tapText(tester, 'Continue');

    step('Your goal');
    await tapText(tester, 'Stronger');
    expect(rig.prefs.bodyGoal, 'stronger');
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Continue');

    step('Time a week');
    await tapText(tester, 'Less');
    expect(rig.prefs.weekTime, 'less');
    want.dispatch(now, (s) => Commands.chooseProgram(s, 'gzclp', perWeek: 2));
    expect(rig.lines, logLines(want.bytes));
    await tapText(tester, 'Continue');

    step('Your plan');
    expect(find.text('GZCLP'), findsWidgets);
    await tapText(tester, 'Continue');

    step('Which muscles?');
    while (rig.prefs.onboarding == 'Days') {
      await tapText(tester, 'Continue');
    }

    step('Starting weights');
    await tapText(tester, 'Continue');
    want.dispatch(now, Commands.setupLight);
    expect(rig.lines, logLines(want.bytes));

    step('Workout A1');
    await tapText(tester, 'Start first workout');
    await settle(tester);

    expect(steps, [for (final s in OnboardingStep.values) s.saved]);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(find.byType(WorkoutFlow), findsOneWidget);
    expect(rig.model.state.active?.program.id, 'gzclp');
    expect(find.textContaining('5RM'), findsNothing);
    expect(find.textContaining('Starting weight'), findsNothing);
  });

  testWidgets('onboarding.step-meter.label: one node "Step N of 8", a heading '
      'title, and Back and Leave setup', (tester) async {
    final semantics = tester.ensureSemantics();
    await at(tester, OnboardingStep.goals);
    expect(find.bySemanticsLabel('Step 3 of 8'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Leave setup'), findsOneWidget);
    expect(
      tester.getSemantics(title('Your goal')),
      matchesSemantics(label: 'Your goal', isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('onboarding.back: Back at every step goes to the step before '
      'with its answer kept, and Next again moves once; the first step has '
      'no Back', (tester) async {
    final rig = await at(tester, OnboardingStep.level);
    await tapText(tester, 'Hacker · Lv 99');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Bigger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'More');
    await tapText(tester, 'Continue');
    await tapText(tester, 'See other programs');
    final planScroll = scrolled(tester);
    expect(planScroll, greaterThan(0));
    await tapText(tester, 'Continue');
    while (rig.prefs.onboarding == 'Days') {
      await tapText(tester, 'Continue');
    }
    expect(title('Starting weights'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.bySemanticsLabel('Squat 5-rep max'),
        matching: find.byType(EditableText),
      ),
      '225',
    );
    await tester.pump();
    final lines = rig.lines.length;

    for (final (back, check) in [
      ('Days', null),
      ('Program', null),
      ('Time', 'More'),
      ('Goals', 'Bigger'),
      ('Level', 'Hacker · Lv 99'),
    ]) {
      await goBack(tester);
      while (back == 'Program' && rig.prefs.onboarding == 'Days') {
        await goBack(tester);
      }
      expect(rig.prefs.onboarding, back);
      if (back == 'Program') expect(scrolled(tester), planScroll);
      if (check != null) {
        expect(checked(tester, check), isTrue, reason: back);
      }
    }
    expect(rig.model.state.programId, 'ppl');
    for (var i = 0; i < 4; i++) {
      await tapText(tester, 'Continue');
    }
    expect(rig.prefs.onboarding, 'Days');
    await goBack(tester);
    expect(rig.prefs.onboarding, 'Program');
    expect(scrolled(tester), planScroll);
    await tester.dragUntilVisible(
      find.text('Bro split'),
      find.byType(OnboardingScreen),
      const Offset(0, -200),
    );
    await tapText(tester, 'Continue');
    while (rig.prefs.onboarding == 'Days') {
      await tapText(tester, 'Continue');
    }
    expect(find.text('225'), findsOneWidget);
    expect(rig.lines, hasLength(lines));

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(rig.prefs.onboarding, 'Days');
    while (rig.prefs.onboarding == 'Days') {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
    for (var i = 0; i < 4; i++) {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
    expect(title('Have a log already?'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsNothing);
  });

  testWidgets('onboarding.leave: Leave setup ends it for good, keeping every '
      'answer, on Home', (tester) async {
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Leaner');
    await tapLabel(tester, 'Leave setup');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.prefs.bodyGoal, 'loseWeight');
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
        findsNothing,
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
      expect(colorOf(tester, said), Palettes.darkBlue.red);
      await tapText(tester, 'Skip');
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
    expect(title('Your level'), findsOneWidget);
  });

  group('onboarding.level', () {
    testWidgets('three cards with their one-line meaning; Continue waits for '
        'a pick', (tester) async {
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

    for (final (level, open) in [
      ('noob', false),
      ('regular', false),
      ('hacker', true),
    ]) {
      testWidgets(
        '$level: Starting weights '
        '${open ? 'leads with the 5RM rows' : 'starts light, the 5RMs one tap away'}',
        (tester) async {
          final store = MemoryStore();
          Prefs(store)
            ..onboarding = 'StartingWeights'
            ..level = level;
          final rig = Rig(prefStore: store);
          await launch(tester, rig);
          final rows = find.bySemanticsLabel('Squat 5-rep max');
          expect(rows, open ? findsOneWidget : findsNothing);
          expect(find.text('Skip'), open ? findsOneWidget : findsNothing);
          if (!open) {
            expect(find.text('Squat'), findsOneWidget);
            expect(find.text('45 lb'), findsWidgets);
            await tapText(tester, 'I know my 5RMs');
            expect(rows, findsOneWidget);
            expect(find.text('Skip'), findsOneWidget);
          }
          await typeFiveRms(tester);
          await tapText(tester, 'Continue');
          expect(title('Workout A1'), findsOneWidget);
          expect(rig.model.state.fiveRm['squat'], 225);
        },
      );
    }
  });

  group('onboarding.starting-weights', () {
    testWidgets('Continue waits for a 5RM that parses, saying so; a decimal '
        'is kept as typed, never read as whole pounds; Skip starts light', (
      tester,
    ) async {
      final store = MemoryStore();
      Prefs(store)
        ..onboarding = 'StartingWeights'
        ..level = 'hacker';
      final rig = Rig(prefStore: store);
      await launch(tester, rig);
      await tapText(tester, 'Continue');
      expect(title('Starting weights'), findsOneWidget);
      final squat = find.descendant(
        of: find.bySemanticsLabel('Squat 5-rep max'),
        matching: find.byType(EditableText),
      );
      await tester.enterText(squat, '22.5');
      await tester.pump();
      expect(find.text('22.5'), findsOneWidget);
      expect(find.text('A 5RM is 20 to 1500 lb.'), findsOneWidget);
      await tapText(tester, 'Continue');
      expect(title('Starting weights'), findsOneWidget);
      await tester.enterText(squat, '');
      await tester.pump();
      expect(find.text('A 5RM is 20 to 1500 lb.'), findsNothing);
      await tapText(tester, 'Skip');
      expect(title('Workout A1'), findsOneWidget);
      final want = Store()..dispatch(now, Commands.setupLight);
      expect(rig.lines, logLines(want.bytes));
      expect(rig.model.state.started, isTrue);
    });

    testWidgets('onboarding.starting-weights.partial: one 5RM typed starts '
        'its lift from it and every other light', (tester) async {
      final store = MemoryStore();
      Prefs(store)
        ..onboarding = 'StartingWeights'
        ..level = 'hacker';
      final rig = Rig(prefStore: store);
      await launch(tester, rig);
      await tapText(tester, 'Continue');
      await tester.enterText(
        find.descendant(
          of: find.bySemanticsLabel('Squat 5-rep max'),
          matching: find.byType(EditableText),
        ),
        '225',
      );
      await tester.pump();
      await tapText(tester, 'Continue');
      expect(title('Workout A1'), findsOneWidget);
      final want = Store()
        ..dispatch(now, (s) => Commands.startProgram(s, {Lift.squat: 225}));
      expect(rig.lines, logLines(want.bytes));
      expect(rig.model.state.fiveRm['squat'], 225);
      expect(rig.model.state.fiveRm['bench'], 45);
    });

    testWidgets('onboarding.starting-weights.started: a restored log lists '
        'each 5RM read-only', (tester) async {
      await at(tester, OnboardingStep.startingWeights, log: started());
      expect(find.text('225 lb'), findsOneWidget);
      expect(find.text('105 lb'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      expect(find.byType(EditableText), findsNothing);
    });
  });

  testWidgets('onboarding.finish: Later ends setup on Home, the program '
      'started light, and Start workout there asks nothing', (tester) async {
    final rig = await at(tester, OnboardingStep.startingWeights);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.onboarding, Onboarding.done);
    await tapText(tester, 'Start workout');
    expect(find.byType(SetupScreen), findsNothing);
    expect(find.byType(WorkoutFlow), findsOneWidget);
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
    expect(rig.model.state.started, isFalse);
  });

  testWidgets('onboarding.time: each goal and time puts its plan\'s program '
      'in use, and each card says its days and hours', (tester) async {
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
          rig.model.state.programId,
          planFor(aim, t).program,
          reason: '$aim $t',
        );
      }
    }
    expect(rig.model.state.started, isFalse);
  });

  testWidgets('onboarding.days: Your days walks each workout; untouched it '
      'keeps the preset, a change makes one program of your own, a second '
      'walk writes nothing, and Leave keeps a later change', (tester) async {
    final rig = await at(tester, OnboardingStep.days);
    final preset = rig.model.state.programId;
    expect(title('Which muscles?'), findsOneWidget);
    expect(title('Workout A1'), findsWidgets);
    Future<void> walk() async {
      while (rig.prefs.onboarding == 'Days') {
        await tapText(tester, 'Continue');
      }
    }

    Future<void> backToFirst() async {
      while (title('Which muscles?').evaluate().isEmpty ||
          title('Workout A1').evaluate().isEmpty) {
        await goBack(tester);
      }
    }

    await walk();
    expect(rig.model.state.programId, preset);
    expect(rig.lines, isEmpty);

    await goBack(tester);
    await backToFirst();
    await tapText(tester, 'Calves');
    await walk();
    final own = rig.model.state.customPrograms.keys.single;
    expect(rig.model.state.programId, own);
    final lines = rig.lines.length;

    await goBack(tester);
    await backToFirst();
    await walk();
    expect(rig.lines, hasLength(lines));

    await goBack(tester);
    await backToFirst();
    await tapText(tester, 'Calves');
    await tapLabel(tester, 'Leave setup');
    expect(rig.prefs.onboarding, Onboarding.done);
    expect(rig.model.state.customPrograms.keys.single, own);
    expect(rig.lines.length, greaterThan(lines));
  });

  testWidgets('onboarding.plan.week: Your plan states the plan\'s days a '
      'week; a Your days change keeps them in "My GZCLP", and Home reads '
      'them', (tester) async {
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Stronger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Less');
    expect(find.text('2 to 3 days, 1 to 1.5 hours a week'), findsOneWidget);
    await tapText(tester, 'Continue');
    expect(title('Your plan'), findsOneWidget);
    expect(
      find.textContaining('2 days a week, about 41 min each'),
      findsOneWidget,
    );
    expect(find.textContaining('cardio'), findsNothing);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Calves');
    while (rig.prefs.onboarding == 'Days') {
      await tapText(tester, 'Continue');
    }
    final own = rig.model.state.program;
    expect(own.name, 'My GZCLP');
    expect(own.days, hasLength(4));
    expect(rig.model.state.workoutsAWeek, 2);
  });

  testWidgets('onboarding.plan.cardio: Leaner\'s and no goal\'s plans hold '
      'their cardio inside the time a week and say its days and minutes; the '
      'cardio goal follows the plan', (tester) async {
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Leaner');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, 30);
    await tapText(tester, 'Continue');
    expect(
      find.textContaining('3 days of lifting a week, about 36 min each'),
      findsOne,
    );
    expect(find.textContaining('1 day of cardio, 30 min\n'), findsOne);
    await goBack(tester);
    await goBack(tester);
    await tapText(tester, 'No goal');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, 50);
    await tapText(tester, 'Continue');
    expect(
      find.textContaining('2 days of lifting a week, about 36 min each'),
      findsOne,
    );
    expect(find.textContaining('2 days of hard cardio, 25 min each'), findsOne);
    await goBack(tester);
    await goBack(tester);
    await tapText(tester, 'Bigger');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Normal');
    expect(rig.prefs.cardioGoalMin, Prefs.cardioGoalDefault);
  });

  testWidgets('onboarding.program.suggested: the plan\'s week, each day with '
      'its muscles; the goal\'s two programs; See other programs lists every '
      'preset in place', (tester) async {
    final store = MemoryStore();
    Prefs(store)
      ..onboarding = 'Program'
      ..bodyGoal = 'bulk'
      ..weekTime = 'normal';
    final rig = Rig(prefStore: store);
    rig.model.apply(Commands.chooseProgram(rig.model.state, 'upper_lower'));
    await launch(tester, rig);
    expect(title('Your plan'), findsOneWidget);
    expect(find.textContaining('Each muscle 2 to 3 times a week'), findsOne);
    for (final d in ['Upper A', 'Lower A', 'Upper B', 'Lower B']) {
      expect(find.text(d), findsOneWidget, reason: d);
    }
    expect(find.text('Chest'), findsWidgets);
    expect(find.text('Legs'), findsWidgets);
    for (final id in ['upper_lower', 'ppl']) {
      expect(find.text(Programs.of(id).name), findsWidgets, reason: id);
    }
    final bro = find.text('Bro split');
    expect(bro.hitTestable(), findsNothing);
    await tapText(tester, 'See other programs');
    await tester.ensureVisible(bro);
    await settle(tester);
    expect(bro.hitTestable(), findsOneWidget);
    await tapText(tester, 'Bro split');
    expect(rig.model.state.programId, 'bro');
  });

  testWidgets('onboarding.next-once: a second tap on a step that already '
      'slid away does not skip the next step', (tester) async {
    for (final (step, button, then, lines) in [
      (OnboardingStep.account, 'Skip', 'Your level', 0),
      (
        OnboardingStep.startingWeights,
        'Continue',
        'Workout A1',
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
  });

  testWidgets('onboarding.program.build-own: Build your own opens the '
      'program builder before the start, and the program saved is the one in '
      'use', (tester) async {
    final rig = await at(tester, OnboardingStep.program);
    await tapText(tester, 'Build your own');
    expect(find.byType(OnboardingScreen).hitTestable(), findsNothing);
    expect(find.text('Where do you train?'), findsOneWidget);
    while (find.text('Your program').evaluate().isEmpty) {
      await tapText(tester, 'Next');
    }
    await tester.enterText(find.byType(EditableText).last, 'Mine');
    await tester.pump();
    await tapText(tester, 'Save program');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 410)),
    );
    await settle(tester);
    final made = rig.model.state.customPrograms.keys.single;
    expect(find.byType(OnboardingScreen).hitTestable(), findsOneWidget);
    expect(rig.prefs.onboarding, 'Program');
    expect(rig.model.state.programId, made);
    expect(rig.model.state.started, isFalse);
    while (rig.prefs.onboarding != 'Finish') {
      await tapText(tester, 'Continue');
    }
    expect(rig.model.state.started, isTrue);
    for (final day in rig.model.state.program.days) {
      expect(Commands.missingWeight(rig.model.state, day), isNull);
    }
  });
}
