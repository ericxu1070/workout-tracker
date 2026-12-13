import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/ui/muscle_map.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

Finder get _map => find.byType(MuscleMap);

MusclePainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(of: _map, matching: find.byType(CustomPaint)),
            )
            .painter!
        as MusclePainter;

/// Every ancestor of the map that could make it see-through.
Iterable<double> _opacities(WidgetTester tester) => [
  for (final w in tester.widgetList(
    find.ancestor(of: _map, matching: find.byType(Opacity)),
  ))
    (w as Opacity).opacity,
  for (final w in tester.widgetList(
    find.ancestor(of: _map, matching: find.byType(FadeTransition)),
  ))
    (w as FadeTransition).opacity.value,
];

void main() {
  for (final (from, to) in [
    (MuscleView.sets, MuscleView.recovery),
    (MuscleView.recovery, MuscleView.untrained),
    (MuscleView.untrained, MuscleView.sets),
  ]) {
    testWidgets('${from.label} to ${to.label}: every frame paints one opaque '
        'map with every muscle filled, its colors easing from the old view to '
        'the new', (tester) async {
      await pumpWhole(tester, home(demo, view: from), 360);
      final before = Map.of(_painter(tester).fills);
      await tester.tap(
        find
            .descendant(
              of: find.byType(MusclesCard),
              matching: find.text(to.label),
            )
            .first,
        warnIfMissed: false,
      );
      final frames = <Map<Muscle, Color>>[];
      for (var ms = 0; ms <= 400; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_map, findsOneWidget, reason: '$ms ms');
        expect(_opacities(tester), everyElement(1.0), reason: '$ms ms');
        final fills = _painter(tester).fills;
        expect(fills.keys.toSet(), Muscle.values.toSet(), reason: '$ms ms');
        for (final c in fills.values) {
          expect(alphaOf(c), 1.0, reason: '$ms ms');
        }
        frames.add(Map.of(fills));
      }
      final after = frames.last;
      expect(after, isNot(before));
      expect(frames.where((f) => !mapEquals(f, after)), isNotEmpty);
      for (final m in Muscle.values) {
        if (before[m] == after[m]) continue;
        final step = [
          for (final f in frames)
            (lum(f[m]!) - lum(before[m]!)) / (lum(after[m]!) - lum(before[m]!)),
        ];
        for (var i = 1; i < step.length; i++) {
          expect(
            step[i],
            greaterThanOrEqualTo(step[i - 1] - 0.02),
            reason: '$m',
          );
        }
      }
    });
  }

  testWidgets('with animations off the map switches in one frame', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpWhole(tester, home(demo), 360);
    await tester.tap(find.text('Recovery').first, warnIfMissed: false);
    await tester.pump();
    final first = Map.of(_painter(tester).fills);
    await tester.pumpAndSettle();
    expect(_painter(tester).fills, first);
    expect(_map, findsOneWidget);
  });
}

bool mapEquals(Map<Muscle, Color> a, Map<Muscle, Color> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
