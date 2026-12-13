import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show app, surface, whole;
import 'fixtures.dart';

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    Future<Kit> show(WidgetTester tester) async {
      final kit = Kit().seeded();
      surface(tester, width, 800);
      await kit.precache(tester);
      await tester.pumpWidget(
        app(
          food(kit, Recorder(() => now, foodSeed)),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      return kit;
    }

    testWidgets('food $name', (tester) async {
      await show(tester);
      await whole(tester);
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/food-$name.png'),
      );
    });

    testWidgets('meal sheet $name', (tester) async {
      await show(tester);
      await tester.scrollUntilVisible(find.text('Chicken salad'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chicken salad'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/meal-$name.png'),
      );
    });

    testWidgets('scan sheet $name', (tester) async {
      final kit = await show(tester);
      kit.scans.add(const ScanCode('0001234567890'));
      kit.answer = (_) => const Found(yogurt);
      await tester.scrollUntilVisible(find.text('Scan barcode'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan barcode'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(FoodScreen),
        matchesGoldenFile('goldens/scan-$name.png'),
      );
    });
  }
}
