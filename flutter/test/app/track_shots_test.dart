import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show trackCenter, weighed;

final _dir = Platform.environment['TRACK_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(tester.element(find.byType(TabFrame)));
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

Future<void> _app(
  WidgetTester tester, {
  required bool dark,
  double width = 360,
  double text = 1,
}) async {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final rig = weighed();
  rig.prefs.theme = dark
      ? (mode: prefs.Mode.dark, tint: prefs.Tint.blue)
      : (mode: prefs.Mode.light, tint: prefs.Tint.graphite);
  await launch(tester, rig, width: width);
}

const _times = [0, 100, 200, 300, 450, 600, 800];

void main() {
  final skip = _dir == null ? 'writes PR stills when TRACK_SHOTS is set' : null;

  for (final (name, dark, width, text) in [
    ('dark-blue-360', true, 360.0, 1.0),
    ('light-graphite-360', false, 360.0, 1.0),
    ('dark-blue-320-200', true, 320.0, 2.0),
    ('light-graphite-320-200', false, 320.0, 2.0),
  ]) {
    testWidgets('track menu open $name', (tester) async {
      await _app(tester, dark: dark, width: width, text: text);
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      await _shot(tester, 'open-$name');
    }, skip: skip != null);
  }

  testWidgets('track menu tap strip', (tester) async {
    await _app(tester, dark: true);
    await tester.tap(find.bySemanticsLabel('Track').last);
    var at = 0;
    for (final t in _times) {
      await tester.pump(Duration(milliseconds: t - at));
      at = t;
      await _shot(tester, 'tap-$t');
    }
  }, skip: skip != null);

  testWidgets('track menu hold strip', (tester) async {
    await _app(tester, dark: true);
    final g = await tester.startGesture(trackCenter(tester));
    await tester.pump(Motion.longPress);
    var at = 0;
    for (final t in _times) {
      await tester.pump(Duration(milliseconds: t - at));
      at = t;
      await _shot(tester, 'hold-$t');
    }
    await g.up();
    await settle(tester);
  }, skip: skip != null);
}
