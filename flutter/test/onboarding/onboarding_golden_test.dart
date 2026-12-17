import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/onboarding/onboarding.dart';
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
}

void shoot(String name, WidgetBuilder Function(Host) page) {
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
      await whole(tester, width);
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/$name-$look.png'),
      );
    });
  }
}
