import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/ui/components.dart' show VisualTile;

import 'harness.dart';
import 'onboarding_test.dart' show at, goBack;

typedef Choices = ({String title, List<String> labels, String next});

final Map<OnboardingStep, Choices> choices = {
  OnboardingStep.level: (
    title: 'Your level',
    labels: [for (final l in Level.values) '${l.label} · Lv ${l.lv}'],
    next: 'Your goal',
  ),
  OnboardingStep.goals: (
    title: 'Your goal',
    labels: [for (final a in Aim.values) a.label],
    next: 'Time a week',
  ),
  OnboardingStep.time: (
    title: 'Time a week',
    labels: [for (final t in WeekTime.values) t.label],
    next: 'Your plan',
  ),
};

List<String> selected(WidgetTester tester) => [
  for (final t in tester.widgetList<VisualTile>(find.byType(VisualTile)))
    if (t.selected == true) t.label,
];

Finder tile(String label) =>
    find.byWidgetPredicate((w) => w is VisualTile && w.label == label);

String? detailOf(AppState state, OnboardingStep step, int i) => switch (step) {
  OnboardingStep.level => Level.values[i].meaning,
  OnboardingStep.time => timeLine(state, null, WeekTime.values[i]),
  _ => null,
};

void main() {
  for (final MapEntry(key: step, value: c) in choices.entries) {
    testWidgets('onboarding.tiles: ${step.saved}: a tap selects one tile and '
        'stays; Continue is off until one is, then moves on; Back finds it '
        'still selected', (tester) async {
      await at(tester, step);
      expect(find.byType(VisualTile), findsNWidgets(c.labels.length));
      expect(selected(tester), isEmpty);
      await tapText(tester, 'Continue');
      expect(title(c.title), findsOneWidget);

      for (final label in c.labels) {
        await tapText(tester, label);
        expect(title(c.title), findsOneWidget, reason: label);
        expect(selected(tester), [label]);
      }
      await tapText(tester, c.labels.first);
      await tapText(tester, 'Continue');
      expect(title(c.next), findsOneWidget);
      await goBack(tester);
      expect(title(c.title), findsOneWidget);
      expect(selected(tester), [c.labels.first]);
    });

    testWidgets('onboarding.tiles.semantics: ${step.saved}: each tile is a '
        'button with a selected state and its name and line', (tester) async {
      final semantics = tester.ensureSemantics();
      final rig = await at(tester, step);
      await tapText(tester, c.labels[1]);
      for (final (i, label) in c.labels.indexed) {
        final detail = detailOf(rig.model.state, step, i);
        expect(
          tester.getSemantics(tile(label)),
          isSemantics(
            label: detail == null ? label : '$label\n$detail',
            isButton: true,
            hasSelectedState: true,
            isSelected: i == 1,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      semantics.dispose();
    });
  }

  testWidgets('onboarding.tiles.haptic: selecting a tile clicks once; '
      'tapping the selected one again does not', (tester) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add('${call.arguments}');
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Stronger');
    expect(calls, ['HapticFeedbackType.selectionClick']);
    await tapText(tester, 'Stronger');
    expect(calls, hasLength(1));
    await tapText(tester, 'Leaner');
    expect(calls, hasLength(2));
  });

  for (final step in choices.keys) {
    testWidgets('onboarding.tiles.fit: ${step.saved}: the three tiles and '
        'Continue show at once on a 360 x 800 dp phone with its status and '
        'navigation bars, nothing to scroll', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 48, bottom: 96);
      addTearDown(tester.view.resetPadding);
      await at(tester, step);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(OnboardingScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scroll.position.maxScrollExtent, 0);
      final continueTop = tester.getTopLeft(find.text('Continue')).dy;
      for (final label in choices[step]!.labels) {
        expect(
          tester.getBottomLeft(tile(label)).dy,
          lessThan(continueTop),
          reason: label,
        );
      }
    });
  }
}
