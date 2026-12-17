import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/demo/play_data.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';

import '../onboarding/harness.dart' show settle, tapLabel, tapText;
import '../stretch_ui/harness.dart' show FakeCoach;
import 'play_data_test.dart' show playNow;

final _dir = Platform.environment['PLAY_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(find.byType(Repsilon).evaluate().single);
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

void main() {
  for (final (name, dark, width, text) in [
    ('dark-360', true, 360.0, 1.0),
    ('light-360', false, 360.0, 1.0),
    ('dark-320-200', true, 320.0, 2.0),
    ('light-320-200', false, 320.0, 2.0),
  ]) {
    testWidgets('the setup with Load play data, and the app after it, $name', (
      tester,
    ) async {
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final model = AppModel.memory(playNow, const []);
      model.prefs.theme = dark
          ? (mode: Mode.dark, tint: Tint.blue)
          : (mode: Mode.light, tint: Tint.graphite);
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = Size(width * 2, 1600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Repsilon(
          model: model,
          coachOf: (_) => FakeCoach(),
          celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
          loadPlayData: () => loadPlayData(model),
        ),
      );
      await settle(tester);
      await tester.ensureVisible(find.text('Load play data'));
      await settle(tester);
      await _shot(tester, 'setup-$name');
      await tapText(tester, 'Load play data');
      await _shot(tester, 'home-$name');
      await tapLabel(tester, 'Progress');
      await _shot(tester, 'progress-$name');
    }, skip: _dir == null);
  }
}
