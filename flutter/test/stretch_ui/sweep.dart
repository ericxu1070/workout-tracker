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

/// Lays [screen] out at every width from 320 to 440 dp at each of [at] text
/// scales and density, after [prepare], and fails on any overflow or as
/// [expectWhole] does. Text in [mayCut] is laid out as Kotlin lays it out,
/// and may be cut or broken there too.
Future<void> sweep(
  WidgetTester tester,
  Widget screen, {
  Future<void> Function()? prepare,
  Set<String> mayCut = const {},
  List<double> at = scales,
}) async {
  addTearDown(tester.view.reset);
  var first = true;
  for (final density in densities) {
    for (var width = 320; width <= 440; width++) {
      for (final scale in at) {
        if ((width + scales.indexOf(scale)).isOdd == (density == 2)) continue;
        final at = '$width dp, ${scale}x text, ${density}x density';
        tester.view
          ..devicePixelRatio = density
          ..physicalSize = Size(width * density, 800 * density);
        await tester.pumpWidget(
          app(screen, width: width.toDouble(), scale: scale),
        );
        if (first) {
          first = false;
          await prepare?.call();
        }
        await whole(tester);
        expect(tester.takeException(), isNull, reason: at);
        expectWhole(at, width.toDouble(), mayCut: mayCut);
      }
    }
  }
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
