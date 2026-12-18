import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/main.dart' show Repsilon;
import 'package:repsilon/settings/prefs.dart';

import '../app/workout_bar_test.dart' show lifting;
import 'harness.dart';

final _dir = Platform.environment['PROFILE_SHOTS'];

const _themes = {
  'dark-blue': (mode: Mode.dark, tint: Tint.blue),
  'light-graphite': (mode: Mode.light, tint: Tint.graphite),
};

const _sizes = [('360', 360.0, 1.0), ('320-200', 320.0, 2.0)];

Future<void> _match(WidgetTester tester, String name) async {
  if (_dir == null) {
    await expectLater(
      find.byType(Repsilon),
      matchesGoldenFile('goldens/$name.png'),
    );
    return;
  }
  final image = await captureImage(tester.binding.rootElement!);
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

Future<Rig> _app(
  WidgetTester tester,
  Rig rig,
  Theme theme,
  double width,
  double text,
) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  rig.prefs.theme = theme;
  await launch(tester, rig, width: width);
  return rig;
}

Rig _due() => Rig(log: started())
  ..prefs.profileDue = true
  ..prefs.startRemindersOff();

void main() {
  for (final MapEntry(key: tone, value: theme) in _themes.entries) {
    for (final (size, width, text) in _sizes) {
      final name = '$tone-$size';
      testWidgets('home with the profile card $name', (tester) async {
        await _app(tester, _due(), theme, width, text);
        await tester.ensureVisible(find.text('Not now'));
        await settle(tester);
        await _match(tester, 'profile-card-$name');
      });

      testWidgets('your body $name', (tester) async {
        await _app(tester, _due(), theme, width, text);
        await tapText(tester, 'Your body');
        await _match(tester, 'profile-body-$name');
      });

      testWidgets('log weight $name', (tester) async {
        await _app(tester, _due(), theme, width, text);
        await tapText(tester, 'Body weight');
        await _match(tester, 'profile-weight-$name');
      });

      testWidgets('reminders $name', (tester) async {
        await _app(tester, _due(), theme, width, text);
        await tapText(tester, 'Reminders');
        await _match(tester, 'profile-reminders-$name');
      });

      testWidgets('home under the workout bar $name', (tester) async {
        await _app(tester, lifting(theme), theme, width, text);
        await _match(tester, 'home-bar-$name');
      });
    }
  }

  testWidgets('home under the workout bar at 115% text', (tester) async {
    await _app(
      tester,
      lifting(_themes['dark-blue']!),
      _themes['dark-blue']!,
      360,
      1.15,
    );
    await _match(tester, 'home-bar-dark-blue-360-115');
  });
}
