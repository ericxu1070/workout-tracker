import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(tester.element(find.byType(FoodScreen)));
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

Future<void> _sheet(
  WidgetTester tester, {
  required Palette palette,
  double width = 360,
  double scale = 1,
}) async {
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
  await tester.scrollUntilVisible(find.text('Chicken salad'), 200);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Chicken salad'));
  await tester.pumpAndSettle();
}

const _times = [0, 40, 80, 120, 160, 200, 300];

void main() {
  final skip = _dir == null;

  for (final (name, palette, width, scale) in [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ]) {
    testWidgets('meal sheet $name', (tester) async {
      await _sheet(tester, palette: palette, width: width, scale: scale);
      await _shot(tester, 'meal-$name');
    }, skip: skip);
  }

  testWidgets('meal sheet swipe strip', (tester) async {
    await _sheet(tester, palette: Palettes.darkBlue);
    final photo = find.descendant(
      of: find.byType(PhotoEstimates),
      matching: find.byType(MealPhoto),
    );
    final g = await tester.startGesture(tester.getCenter(photo.first));
    var ms = 0;
    for (var i = 0; i < 10; i++) {
      ms += 16;
      await g.moveBy(
        const Offset(-16, 0),
        timeStamp: Duration(milliseconds: ms),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _shot(tester, 'swipe-held');
    await g.up(timeStamp: Duration(milliseconds: ms + 16));
    var at = 0;
    for (final t in _times) {
      await tester.pump(Duration(milliseconds: t - at));
      at = t;
      await _shot(tester, 'swipe-$t');
    }
  }, skip: skip);
}
