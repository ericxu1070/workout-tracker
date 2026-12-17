import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/profile.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/strength_ui/strength_screen.dart' show BirthYear;

import '../exercises/exercises_test.dart' show show, tapSegment;
import '../history/fixtures.dart' as fx;
import '../settings_ui/harness.dart' as settings;
import '../water/recorder.dart' show Live;
import 'harness.dart';
import 'onboarding_test.dart' show at;

Finder card() => find.text('Finish your profile');

void main() {
  testWidgets('profile.card: setup ended here leaves Your body, Body weight '
      'and Reminders on Home; each opens where it is asked and leaves the '
      'card once answered; Not now puts the card away', (tester) async {
    final rig = await at(tester, OnboardingStep.startingWeights);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(card(), findsOneWidget);
    for (final item in ProfileItem.values) {
      expect(find.text(item.label), findsOneWidget, reason: item.name);
    }

    await tapText(tester, 'Your body');
    expect(find.text('Gender'), findsOneWidget);
    await tapText(tester, 'Female');
    expect(rig.prefs.bodyFemale, isTrue);
    await tapLabel(tester, 'Back');
    expect(find.text('Your body'), findsNothing);
    expect(rig.prefs.profileBody, isTrue);

    await tapText(tester, 'Reminders');
    expect(find.text('Weigh-in'), findsOneWidget);
    expect(rig.prefs.profileReminders, isTrue);
    await tapLabel(tester, 'Back');
    expect(find.text('Reminders'), findsNothing);

    await tapText(tester, 'Body weight');
    expect(find.textContaining('Save'), findsWidgets);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapText(tester, 'Not now');
    expect(card(), findsNothing);
    expect(rig.prefs.profileClosed, isTrue);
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

  testWidgets('profile.body: Gender, Build and Birth year write at once; held '
      'steppers repeat and speed up; the year types, and a year out of range '
      'or none cannot be saved', (tester) async {
    final host = settings.Host(build: []);
    await tester.pumpWidget(
      settings.app(host, page: (_) => ProfileBodyPage(model: host.model)),
    );
    await settings.settle(tester);
    final prefs = host.model.prefs;
    expect(prefs.profileBody, isTrue);
    await tapText(tester, 'Bodybuilder');
    expect(prefs.bodyBuild, 'bodybuilder');

    final earlier = find.bySemanticsLabel('Earlier birth year').last;
    await tester.ensureVisible(earlier);
    await tester.pump();
    final g = await tester.startGesture(tester.getCenter(earlier));
    await tester.pump(const Duration(milliseconds: 400 + 70 * 13 + 35 * 10));
    await g.up();
    await settings.settle(tester);
    final today = host.model.now().date.year;
    expect(prefs.birthYear, today - 30 - 23);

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

    final plain = 'Enter a year from ${today - 90} to ${today - 13}.';
    await typeYear('1985');
    expect(prefs.birthYear, 1985);
    expect(find.text(plain), findsNothing);
    for (final bad in ['1900', '${today + 1}', '19', '']) {
      await typeYear(bad);
      expect(prefs.birthYear, 1985, reason: bad);
      expect(find.text(plain), findsOneWidget, reason: bad);
    }
  });

  test('onboarding.measure: the step log keeps the newest lines beside the '
      'log, up to its cap', () async {
    final dir = await Directory.systemTemp.createTemp('steps');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/${StepLog.name}');
    final prefs = Prefs(MemoryStore())..level = 'noob';
    final log = StepLog(file, clock: () => DateTime.utc(2030, 3, 11, 16));
    for (var i = 0; i < StepLog.cap + 5; i++) {
      log.add(OnboardingStep.values[i % 8], StepMark.shown, prefs);
    }
    await log.flushed;
    final lines = file.readAsLinesSync();
    expect(lines, hasLength(StepLog.cap));
    expect(
      lines.first,
      '{"at":"2030-03-11T16:00:00.000Z","step":"Days","mark":"shown",'
      '"level":"noob"}',
    );
    final again = StepLog(file);
    again.add(OnboardingStep.finish, StepMark.left, prefs);
    await again.flushed;
    expect(file.readAsLinesSync(), hasLength(StepLog.cap));
    expect(file.readAsLinesSync().last, contains('"mark":"left"'));
  });
}
