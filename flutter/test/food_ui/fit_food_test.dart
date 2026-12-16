import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';

import '../stretch_ui/sweep.dart';
import 'fixtures.dart';

void main() {
  testWidgets('the Food tab fits every width and text size', (tester) async {
    final kit = Kit().seeded();
    await sweep(tester, food(kit, Recorder(() => now, foodSeed)));
  });

  testWidgets('the Food tab keeps every word of its photo pills whole at '
      '130% text', (tester) async {
    final kit = Kit().seeded();
    await sweep(tester, food(kit, Recorder(() => now, foodSeed)), at: [1.3]);
  });

  testWidgets('the meal sheet fits every width and text size', (tester) async {
    final kit = Kit().seeded();
    await sweep(
      tester,
      food(kit, Recorder(() => now, foodSeed)),
      prepare: () async {
        await tester.scrollUntilVisible(find.text('Chicken salad'), 200);
        await tester.tap(find.text('Chicken salad'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('the scan sheet fits every width and text size', (tester) async {
    final kit = Kit()
      ..scans.add(const ScanCode('0001234567890'))
      ..answer = (_) => const Found(yogurt);
    await sweep(
      tester,
      food(kit, Recorder(() => now, foodSeed)),
      prepare: () async {
        await tester.scrollUntilVisible(find.text('Scan barcode'), 200);
        await tester.tap(find.text('Scan barcode'));
        await tester.pumpAndSettle();
      },
    );
  });
}
