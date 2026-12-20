import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'usual_fixtures.dart';

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    Future<Kit> show(WidgetTester tester) async {
      final kit = usualKit()..clock = at(today, 15, 7);
      surface(tester, width, 800);
      await kit.precache(tester);
      await tester.pumpWidget(
        app(
          food(
            kit,
            Recorder(() => kit.clock, usualSeed),
            cupMl: 500,
            cupUsual: true,
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      return kit;
    }

    Future<void> tap(WidgetTester tester, String text) async {
      if (find.text(text).evaluate().isEmpty) {
        await tester.scrollUntilVisible(find.text(text), 200);
      }
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    testWidgets('usual meal sheet $name', (tester) async {
      await show(tester);
      await tap(tester, 'Meal');
      await tester.ensureVisible(find.text('Your usual'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/usual-meal-$name.png'),
      );
    });

    testWidgets('usual scan sheet $name', (tester) async {
      final kit = await show(tester);
      kit
        ..scans.add(ScanCode(yogurt.barcode))
        ..pending[yogurt.barcode] = Completer<Lookup>().future;
      await tap(tester, 'Scan barcode');
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/usual-scan-$name.png'),
      );
    });

    testWidgets('usual water $name', (tester) async {
      await show(tester);
      await tester.tap(find.text('Water intake'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/usual-water-$name.png'),
      );
    });
  }
}
