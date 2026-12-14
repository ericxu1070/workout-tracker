import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/settings_ui/appearance.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/water_screen.dart';

import '../exercises/exercises_test.dart' show bodyWeightOf, exercisesOf;
import '../history/fixtures.dart' as history show now;
import '../history/fixtures.dart' show FakePick, empty, recorder;
import '../history/history_test.dart' show historyOf;
import '../onboarding/harness.dart' show Rig, launch, started, tapText;
import '../water/fixtures.dart' as water;
import '../water/recorder.dart' as water;
import '../history/shots.dart';
import '../stretch_ui/harness.dart' show app, surface, today, whole;

Future<void> _screen(
  WidgetTester tester,
  Widget screen,
  (String, Palette, double, double) shot, {
  double height = 800,
}) async {
  final (_, palette, width, scale) = shot;
  surface(tester, width, height);
  await tester.pumpWidget(
    app(screen, palette: palette, width: width, scale: scale),
  );
  await tester.pumpAndSettle();
}

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(
    tester.element(find.byType(WidgetsApp).first),
  );
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

void main() {
  final skip = _dir == null;
  for (final (name, palette, width, scale) in shots) {
    final shot = (name, palette, width, scale);
    testWidgets('tall glass $name', (tester) async {
      final log = water.Recorder(() => water.now, water.waterSeed);
      await _screen(
        tester,
        WaterScreen(
          state: log.state,
          day: water.today,
          today: water.today,
          now: () => water.now,
          apply: log.apply,
          goalMl: 2600,
          cupMl: 450,
          onBack: () {},
        ),
        shot,
        height: 1100,
      );
      await _shot(tester, 'tall-glass-$name');
    }, skip: skip);

    testWidgets('hold row $name', (tester) async {
      final r = recorder();
      r.apply(
        Commands.quickLog(
          r.state,
          'Side plank',
          1,
          30,
          0,
          history.now,
          right: 25,
        ),
      );
      await _screen(tester, exercisesOf(r), shot, height: 1400);
      await _shot(tester, 'hold-row-$name');
    }, skip: skip);

    testWidgets('month empty $name', (tester) async {
      await _screen(tester, historyOf(empty(), FakePick(null)), shot);
      await tester.tapAt(tester.getCenter(find.text('Month').first));
      await tester.pumpAndSettle();
      await whole(tester);
      await _shot(tester, 'month-empty-$name');
    }, skip: skip);

    testWidgets('account $name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rig = Rig(log: started());
      rig.model.changeSettings(
        (p) => saveAppearance(
          p,
          palette == Palettes.darkBlue
              ? const Appearance(Mode.dark, Tint.blue)
              : const Appearance(Mode.light, Tint.graphite),
        ),
      );
      await launch(tester, rig, width: width);
      await tapText(tester, 'Account');
      await tester.scrollUntilVisible(
        find.textContaining('Kept private'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await _shot(tester, 'account-$name');
    }, skip: skip);

    testWidgets('desk reset $name', (tester) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(
          StretchRoutineScreen(
            routine: StretchRoutines.of('desk-reset', null, today),
            editing: false,
            onBack: () {},
            onStart: () {},
            onDuplicate: () {},
            onEdit: (_) {},
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await whole(tester);
      await _shot(tester, 'desk-reset-$name');
    }, skip: skip);

    testWidgets('swiped weigh-in $name', (tester) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(
          bodyWeightOf(recorder()),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byType(SwipeToDelete).first;
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      final finger = await tester.startGesture(tester.getCenter(row));
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(-15, 0));
        await tester.pump();
      }
      await _shot(tester, 'swipe-open-$name');
      await finger.up();
      await tester.pumpAndSettle();
    }, skip: skip);
  }
}
