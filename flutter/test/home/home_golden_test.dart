import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

/// Draws shadows, as the device does, for this test only.
void shadows() {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
}

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    testWidgets('home $name', (tester) async {
      shadows();
      await pumpWhole(
        tester,
        home(demo, palette: palette, width: width, scale: scale),
        width,
      );
      await expectLater(
        find.byType(TabFrame),
        matchesGoldenFile('goldens/home-$name.png'),
      );
    });
  }

  for (final view in MuscleView.values) {
    testWidgets('muscles ${view.name}', (tester) async {
      shadows();
      await pumpWhole(tester, home(demo, view: view), 360);
      await expectLater(
        find.byType(MusclesCard),
        matchesGoldenFile('goldens/muscles-${view.name}-dark-blue-360.png'),
      );
    });
  }
}
