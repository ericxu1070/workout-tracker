import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/settings_ui/appearance.dart';
import 'package:repsilon/workout/session.dart';

import '../onboarding/harness.dart';
import '../settings_ui/golden_test.dart' show looks;

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(seconds: 1));
  final image = await captureImage(tester.element(find.byType(Repsilon)));
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

/// Taps from Home's Start workout until the first set shows, as each build
/// asks.
Future<void> toFirstSet(WidgetTester tester, String? before) async {
  await tapText(tester, 'Start workout');
  if (before != null) await _shot(tester, before);
  for (var i = 0; i < 8 && find.byType(SessionScreen).evaluate().isEmpty; i++) {
    for (final t in [
      'Start program',
      'Start or log',
      'Start workout',
      'Save and continue',
    ]) {
      if (find.text(t).hitTestable().evaluate().isNotEmpty) {
        await guard(tester);
        await tapText(tester, t);
      }
    }
  }
}

void main() {
  final skip = _dir == null;
  for (final (look, appearance, width, scale) in looks) {
    Future<Rig> show(WidgetTester tester, List<int> log) async {
      final rig = Rig(log: log, allowed: false)
        ..prefs.onboarding = Onboarding.done;
      rig.model.changeSettings((p) => saveAppearance(p, appearance));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester, rig, width: width);
      return rig;
    }

    testWidgets('first workout $look', skip: skip, (tester) async {
      await show(tester, const []);
      await toFirstSet(tester, 'start-$look');
      await _shot(tester, 'first-set-$look');
      await tapLabel(tester, 'Log Squat set 1');
      await _shot(tester, 'after-set-1-$look');
      for (final t in ['Good', 'Not now']) {
        if (find.text(t).evaluate().isNotEmpty) {
          await tapText(tester, t);
          await _shot(tester, 'after-${t.replaceAll(' ', '-')}-$look');
        }
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('swap $look', skip: skip, (tester) async {
      await show(tester, started());
      await toFirstSet(tester, null);
      await tapText(tester, 'Swap');
      await _shot(tester, 'swap-$look');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
