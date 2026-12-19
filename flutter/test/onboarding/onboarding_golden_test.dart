import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/first_month.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings_ui/program_builder.dart' show Place;
import 'package:repsilon/ui/components.dart' show PageFrame;
import 'package:repsilon/settings_ui/appearance.dart';
import 'package:repsilon/ui/theme.dart';

import '../settings_ui/golden_test.dart' show looks;
import '../settings_ui/harness.dart';
import 'steps.dart';

String kebab(String camel) =>
    camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '-${m[0]!.toLowerCase()}');

void main() {
  final shots = [
    for (final step in OnboardingStep.values) (step, false),
    for (final step in [
      OnboardingStep.level,
      OnboardingStep.goals,
      OnboardingStep.time,
      OnboardingStep.place,
    ])
      (step, true),
  ];
  for (final (step, blank) in shots) {
    final name = '${kebab(step.name)}${blank ? '-unselected' : ''}';
    shoot(name, (host) => stepPage(host, step, blank: blank));
  }
  shoot(
    'goals-no-goal',
    (host) => stepPage(host, OnboardingStep.goals, goal: Aim.none),
  );
  shoot(
    'place-home',
    (host) => stepPage(host, OnboardingStep.place, place: Place.light),
  );
  shoot(
    'program-bodyweight',
    (host) => stepPage(host, OnboardingStep.program, place: Place.bodyweight),
  );
  shoot(
    'leave-sheet',
    (host) => stepPage(host, OnboardingStep.program),
    then: (tester) => tester.tap(find.bySemanticsLabel('Leave setup')),
  );
  shoot(
    'programs-sheet',
    (host) => stepPage(host, OnboardingStep.program),
    then: (tester) async {
      await tester.dragUntilVisible(
        find.text('See other programs', findRichText: true),
        find.byType(Scrollable).last,
        const Offset(0, -200),
      );
      await tester.pump();
      await tester.tap(find.text('See other programs', findRichText: true));
    },
  );
  shoot('starting-weights', (host) {
    stepPage(host, OnboardingStep.program);
    final draft = SetupDraft(host.model.prefs);
    return (_) => StartingWeightsPage(
      state: draft.over(host.model.state),
      draft: draft,
      step: 5,
      onDone: () {},
    );
  });
  shoot('first-month-card', (host) {
    return (_) => PageFrame(
      children: [
        FirstMonthCard((day: 9, week: 2, done: 1), perWeek: 3, onClose: () {}),
      ],
    );
  });
  shoot('finish-setup-card', (host) {
    return (_) => PageFrame(
      children: [FinishSetupCard(onOpen: () {}, onClose: () {})],
    );
  });
  for (final (level, goal, time) in [
    (Level.noob, Aim.none, WeekTime.normal),
    (Level.hacker, 'stronger', WeekTime.normal),
  ]) {
    shoot(
      'program-${level.name}-${Aim.of(goal)?.name ?? 'no-goal'}',
      (host) => stepPage(
        host,
        OnboardingStep.program,
        goal: goal,
        time: time,
        level: level,
      ),
    );
  }
  for (final step in [OnboardingStep.program]) {
    for (final (goal, time) in [
      ('loseWeight', WeekTime.normal),
      ('stronger', WeekTime.less),
      (Aim.none, WeekTime.normal),
    ]) {
      final aim = Aim.of(goal)?.name ?? 'no-goal';
      shoot(
        '${kebab(step.name)}-$aim-${time.name}',
        (host) => stepPage(host, step, goal: goal, time: time),
      );
    }
  }
}

void shoot(
  String name,
  WidgetBuilder Function(Host) page, {
  Future<void> Function(WidgetTester tester)? then,
}) {
  for (final (look, appearance, width, scale) in looks) {
    testWidgets('$name $look', (tester) async {
      final host = Host(build: [])
        ..model.changeSettings((p) => saveAppearance(p, appearance));
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          host,
          width: width,
          scale: scale,
          palette: Palettes.of(appearance.mode == Mode.dark, appearance.tint),
          page: page(host),
        ),
      );
      await settle(tester);
      if (then != null) {
        await then(tester);
        await settle(tester);
      } else {
        await whole(tester, width);
      }
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/$name-$look.png'),
      );
    });
  }
}
