import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show InkResponse;
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/exercises/row_zoom.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import '../../app/shell_test.dart' show weighed, scrollOf;
import '../../onboarding/harness.dart';
import 'curves_test.dart' show leanRatio;

final page = find.byType(LiftScreen);
const screen = Rect.fromLTWH(0, 0, 360, 800);

Future<Rect> openRow(WidgetTester tester) async {
  await launch(tester, weighed());
  await tapText(tester, 'Exercises');
  await tester.drag(scrollOf(ExercisesScreen), const Offset(0, -360));
  await settle(tester);
  final row = find.byType(FigureRow).hitTestable().first;
  final bounds = tester.getRect(row);
  expect(
    find.descendant(of: row, matching: find.bySubtype<InkResponse>()),
    findsNothing,
  );
  await tester.tap(row);
  await tester.pump();
  await tester.pump();
  return bounds;
}

void checkFrame(WidgetTester tester, Rect row, double p) {
  final expected = Rect.lerp(row, screen, p)!;
  final top = tester.getTopLeft(page);
  expect(top.dx, closeTo(expected.left, 0.01));
  expect(top.dy, closeTo(expected.top, 0.01));
  expect(tester.getTopRight(page).dx, closeTo(expected.right, 0.01));
  final clip = find.ancestor(of: page, matching: find.byType(ClipRRect)).first;
  final shape = tester.widget<ClipRRect>(clip).clipper!.getClip(screen.size);
  expect(shape.bottom, closeTo(expected.bottom, .01));
  expect(shape.tlRadiusX, closeTo(Radii.lg * (1 - p), .001));
  final scrim = tester.widget<ColoredBox>(
    find.ancestor(of: clip, matching: find.byType(ColoredBox)).first,
  );
  expect(scrim.color.a, closeTo(p * .2, .0001));
  final alpha = tester
      .widgetList<Opacity>(
        find.ancestor(of: page, matching: find.byType(Opacity)),
      )
      .fold(1.0, (v, o) => v * o.opacity);
  expect(alpha, closeTo((p / 0.3).clamp(0, 1), 0.0001));
}

Future<void> gesture(WidgetTester tester, String method, [double p = 0]) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.backGesture.name,
    const StandardMethodCodec().encodeMethodCall(
      MethodCall(method, {
        'touchOffset': [5.0, 300.0],
        'progress': p,
        'swipeEdge': 0,
      }),
    ),
    (_) {},
  );
  await tester.pump();
}

