import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;

import '../onboarding/harness.dart';
import 'shell_test.dart' show bubbleOf, weighed;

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
}
