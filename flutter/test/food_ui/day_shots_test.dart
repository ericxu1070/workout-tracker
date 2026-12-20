import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/log/events.dart';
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

final _day = today.minusDays(1);

final _meals = [
  (at(_day, 7, 40), 0xc9b79c, 'Oatmeal', 300, 420),
  (at(_day, 10, 59), 0xf1c232, 'Banana', 90, 120),
  (at(_day, 12, 15), 0x6aa84f, 'Chicken salad', 450, 620),
  (at(_day, 15, 50), 0xe69138, null, 0, 0),
  (at(_day, 19, 30), 0xcc4125, 'Pasta', 650, 900),
  (at(today, 1, 30), 0x8e7cc3, 'Toast', 150, 220),
];

final _seed = <Event>[
  for (final (t, _, label, low, high) in _meals)
    if (label != null)
      FoodEstimate(
        meal: FoodLog.name(t),
        label: label,
        kcalLow: low,
        kcalHigh: high,
        confirmed: true,
      ),
];

void main() {
  final skip = _dir == null;

  for (final (name, palette, width, scale) in [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ]) {
    testWidgets('food day $name', (tester) async {
      final kit = Kit();
      for (final (t, color, _, _, _) in _meals) {
        kit.meal(t, color);
      }
      surface(tester, width, scale > 1 ? 3200 : 1500);
      await kit.precache(tester);
      await tester.pumpWidget(
        app(
          food(kit, Recorder(() => now, _seed)),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Day before'));
      await tester.pumpAndSettle();
      await _shot(tester, 'food-day-$name');
    }, skip: skip);

    testWidgets('add meals $name', (tester) async {
      final kit = Kit();
      kit.photos.picks.add([
        kit.photo(0x6aa84f, at(today, 12, 5)),
        kit.photo(0xe69138, at(today, 12, 20)),
        kit.photo(0xcc4125),
      ]);
      surface(tester, width, scale > 1 ? 1600 : 800);
      await kit.precache(tester);
      await tester.pumpWidget(
        app(
          food(kit, Recorder(() => now, const [])),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose photo').last);
      await tester.pumpAndSettle();
      await _shot(tester, 'add-$name');
    }, skip: skip);

    testWidgets('food camera $name', (tester) async {
      final kit = Kit();
      final shots = [
        for (final c in [0x6aa84f, 0xe69138, 0xcc4125, 0xc9b79c]) kit.photo(c),
      ];
      kit.camera = FakeCamera(() => shots.removeAt(0));
      surface(tester, width, 760);
      await kit.precache(tester);
      await tester.pumpWidget(
        app(
          food(kit, Recorder(() => now, const [])),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Take photo').last);
        await tester.pumpAndSettle();
      }
      await _shot(tester, 'camera-$name');
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      await _shot(tester, 'camera-keep-$name');
    }, skip: skip);
  }
}
