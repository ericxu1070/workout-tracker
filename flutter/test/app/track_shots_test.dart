import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/ui/theme.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show bubbleRect, trackCenter, weighed;

final _dir = Platform.environment['TRACK_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(tester.binding.rootElement!);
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

const _times = [0, 100, 200, 300, 450];

Future<void> _strip(WidgetTester tester, String name) async {
  var at = 0;
  for (final t in _times) {
    await tester.pump(Duration(milliseconds: t - at));
    at = t;
    await _shot(tester, '$name-$t');
  }
}

void main() {
  final skip = _dir == null ? 'writes PR stills when TRACK_SHOTS is set' : null;

  for (final (name, dark, width, text) in [
    ('dark-blue-360', true, 360.0, 1.0),
    ('light-graphite-360', false, 360.0, 1.0),
    ('dark-blue-320-200', true, 320.0, 2.0),
    ('light-graphite-320-200', false, 320.0, 2.0),
  ]) {
    testWidgets('track menu open and Workout bloomed $name', (tester) async {
      await _app(tester, dark: dark, width: width, text: text);
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      await _shot(tester, 'open-$name');
      await tester.tapAt(bubbleRect(tester, 'Workout').center);
      await settle(tester);
      await _shot(tester, 'bloom-$name');
    }, skip: skip != null);

    testWidgets('track menu held: Workout leaning down, its caption under it, '
        'and Weight captured $name', (tester) async {
      await _app(tester, dark: dark, width: width, text: text);
      var from = trackCenter(tester);
      final g = await tester.startGesture(from);
      await tester.pump(Motion.longPress);
      await settle(tester);
      final workout = bubbleRect(tester, 'Workout');
      final weight = bubbleRect(tester, 'Weight').center;
      for (final (shot, to) in [
        ('lean', workout.bottomCenter + const Offset(0, 40)),
        ('weight', weight),
      ]) {
        for (var k = 1; k <= 20; k++) {
          await g.moveTo(Offset.lerp(from, to, k / 20)!);
          await tester.pump(const Duration(milliseconds: 16));
        }
        from = to;
        await tester.pump(const Duration(milliseconds: 400));
        await _shot(tester, '$shot-$name');
      }
      await g.up();
      await settle(tester);
    }, skip: skip != null);
  }

  testWidgets('track menu tap strip', (tester) async {
    await _app(tester, dark: true);
    await tester.tap(find.bySemanticsLabel('Track').last);
    await _strip(tester, 'tap');
  }, skip: skip != null);

  testWidgets('track menu hold strip, the finger sliding onto Stretch', (
    tester,
  ) async {
    await _app(tester, dark: true);
    final plus = trackCenter(tester);
    await tester.tap(find.bySemanticsLabel('Track').last);
    await settle(tester);
    final stretch = bubbleRect(tester, 'Stretch').center;
    final workout = bubbleRect(tester, 'Workout').center;
    await tester.tapAt(const Offset(180, 60));
    await settle(tester);
    final g = await tester.startGesture(plus);
    await tester.pump(Motion.longPress);
    var at = 0;
    for (final t in _times) {
      for (; at < t; at += 10) {
        await g.moveTo(Offset.lerp(plus, stretch, (at / 300).clamp(0, 1))!);
        await tester.pump(const Duration(milliseconds: 10));
      }
      await _shot(tester, 'hold-$t');
    }
    await g.moveTo(workout);
    await tester.pump();
    await _strip(tester, 'rest');
    await g.up();
    await settle(tester);
  }, skip: skip != null);

  testWidgets('track menu ripple strip, Food', (tester) async {
    await _app(tester, dark: true);
    await tester.tap(find.bySemanticsLabel('Track').last);
    await settle(tester);
    await tester.tapAt(bubbleRect(tester, 'Food').center);
    await _strip(tester, 'ripple');
  }, skip: skip != null);
}
