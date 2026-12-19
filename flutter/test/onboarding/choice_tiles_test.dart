import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form_ui/form_view.dart' show FormView;
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/components.dart' show VisualTile;
import 'package:repsilon/ui/icons.dart';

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
    next: 'Where do you train?',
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

  testWidgets('onboarding.no-goal: No goal is a choice like the tiles: a tap '
      'checks it and stays, Continue moves on and marks the step finished '
      'with its kind, and '
      'Back and a killed app find it still chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    final rig = await at(tester, OnboardingStep.goals);
    await tapText(tester, 'Stronger');
    await tapText(tester, 'No goal');
    expect(title('Your goal'), findsOneWidget);
    expect(rig.prefs.bodyGoal, 'none');
    expect(selected(tester), isEmpty);
    expect(
      tester.getSemantics(find.bySemanticsLabel('No goal')),
      isSemantics(hasSelectedState: true, isSelected: true, isButton: true),
    );
    final log = tester
        .widget<OnboardingScreen>(find.byType(OnboardingScreen))
        .flow
        .log;
    await tapText(tester, 'Continue');
    expect(title('Time a week'), findsOneWidget);
    expect(
      log.lines.where((l) => l.contains('"step":"Goals"')).last,
      allOf(contains('"mark":"finished"'), contains('"answer":"none"')),
    );
    await tapText(tester, 'Normal');
    expect(
      SetupDraft(rig.prefs).over(rig.model.state).programId,
      planFor(Level.regular, null, WeekTime.normal).program,
    );
    await goBack(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('No goal')),
      isSemantics(isSelected: true),
    );

    final store = MemoryStore();
    Prefs(store)
      ..onboarding = OnboardingStep.goals.saved
      ..bodyGoal = 'none';
    await launch(tester, Rig(prefStore: store));
    expect(title('Your goal'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('No goal')),
      isSemantics(isSelected: true),
    );
    await tapText(tester, 'Continue');
    expect(title('Time a week'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('onboarding.targets: Back, Leave setup and No goal take at '
      'least 48 dp each way', (tester) async {
    final semantics = tester.ensureSemantics();
    await at(tester, OnboardingStep.goals);
    for (final label in ['Back', 'Leave setup', 'No goal']) {
      final size = tester.getSemantics(find.bySemanticsLabel(label)).rect.size;
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
      expect(
        tester.getSize(find.bySemanticsLabel(label)).shortestSide,
        greaterThanOrEqualTo(48),
        reason: label,
      );
    }
    semantics.dispose();
  });

  testWidgets('onboarding.goals.pictures: each goal tile shows a figure, and '
      'no fork and knife', (tester) async {
    await at(tester, OnboardingStep.goals);
    for (final a in Aim.values) {
      expect(
        find.descendant(of: tile(a.label), matching: find.byType(FormView)),
        findsOneWidget,
        reason: a.label,
      );
    }
    expect(
      find.byWidgetPredicate(
        (w) => w is GlyphIcon && w.glyph == Glyph.utensils,
      ),
      findsNothing,
    );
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
