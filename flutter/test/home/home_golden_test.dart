import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';
import 'year_log.dart';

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
    for (final (name, palette) in [
      ('dark-blue', Palettes.darkBlue),
      ('light-graphite', Palettes.of(false, Tint.graphite)),
    ]) {
      testWidgets('muscles ${view.name} $name', (tester) async {
        shadows();
        await pumpWhole(tester, home(demo, view: view, palette: palette), 360);
        await expectLater(
          find.byType(MusclesCard),
          matchesGoldenFile('goldens/muscles-${view.name}-$name-360.png'),
        );
      });
    }
  }

  final year = fold(yearLog(now));
  for (final view in YearView.values) {
    for (final (name, palette, width, scale) in shots) {
      testWidgets('year ${view.name} $name', (tester) async {
        await pumpWhole(
          tester,
          home(year, year: view, palette: palette, width: width, scale: scale),
          width,
        );
        await expectLater(
          find
              .ancestor(
                of: find.byType(YearChart),
                matching: find.byType(Group),
              )
              .first,
          matchesGoldenFile('goldens/year-${view.name}-$name.png'),
        );
      });
    }
  }
}
