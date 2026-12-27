import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/profile.dart';
import 'package:repsilon/settings_ui/rows.dart' show CheckRow;
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/components.dart' show PillButton, StepSlider;
import 'package:repsilon/ui/icons.dart' show GlyphIcon;

import '../exercises/exercises_test.dart' show show, tapSegment;
import '../history/fixtures.dart' as fx;
import '../settings_ui/harness.dart' as settings;
import '../water/recorder.dart' show Live;
import 'harness.dart';
import 'onboarding_test.dart' show at;
import '../number_input.dart';

Finder card() => find.text('Finish your profile');

void main() {
  testWidgets('profile.card: setup ended here leaves Your body, Body weight '
      'and Reminders on Home; opening one and backing out leaves it there, '
      'each leaves once its answer is saved, and Not now puts the card away '
      '(Eric 2026-12-17)', (tester) async {
    final rig = await at(tester, OnboardingStep.program);
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(card(), findsOneWidget);
    for (final item in ProfileItem.values) {
      expect(find.text(item.label), findsOneWidget, reason: item.name);
    }

    await tapText(tester, 'Your body');
    expect(find.text('Gender'), findsOneWidget);
    await tapText(tester, 'Female');
    expect(Figure.shape, 'female');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(Figure.shape, 'male');
    expect(rig.prefs.bodyFemale, isFalse);
    expect(find.text('Your body'), findsOneWidget);
    expect(rig.prefs.profileBody, isFalse);

    await tapText(tester, 'Your body');
    await tapText(tester, 'Female');
    await tapText(tester, 'Normal');
    await tapText(tester, 'Save');
    expect(find.text('Your body'), findsNothing);
    expect(rig.prefs.bodyFemale, isTrue);
    expect(rig.prefs.bodyBuild, 'normal');
    expect(rig.prefs.profileBody, isTrue);

    await tapText(tester, 'Reminders');
    expect(find.text('Weigh-in'), findsOneWidget);
    await tapLabel(tester, 'Back');
    expect(find.text('Reminders'), findsOneWidget);
    expect(rig.prefs.profileReminders, isFalse);

    await tapText(tester, 'Reminders');
    await tapLabel(tester, 'Workout reminder');
    expect(rig.prefs.workoutReminder, isTrue);
    await tapLabel(tester, 'Back');
    expect(find.text('Reminders'), findsNothing);
    expect(rig.prefs.profileReminders, isTrue);

    await tapText(tester, 'Body weight');
    expect(find.text('Log weight'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Body weight'), findsOneWidget);

    await tapText(tester, 'Not now');
    expect(card(), findsNothing);
    expect(rig.prefs.profileClosed, isTrue);
  });

  testWidgets('profile.reminders: on a fresh install every reminder starts '
      'off, whether the setup ends with Later or Leave setup '
      '(Eric 2026-12-17)', (tester) async {
    List<bool> all(Prefs p) => [
      p.workoutReminder,
      p.weighInReminder,
      p.mealReminder,
      p.stretchReminder,
      p.waterReminder,
    ];
    Future<Rig> fresh(OnboardingStep step) async {
      final store = MemoryStore();
      Prefs(store)
        ..onboarding = step.saved
        ..startRemindersOff();
      final rig = Rig(prefStore: store);
      await launch(tester, rig);
      return rig;
    }

    final later = await fresh(OnboardingStep.program);
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(all(later.prefs), everyElement(isFalse));
    expect(later.alarms.reminders, isEmpty);

    final left = await fresh(OnboardingStep.goals);
    await tapLabel(tester, 'Leave setup');
    await tapText(tester, 'Leave');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(all(left.prefs), everyElement(isFalse));
    expect(left.alarms.reminders, isEmpty);
  });

  testWidgets('profile.weight: a first weigh-in starts empty with Save off, '
      'and a typed weight saves without Done (Eric 2026-12-17)', (
    tester,
  ) async {
    final rig = Rig(log: started())..prefs.profileDue = true;
    await launch(tester, rig);
    await tapText(tester, 'Body weight');
    expect(find.text('Log weight'), findsOneWidget);
    expect(find.textContaining('170'), findsNothing);
    expect(find.byType(StepSlider), findsNothing);
    final field = numberInput('Weight in pounds');
    expect(field, findsNothing);
    expect(numberIn(tester, 'Weight in pounds'), isEmpty);
    PillButton save() =>
        tester.widget(find.widgetWithText(PillButton, 'Save').last);
    expect(save().enabled, isFalse);
    await openNumber(tester, 'Weight in pounds');
    await tester.enterText(field, '18');
    await tester.pump();
    expect(save().enabled, isFalse);
    await tester.enterText(field, '200');
    await tester.pump();
    expect(find.text('Save 200.0 lb'), findsOneWidget);
    for (final unread in ['2000', '']) {
      await tester.enterText(field, unread);
      await tester.pump();
      expect(save().enabled, isFalse, reason: unread);
      expect(find.text('Save 200.0 lb'), findsNothing, reason: unread);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    await tapText(tester, 'Body weight');
    expect(numberIn(tester, 'Weight in pounds'), isEmpty);
    expect(save().enabled, isFalse);
    await openNumber(tester, 'Weight in pounds');
    await tester.enterText(field, '182.4');
    await tester.pump();
    expect(find.text('Save 182.4 lb'), findsOneWidget);
    await tester.tap(find.text('Save 182.4 lb'));
    await settle(tester);
    expect(rig.model.state.weighIns().single.lb, 182.4);
    expect(find.text('Body weight'), findsNothing);
  });

  testWidgets('profile.card: an install set up before this version answered '
      'them in its setup, and sees no card', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.profileDue, isFalse);
    expect(card(), findsNothing);

    final store = MemoryStore();
    Prefs(store).onboarding = 'Reminders';
    final cut = Rig(prefStore: store);
    await launch(tester, cut);
    expect(cut.prefs.onboarding, Onboarding.done);
    expect(card(), findsNothing);
  });

  testWidgets('profile.percentile: the first strength percentile asks Your '
      'body while it has not been asked', (tester) async {
    var opened = 0;
    Widget lift({VoidCallback? onBody}) => Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Live(
          fx.recorder(),
          (s) => LiftScreen(
            state: s,
            id: 'squat',
            now: () => fx.now,
            apply: (_, {at}) async => const [],
            onBack: () {},
            onStrength: () {},
            onBody: onBody,
          ),
        ),
      ),
    );
    await show(tester, lift(onBody: () => opened++));
    await tapSegment(tester, 'Percentile');
    expect(find.text('Not set'), findsOneWidget);
    await tester.tap(find.text('Your body'));
    await tester.pump();
    expect(opened, 1);

    await show(tester, lift());
    await tapSegment(tester, 'Percentile');
    expect(find.text('Your body'), findsNothing);
  });

  testWidgets('profile.body: nothing is chosen at first and Back writes '
      'nothing; Save waits for Gender and Build and writes them with the '
      'birth year; held steppers repeat and speed up; the year types, and '
      'a year out of range or none cannot be set (Eric 2026-12-17)', (
    tester,
  ) async {
    final host = settings.Host(build: []);
    await tester.pumpWidget(
      settings.app(host, page: (_) => ProfileBodyPage(model: host.model)),
    );
    await settings.settle(tester);
    final prefs = host.model.prefs;
    expect(prefs.profileBody, isFalse);
    for (final name in [
      'Male',
      'Female',
      'Athletic',
      'Bodybuilder',
      'Normal',
    ]) {
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text(name),
            matching: find.byType(CheckRow),
          ),
          matching: find.byType(GlyphIcon),
        ),
        findsNothing,
        reason: name,
      );
    }
    PillButton save() => tester.widget(find.widgetWithText(PillButton, 'Save'));
    expect(save().enabled, isFalse);
    await tapText(tester, 'Male');
    expect(save().enabled, isFalse);
    await tapText(tester, 'Bodybuilder');
    expect(save().enabled, isTrue);
    expect(Figure.shape, 'male-bodybuilder');
    expect(prefs.bodyBuild, 'athletic');
    expect(prefs.profileBody, isFalse);

    await turnNumber(tester, 'Birth year', -1);
    await settings.settle(tester);
    final today = host.model.now().date.year;
    expect(prefs.birthYear, isNull);
    expect(find.text('${today - 31}'), findsOneWidget);

    Future<void> typeYear(String v) async {
      await typeNumber(tester, 'Birth year', v);
    }

    final plain = 'Enter a year from ${today - 90} to ${today - 13}.';
    await typeYear('1985');
    expect(find.text(plain), findsNothing);
    for (final bad in ['1900', '${today + 1}', '19']) {
      await typeYear(bad);
      expect(find.text(plain), findsOneWidget, reason: bad);
    }
    await typeYear('');
    expect(find.text(plain), findsNothing);
    await typeYear('1985');
    await tapText(tester, 'Save');
    expect(prefs.bodyFemale, isFalse);
    expect(prefs.bodyBuild, 'bodybuilder');
    expect(prefs.birthYear, 1985);
    expect(prefs.profileBody, isTrue);
  });

  testWidgets('profile.body: what was chosen in Settings is chosen here, and '
      'only that', (tester) async {
    final host = settings.Host(build: []);
    final model = host.model..changeSettings((p) => p.bodyFemale = true);
    Future<List<String>> chosen() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        settings.app(host, page: (_) => ProfileBodyPage(model: model)),
      );
      await settings.settle(tester);
      return [
        for (final row in tester.widgetList<CheckRow>(find.byType(CheckRow)))
          if (row.on) row.text,
      ];
    }

    PillButton save() => tester.widget(find.widgetWithText(PillButton, 'Save'));
    expect(await chosen(), ['Female']);
    expect(save().enabled, isFalse);
    model.changeSettings((p) => p.bodyBuild = 'bodybuilder');
    expect(await chosen(), ['Female', 'Bodybuilder']);
    expect(Figure.shape, 'female-bodybuilder');
    expect(save().enabled, isTrue);
  });

  test('onboarding.measure: the step log keeps the newest lines beside the '
      'log, up to its cap', () async {
    final dir = await Directory.systemTemp.createTemp('steps');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/${StepLog.name}');
    final prefs = Prefs(MemoryStore())..level = 'noob';
    final log = StepLog(file, clock: () => DateTime.utc(2030, 3, 11, 16));
    for (var i = 0; i < StepLog.cap + 5; i++) {
      log.add(OnboardingStep.values[i % 6], StepMark.shown, prefs);
    }
    await log.flushed;
    final lines = file.readAsLinesSync();
    expect(lines, hasLength(StepLog.cap));
    expect(
      lines.first,
      '{"at":"2030-03-11T16:00:00.000Z","step":"Program","mark":"shown",'
      '"level":"noob"}',
    );
    final again = StepLog(file);
    again.add(OnboardingStep.program, StepMark.left, prefs);
    await again.flushed;
    expect(file.readAsLinesSync(), hasLength(StepLog.cap));
    expect(file.readAsLinesSync().last, contains('"mark":"left"'));
  });
}