void main() {
  test('the frame and fades use the fractions Lean proves', () {
    final lean = File('../proofs/RepsilonProofs/Motion/RowZoom.lean')
        .readAsStringSync();
    expect(
      {
        for (final m in RegExp(
          r'^def (\w+) : Rat := (.+)$',
          multiLine: true,
        ).allMatches(lean))
          m[1]!: leanRatio(m[2]!),
      },
      {
        'fadeEnd': RowZoomRoute.fadeEnd,
        'dim': RowZoomRoute.dim,
        'inset': RowZoomRoute.inset,
        'titleStart': RowZoomRoute.titleStart,
      },
    );
  });

  testWidgets(
    'Back carries the live squat, eases home and resumes the rep on cancel',
    (tester) async {
      await openRow(tester);
      FormView squat() => tester.widget<FormView>(
        find.byWidgetPredicate(
          (w) => w is FormView && w.id == 'squat' && !w.keep,
        ),
      );
      final home = squat().orbit!.yaw;
      final start = figureSeconds('squat');
      await tester.pump(const Duration(milliseconds: 180));
      final opening = figureSeconds('squat');
      expect(opening, greaterThan(start));
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();
      expect(figureSeconds('squat'), closeTo(opening + .22, .001));
      await tester.pump(const Duration(milliseconds: 448));
      final at = figureSeconds('squat');
      final pose = squat().still!;
      final yaw = squat().orbit!.yaw;
      expect(pose, lessThan(.99));
      expect(yaw, isNot(home));
      await gesture(tester, 'startBackGesture');
      await gesture(tester, 'updateBackGestureProgress', .01);
      expect(figureSeconds('squat'), at);
      expect(squat().still, pose);
      expect(squat().orbit!.yaw, yaw);
      await tester.pump(const Duration(milliseconds: 100));
      final k = SpringSimulation(Motion.zoom, 0, 1, 0).x(.1);
      expect(figureSeconds('squat'), at);
      expect(squat().still, closeTo(pose + (1 - pose) * k, .001));
      expect(squat().orbit!.yaw, closeTo(yaw + (home - yaw) * k, .001));
      expect(squat().glow, closeTo(1 - k, .001));
      final returning = squat().still;
      final angle = squat().orbit!.yaw;
      await gesture(tester, 'cancelBackGesture');
      await tester.pump();
      expect(figureSeconds('squat'), at);
      expect(squat().still, returning);
      expect(squat().orbit!.yaw, angle);
      await tester.pump(const Duration(milliseconds: 100));
      expect(figureSeconds('squat'), closeTo(at + .1, .001));
      expect(squat().orbit!.yaw, closeTo(angle + 1.2, .001));
      expect(squat().glow, closeTo(1 - k * (1 - k), .001));
      await tester.pump(const Duration(seconds: 20));
      final beforePop = figureSeconds('squat');
      final spun = squat().orbit!.yaw;
      expect(spun - home, greaterThan(180));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump();
      expect(figureSeconds('squat'), beforePop);
      expect(squat().orbit!.yaw, spun);
      await tester.pump(const Duration(milliseconds: 100));
      expect(figureSeconds('squat'), beforePop);
      expect(squat().orbit!.yaw, closeTo(spun + (home + 360 - spun) * k, .001));
      await settle(tester);
      expect(figureSeconds('squat'), start);
    },
  );

  testWidgets(
    'predictive Back moves the shared figure and frame with the finger, cancels and commits',
    (tester) async {
      final row = await openRow(tester);
      await settle(tester);
      final source = tester.widget<LiftScreen>(page);
      final figure = find.byWidgetPredicate(
        (w) => w is FigureWell && w.id == source.id,
      );
      final end = tester.getRect(figure.first);
      await gesture(tester, 'startBackGesture');
      await gesture(tester, 'updateBackGestureProgress', .25);
      checkFrame(tester, row, .75);
      final flying = figure.evaluate().where(
        (element) => element.findAncestorWidgetOfExactType<Hero>() == null,
      );
      expect(flying, hasLength(1));
      expect(
        (flying.single.renderObject! as RenderBox).size.width,
        closeTo(.75 * end.width + .25 * thumb, .01),
      );
      await gesture(tester, 'cancelBackGesture');
      checkFrame(tester, row, 1);
      await gesture(tester, 'startBackGesture');
      await gesture(tester, 'updateBackGestureProgress', .9);
      checkFrame(tester, row, .1);
      await gesture(tester, 'commitBackGesture');
      checkFrame(tester, row, .1);
      await tester.pump(const Duration(milliseconds: 15));
      checkFrame(tester, row, .05);
      await settle(tester);
      expect(page, findsNothing);
    },
  );

  testWidgets(
    'Back follows a moved row, then uses the centered fallback when it leaves',
    (tester) async {
      final row = await openRow(tester);
      await settle(tester);
      await gesture(tester, 'startBackGesture');
      await gesture(tester, 'updateBackGestureProgress', .2);
      final position = tester
          .state<ScrollableState>(scrollOf(ExercisesScreen))
          .position;
      position.jumpTo(position.pixels + 50);
      await tester.pump();
      await gesture(tester, 'updateBackGestureProgress', .5);
      checkFrame(tester, row.shift(const Offset(0, -50)), .5);
      position.jumpTo(position.pixels + 1200);
      await tester.pump();
      await gesture(tester, 'updateBackGestureProgress', .75);
      checkFrame(tester, const Rect.fromLTWH(27, 60, 306, 680), .25);
      await gesture(tester, 'updateBackGestureProgress', 1);
      await gesture(tester, 'commitBackGesture');
      await settle(tester);
      expect(page, findsNothing);
    },
  );

  testWidgets('Remove animations opens and closes the row at once', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final row = await openRow(tester);
    checkFrame(tester, row, 1);
    await gesture(tester, 'startBackGesture');
    await gesture(tester, 'updateBackGestureProgress', .5);
    checkFrame(tester, row, 1);
    await gesture(tester, 'commitBackGesture');
    await tester.pump();
    await tester.pump();
    expect(page, findsNothing);
  });

  testWidgets(
    'the lift starts on the entire row and returns there on the same spring',
    (tester) async {
      final row = await openRow(tester);
      expect(Motion.zoom.mass, 1);
      expect(Motion.zoom.stiffness, 300);
      expect(Motion.zoom.damping, 2 * math.sqrt(300));
      checkFrame(tester, row, 0);
      final spring = SpringSimulation(Motion.zoom, 0, 1, 0);
      double title() => tester
          .widget<FadeTransition>(
            find
                .descendant(of: page, matching: find.byType(FadeTransition))
                .first,
          )
          .opacity
          .value;
      await tester.pump(const Duration(milliseconds: 40));
      checkFrame(tester, row, spring.x(.04));
      expect(title(), 0);
      await tester.pump(const Duration(milliseconds: 50));
      expect(title(), closeTo((spring.x(.09) - .4) / .3, .001));
      await tester.pump(const Duration(milliseconds: 50));
      checkFrame(tester, row, spring.x(.14));
      await settle(tester);
      checkFrame(tester, row, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      checkFrame(tester, row, 1 - spring.x(.1));
      await settle(tester);
      expect(page, findsNothing);
    },
  );

  testWidgets(
    'the selector rises without ink and a non-row lift slides in from the right',
    (tester) async {
      await launch(tester, weighed());
      await tapText(tester, 'Exercises');
      await tester.tap(find.text('All muscles').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final selector = find.text('Muscle').last;
      final during = tester.getCenter(selector);
      expect(
        find.descendant(
          of: find.byType(Sheet),
          matching: find.bySubtype<InkResponse>(),
        ),
        findsNothing,
      );
      await settle(tester);
      final end = tester.getCenter(selector);
      expect(during.dx, end.dx);
      expect(during.dy, greaterThan(end.dy));
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tapText(tester, 'Account');
      await tester.tap(find.text('Squat').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.getTopLeft(page),
        Offset(360 * (1 - Motion.sheetEase.transform(1 / 3)), 0),
      );
    },
  );
}
