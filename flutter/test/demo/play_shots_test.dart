import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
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

  testWidgets('the README screens, from play data', (tester) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final model = AppModel.memory(playNow, const []);
    tester.view
      ..devicePixelRatio = 3
      ..physicalSize = const Size(360 * 3, 780 * 3);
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
    await _shot(tester, 'readme/onboarding');
    await tester.ensureVisible(find.text('Load play data'));
    await tapText(tester, 'Load play data');
    await _shot(tester, 'readme/workout');
    final theme = model.prefs.theme;
    for (final (name, mode, tint) in [
      ('dark-green', Mode.dark, Tint.green),
      ('dark-graphite', Mode.dark, Tint.graphite),
      ('light-graphite', Mode.light, Tint.graphite),
      ('light-orange', Mode.light, Tint.orange),
    ]) {
      model.changeSettings((p) => p.theme = (mode: mode, tint: tint));
      await settle(tester);
      await _shot(tester, 'readme/themes/$name');
    }
    model.changeSettings((p) => p.theme = theme);
    await settle(tester);
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await settle(tester);
    }

    Future<void> visit(String name, Future<void> Function() open) async {
      await open();
      await _shot(tester, 'readme/$name');
      await back();
    }

    await visit('settings', () => tapLabel(tester, 'Settings'));
    await visit('water', () => tapText(tester, 'Water'));
    await visit('food', () => tapText(tester, 'Meals'));
    await tapLabel(tester, 'Progress');
    await _shot(tester, 'readme/history-week');
    await tapLabel(tester, 'Exercises');
    await _shot(tester, 'readme/muscle-map');
    await visit('body-weight', () => tapText(tester, 'Body weight'));
    await Scrollable.ensureVisible(
      find.text('Squat').evaluate().first,
      alignment: 0.15,
    );
    await settle(tester);
    await _shot(tester, 'readme/library');
    await visit('exercise', () => tapText(tester, 'Squat'));
    await visit('side-plank', () => tapText(tester, 'Side plank'));
    await tapLabel(tester, 'Account');
    await visit('strength', () => tapText(tester, 'Strength'));
    await visit('cardio', () async {
      await tapLabel(tester, 'Track');
      await tapText(tester, 'Cardio');
    });
    await visit('stretching', () async {
      await tapLabel(tester, 'Track');
      await tapText(tester, 'Stretch');
    });
    await tapLabel(tester, 'Home');
    await tapLabel(tester, 'Track');
    await tapText(tester, 'Workout');
    await _shot(tester, 'readme/start-menu');
    await tapText(tester, 'Program');
    await _shot(tester, 'readme/sets');
  }, skip: _dir == null);
}
