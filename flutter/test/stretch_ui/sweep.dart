import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/player_screen.dart';

import 'harness.dart';

const scales = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0];

/// Each width takes one density at one text size and the other at the next, so
/// every width is laid out at every size and at both densities.
const densities = [2.0, 3.0];

/// Lays the app [build] returns for a text scale out [height] dp tall at every
/// width from 320 to 440 dp at each of [sizes] and density, fails on any
/// overflow, and runs [check] on each. The app is built once per text scale
/// and then only resized, so a width costs a layout and not a build. Widths go
/// up, since a page kept beside the shown one keeps its old width and would
/// count as on screen beside a narrower one. [only] limits the text scales.
/// A resized frame runs to [resized], which is past every overflow report but
/// short of the semantics tree unless [check] reads it.
Future<void> eachFit(
  WidgetTester tester,
  Widget Function(double scale) build,
  FutureOr<void> Function(String at, double width) check, {
  List<double> sizes = scales,
  List<double>? only,
  double Function()? height,
  EnginePhase resized = EnginePhase.paint,
}) async {
  addTearDown(tester.view.reset);
  for (final scale in only ?? sizes) {
    var built = false;
    for (final density in densities) {
      for (var width = 320; width <= 440; width++) {
        if ((width + sizes.indexOf(scale)).isOdd == (density == 2)) continue;
        final at = '$width dp, ${scale}x text, ${density}x density';
        tester.view
          ..devicePixelRatio = density
          ..physicalSize =
              Size(width.toDouble(), height?.call() ?? 800) * density;
        if (built) {
          await tester.pump(null, resized);
        } else {
          await tester.pumpWidget(build(scale));
          built = true;
        }
        expect(tester.takeException(), isNull, reason: at);
        await check(at, width.toDouble());
      }
    }
  }
}

/// Lays [screen] out as [eachFit] does, after [prepare], first 800 dp tall and
/// then tall enough for every row, and fails on any overflow or as
/// [expectWhole] does. Text in [mayCut] is laid out as Kotlin lays it out,
/// and may be cut or broken there too.
Future<void> sweep(
  WidgetTester tester,
  Widget screen, {
  Future<void> Function()? prepare,
  Set<String> mayCut = const {},
  List<double> at = scales,
}) async {
  Widget build(double scale) =>
      app(screen, width: double.infinity, scale: scale);
  var left = 0.0;
  Future<void> grown(String at, double width) async {
    left = await whole(tester, EnginePhase.paint);
    expect(tester.takeException(), isNull, reason: at);
    expectWhole(at, width, mayCut: mayCut);
  }

  var first = true;
  await eachFit(tester, build, (at, width) async {
    if (!first) return;
    first = false;
    await prepare?.call();
    await grown(at, width);
  }, only: at);
  var tall = 800.0;
  await eachFit(
    tester,
    build,
    (at, width) async {
      await grown(at, width);
      // Each run of widths starts short again, and so does the case after a
      // list that grows with the screen.
      tall = left > 0 || width >= 439
          ? 800
          : tester.view.physicalSize.height / tester.view.devicePixelRatio;
    },
    only: at,
    height: () => tall,
  );
}

/// Fails on any text laid out now that is cut short, has a word broken inside
/// itself, or reaches past the edges of a screen [width] dp wide, except text
/// in [mayCut], which may be cut or broken; returns every text it checked.
Set<String> expectWhole(
  String at,
  double width, {
  Set<String> mayCut = const {},
}) {
  final seen = <String>{};
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    if (!p.attached || !p.hasSize) continue;
    final text = p.text.toPlainText();
    seen.add(text);
    final why = '"$text" at $at';
    if (!mayCut.contains(text)) {
      expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
      expect(
        p.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(p.size.width + 0.01),
        reason: 'word broken: $why',
      );
    }
    if (Scrollable.maybeOf(e)?.position.axis == Axis.horizontal) continue;
    final box = MatrixUtils.transformRect(
      p.getTransformTo(null),
      Offset.zero & p.size,
    );
    expect(box.left, greaterThanOrEqualTo(-0.5), reason: 'left: $why');
    expect(box.right, lessThanOrEqualTo(width + 0.5), reason: 'right: $why');
  }
  return seen;
}

Widget player(StretchRoutine routine) => StretchPlayerScreen(
  routine: routine,
  coach: FakeCoach(),
  now: () => now,
  onBack: () {},
  onLeave: (_) {},
);
