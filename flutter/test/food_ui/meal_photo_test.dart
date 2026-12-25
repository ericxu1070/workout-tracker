import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/ui/theme.dart';

import 'fixtures.dart';

/// The image [MealPhoto] draws, once it is read.
Future<ui.Image> _drawn(WidgetTester tester, MealPhoto photo) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 3, size: Size(360, 800)),
      child: RepsilonTheme(
        palette: Palettes.of(true, Tint.iris),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: photo),
        ),
      ),
    ),
  );
  final raw = find.byType(RawImage);
  while (raw.evaluate().isEmpty) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await tester.pump();
  }
  return tester.widget<RawImage>(raw).image!;
}

void main() {
  testWidgets('a meal thumbnail decodes at the size it is drawn, its full view '
      'whole', (tester) async {
    final dir = Directory.systemTemp.createTempSync('meals');
    addTearDown(() => dir.deleteSync(recursive: true));
    File photo(String name, int w, int h) =>
        File('${dir.path}/$name')
          ..writeAsBytesSync(plate(0x204060, 0xc08040, width: w, height: h));
    final tall = photo('tall.bmp', 1080, 1440);
    final wide = photo('wide.bmp', 1440, 1080);
    final tiny = photo('tiny.bmp', 100, 90);
    (int, int) size(ui.Image i) => (i.width, i.height);
    MealPhoto thumb(File f) => MealPhoto(f, now, width: 72, height: 72);
    await tester.runAsync(() async {
      expect(size(await _drawn(tester, thumb(tall))), (216, 288));
      expect(size(await _drawn(tester, thumb(wide))), (288, 216));
      expect(size(await _drawn(tester, thumb(tiny))), (100, 90));
      expect(size(await _drawn(tester, MealPhoto(wide, now, height: 180))), (
        1080,
        810,
      ));

      await _drawn(tester, thumb(tall));
      final full = MealPhoto(tall, now, maxHeight: 320);
      expect(size(await _drawn(tester, full)), (
        216,
        288,
      ), reason: 'the thumbnail stands in until the photo is read');
      while (tester.widget<RawImage>(find.byType(RawImage)).image!.width ==
          216) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await tester.pump();
      }
      expect(size(tester.widget<RawImage>(find.byType(RawImage)).image!), (
        1080,
        1440,
      ));

      final cache = PaintingBinding.instance.imageCache;
      SmallPhoto.evictAll(tall);
      expect(cache.containsKey(FileImage(tall)), isFalse);
      expect(SmallPhoto.ready(tall), isNull);
    });
  });
}
