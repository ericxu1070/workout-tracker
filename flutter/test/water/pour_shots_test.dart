import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'recorder.dart';

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(tester.element(find.byType(WaterScreen)));
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

const _times = [0, 100, 200, 300, 420, 600, 800, 1000];

void main() {
  final skip = _dir == null;

  for (final (name, palette, width, scale) in [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ]) {
    testWidgets('water pour $name', (tester) async {
      surface(tester, width, 1100);
      final log = Recorder(() => now, waterSeed);
      await tester.pumpWidget(
        app(
          Live(
            log,
            (state) => WaterScreen(
              state: state,
              day: today,
              today: today,
              now: () => now,
              apply: log.apply,
              goalMl: 2600,
              onBack: () {},
            ),
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await _shot(tester, 'water-$name');
      await tester.tap(find.text('Log 250 ml'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await _shot(tester, 'water-fill-100-$name');
      await tester.pump(const Duration(milliseconds: 250));
      await _shot(tester, 'water-pour-350-$name');
      await tester.pumpAndSettle();
      await _shot(tester, 'water-end-$name');
    }, skip: skip);
  }

  testWidgets('water pour strip', (tester) async {
    surface(tester, 360, 1100);
    final log = Recorder(() => now, waterSeed);
    await tester.pumpWidget(
      app(
        Live(
          log,
          (state) => WaterScreen(
            state: state,
            day: today,
            today: today,
            now: () => now,
            apply: log.apply,
            goalMl: 2600,
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log 250 ml'));
    var at = 0;
    for (final t in _times) {
      await tester.pump(Duration(milliseconds: t - at));
      at = t;
      await _shot(tester, 'pour-$t');
    }
    await tester.pumpAndSettle();
  }, skip: skip);
}
