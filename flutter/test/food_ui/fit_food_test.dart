import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/photos_shelf.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../photos/photos_shelf_test.dart' as photos;
import '../stretch_ui/harness.dart' show app;
import '../stretch_ui/sweep.dart';
import 'fixtures.dart';
import 'usual_fixtures.dart';

void main() {
  testWidgets('the Food tab fits every width and text size', (tester) async {
    final kit = Kit().seeded();
    await sweep(tester, food(kit, Recorder(() => now, foodSeed)));
  });

  testWidgets('the Food tab with usual meals and one logged again fits every '
      'width and text size', (tester) async {
    final log = Recorder(() => at(today, 10, 20), [
      ...usualSeed,
      FoodEstimate(
        meal: FoodLog.scanName(at(today, 9, 30)),
        label: 'Eggs',
        kcalLow: 200,
        kcalHigh: 300,
        confirmed: true,
      ),
    ]);
    await sweep(tester, food(Kit()..clock = at(today, 10, 20), log));
  });

  testWidgets('the Food tab after Photos is refused fits every width and text '
      'size', (tester) async {
    const gallery = Gallery(photos.channel);
    final kit = Kit(
      gallery: gallery,
      shelf: (dir) {
        photos.FakePhotos(dir).access = 'none';
        return PhotosShelf(gallery, gallery.meals, DirShelf(dir));
      },
    );
    await sweep(tester, food(kit, Recorder(() => now, waterSeed)));
    expect(find.text(allowInSettings), findsOneWidget);
  });

  testWidgets('the Food tab keeps every word of its photo pills whole at '
      '130% text', (tester) async {
    final kit = Kit().seeded();
    await sweep(tester, food(kit, Recorder(() => now, foodSeed)), at: [1.3]);
  });

  testWidgets('Choose photo is a circle as high as Take photo, and picks', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(640, 1600);
    final kit = Kit();
    await tester.pumpWidget(
      app(food(kit, Recorder(() => now, foodSeed)), width: 320, scale: 2),
    );
    await tester.pumpAndSettle();
    final take = tester.getRect(find.widgetWithText(PillButton, 'Take photo'));
    final choose = find.byWidgetPredicate((w) => w is PillButton && w.round);
    final circle = tester.getRect(choose);
    expect(circle.width, circle.height);
    expect(circle.height, take.height);
    expect(circle.height, greaterThanOrEqualTo(48));
    expect(circle.top, take.top);
    expect(circle.left, greaterThan(take.right));
    expect(circle.right, 320 - Space.lg);
    expect(find.bySemanticsLabel('Choose photo'), findsOneWidget);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(kit.photos.opened, 1);
  });

  testWidgets('a double tap on Delete meal asks and deletes nothing', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1600);
    final kit = Kit().seeded();
    await tester.pumpWidget(app(food(kit, Recorder(() => now, foodSeed))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Chicken salad'), 200);
    await tester.tap(find.text('Chicken salad'));
    await tester.pumpAndSettle();
    final at = tester.getCenter(find.bySemanticsLabel('Delete meal'));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(find.text('Delete meal')).left, lessThan(at.dx));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(find.text('Delete this meal?'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Delete meal'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this meal?'), findsNothing);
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
