import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;

import '../onboarding/harness.dart';
import 'shell_test.dart' show bubbleOf, bubbleRect, hold, weighed;

final _bubbles = find
    .ancestor(of: bubbleOf('Workout'), matching: find.byType(Stack))
    .first;

void main() {
  for (final (name, dark, width, text) in [
    ('dark-blue-360', true, 360.0, 1.0),
    ('light-graphite-360', false, 360.0, 1.0),
    ('dark-blue-320-200', true, 320.0, 2.0),
    ('light-graphite-320-200', false, 320.0, 2.0),
  ]) {
    testWidgets('the open Track menu, and Workout bloomed, $name', (
      tester,
    ) async {
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rig = weighed();
      rig.prefs.theme = dark
          ? (mode: prefs.Mode.dark, tint: prefs.Tint.blue)
          : (mode: prefs.Mode.light, tint: prefs.Tint.graphite);
      await launch(tester, rig, width: width);
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      await expectLater(
        _bubbles,
        matchesGoldenFile('goldens/track-menu-$name.png'),
      );
      await tester.tap(bubbleOf('Workout'));
      await settle(tester);
      await expectLater(
        _bubbles,
        matchesGoldenFile('goldens/track-bloom-$name.png'),
      );
    });
  }

  testWidgets('the Track menu mid-gesture: a held finger stretching the '
      'bubbles toward it, one captured, Workout\'s three falling back, and '
      'the bubbles falling into the button', (tester) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final rig = weighed();
    rig.prefs.theme = (mode: prefs.Mode.dark, tint: prefs.Tint.blue);
    await launch(tester, rig, width: 360);
    final g = await hold(tester);
    final workout = bubbleRect(tester, 'Workout').center;
    final food = bubbleRect(tester, 'Food').center;
    Future<void> frame(String name) =>
        expectLater(_bubbles, matchesGoldenFile('goldens/track-$name.png'));

    await g.moveTo(workout + const Offset(-50, -60));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await frame('stretch');
    await g.moveTo(food + const Offset(8, -10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await frame('capture');
    await g.moveTo(workout);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 1000));
    await g.moveTo(const Offset(40, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    await frame('collapse');
    await tester.pump(const Duration(milliseconds: 600));
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await frame('fall');
    await settle(tester);
  });
}
