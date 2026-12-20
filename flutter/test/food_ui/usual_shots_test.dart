import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../settings_ui/harness.dart' as settings;
import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'usual_fixtures.dart';

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final screen = find.byType(FoodScreen);
  final image = await captureImage(
    tester.element(
      screen.evaluate().isEmpty ? find.byType(Overlay).first : screen,
    ),
  );
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

Future<Kit> _food(
  WidgetTester tester,
  Palette palette,
  double width,
  double scale,
) async {
  final report = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!'${d.exception}'.contains('overflowed')) report?.call(d);
  };
  addTearDown(() => FlutterError.onError = report);
  final kit = usualKit();
  kit.clock = at(today, 15, 7);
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

const _variants = [
  ('dark-360', 360.0, 1.0, true),
  ('light-360', 360.0, 1.0, false),
  ('dark-320-200', 320.0, 2.0, true),
  ('light-320-200', 320.0, 2.0, false),
];

void main() {
  final skip = _dir == null;

  for (final (name, width, scale, dark) in _variants) {
    final palette = dark ? Palettes.darkBlue : Palettes.of(false, Tint.blue);

    testWidgets('food page $name', (tester) async {
      await _food(tester, palette, width, scale);
      await _shot(tester, 'food-$name');
    }, skip: skip);

    testWidgets('meal sheet $name', (tester) async {
      await _food(tester, palette, width, scale);
      await tester.scrollUntilVisible(find.text('Meal'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meal'));
      await tester.pumpAndSettle();
      await _shot(tester, 'meal-$name');
    }, skip: skip);

    testWidgets('scan sheet $name', (tester) async {
      final kit = await _food(tester, palette, width, scale);
      kit.scans.add(ScanCode(yogurt.barcode));
      kit.pending[yogurt.barcode] = Completer<Lookup>().future;
      await tester.scrollUntilVisible(find.text('Scan barcode'), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan barcode'));
      await tester.pumpAndSettle();
      await _shot(tester, 'scan-$name');
    }, skip: skip);

    testWidgets('water $name', (tester) async {
      await _food(tester, palette, width, scale);
      await tester.tap(find.text('Water intake'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await _shot(tester, 'water-$name');
    }, skip: skip);

    for (final page in [SettingsPage.reminders, SettingsPage.goals]) {
      testWidgets('settings ${page.name} $name', (tester) async {
        final host = settings.Host(
          build: [
            ...settings.fixture(),
            (_) => usualHistory(settings.monday.date),
          ],
        );
        host.model.changeSettings(
          (p) => p
            ..mealReminder = true
            ..waterReminder = true,
        );
        await settings.open(
          tester,
          host,
          (c, nav) => nav.page(c, page),
          width: width,
          height: 1400,
          scale: scale,
          palette: palette,
        );
        await _shot(tester, 'settings-${page.name}-$name');
      }, skip: skip);
    }
  }
}
