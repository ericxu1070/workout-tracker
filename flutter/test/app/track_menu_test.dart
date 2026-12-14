import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/track_menu.dart';
import 'package:repsilon/exercises/weigh_in.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show pillRect, pillText, trackCenter, weighed;

const labels = ['Start workout', 'Log weight', 'Log food'];

final _lines = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is TrackLines,
);

TrackLines lines(WidgetTester tester) =>
    tester.widget<CustomPaint>(_lines).painter! as TrackLines;

TrackMotion motion(WidgetTester tester) => lines(tester).motion;

Future<void> tapTrack(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Track').last);
  await tester.pump();
}

/// How opaque [label]'s pill and its label are drawn.
double shownOf(WidgetTester tester, String label) => tester
    .widgetList<Opacity>(
      find.ancestor(of: pillText(label), matching: find.byType(Opacity)),
    )
    .fold(1.0, (a, o) => a * o.opacity);

Rect barRect(WidgetTester tester) => tester.getRect(find.byType(TabBar));

/// The menu's rest layout: each pill's rect, read with the menu settled.
Map<String, Rect> layout(WidgetTester tester) => {
  for (final l in labels) l: pillRect(tester, l),
};

/// Whether [label] breaks its lines only at spaces.
bool wrapsAtWords(WidgetTester tester, String label) {
  final p = tester.renderObject<RenderParagraph>(pillText(label));
  final lines = p.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  for (final box in lines) {
    final start = p
        .getPositionForOffset(
          Offset(box.left + 0.5, (box.top + box.bottom) / 2),
        )
        .offset;
    if (start > 0 && label[start - 1] != ' ') return false;
  }
  return true;
}

/// Every pill sits on screen clear of the others, the bar and every line but
/// its own end, and wraps only between words.
void expectClear(WidgetTester tester, String at) {
  final screen =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  final bar = barRect(tester);
  final rects = [for (final l in labels) pillRect(tester, l)];
  final metrics = [
    for (final p in lines(tester).paths) p.computeMetrics().first,
  ];
  for (final (i, r) in rects.indexed) {
    final why = '${labels[i]} at $at';
    expect(
      screen.contains(r.topLeft) && screen.contains(r.bottomRight),
      isTrue,
      reason: why,
    );
    expect(r.overlaps(bar), isFalse, reason: why);
    expect(wrapsAtWords(tester, labels[i]), isTrue, reason: why);
    for (final (j, o) in rects.indexed) {
      if (j > i) {
        expect(r.overlaps(o), isFalse, reason: '$why and ${labels[j]}');
      }
    }
    final inside = [
      for (final (k, m) in metrics.indexed)
        for (
          var d = 0.0;
          d < (k == i + 1 ? m.length - Space.xs : m.length);
          d += 2
        )
          if (r.deflate(1).contains(m.getTangentForOffset(d)!.position))
            'line $k at $d',
    ];
    expect(inside, isEmpty, reason: why);
  }
}

void main() {
  testWidgets('Track on a tap: the stem, then each line draws and its pill '
      'unfolds from its end, Log food first', (tester) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    await tester.pump(const Duration(milliseconds: 200));
    final m = motion(tester);
    expect(m.stem, 1);
    expect(m.node, greaterThan(0));
    expect(m.line(2), inExclusiveRange(0, 1));
    expect([m.line(0), m.line(1)], [0, 0]);
    expect([for (var i = 0; i < 3; i++) m.pill(i)], [0, 0, 0]);
    for (final l in labels) {
      expect(shownOf(tester, l), 0, reason: l);
    }

    await tester.pump(const Duration(milliseconds: 150));
    expect(m.pill(2), greaterThan(0));
    expect(m.pill(1), 0);
    final food = pillRect(tester, 'Log food');

    await tester.pump(const Duration(milliseconds: 450));
    for (var i = 0; i < 3; i++) {
      expect([m.line(i), m.pill(i), m.grow(i)], [1, 1, 1], reason: labels[i]);
      expect(shownOf(tester, labels[i]), 1, reason: labels[i]);
    }
    final rest = layout(tester);
    expect(food.width, lessThan(rest['Log food']!.width));
    expect(
      food.bottomCenter.dy,
      closeTo(rest['Log food']!.bottomCenter.dy, 0.01),
    );
    await settle(tester);
    expect(layout(tester), rest);
  });

  testWidgets('Track on a hold: every line draws at once in a quick bloom', (
    tester,
  ) async {
    await launch(tester, weighed());
    final g = await tester.startGesture(trackCenter(tester));
    await tester.pump(Motion.longPress);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final m = motion(tester);
    expect(m.held, isTrue);
    expect(m.stem, inExclusiveRange(0, 1));
    for (var i = 0; i < 3; i++) {
      expect(m.line(i), inExclusiveRange(0, 1), reason: labels[i]);
    }
    expect(m.pill(2), greaterThan(0));
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 3; i++) {
      expect([m.line(i), m.pill(i)], [1, 1], reason: labels[i]);
    }
    await g.up();
    await settle(tester);
  });

  testWidgets('Track: a finger dragged onto Log weight swells it and '
      'thickens its line, and lifting there opens Body weight', (tester) async {
    await launch(tester, weighed());
    final g = await tester.startGesture(trackCenter(tester));
    await tester.pump(Motion.longPress);
    await tester.pump(const Duration(milliseconds: 600));
    final rest = pillRect(tester, 'Log weight');
    expect(lines(tester).width(1), 2);
    await g.moveTo(tester.getCenter(find.text('Log weight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final swollen = pillRect(tester, 'Log weight');
    expect(swollen.width / rest.width, closeTo(1.08, 0.001));
    expect(lines(tester).width(1), 3);
    expect(lines(tester).width(2), 2);
    await g.moveTo(const Offset(180, 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(pillRect(tester, 'Log weight'), rest);
    expect(lines(tester).width(1), 2);
    await g.moveTo(tester.getCenter(find.text('Log weight')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await settle(tester);
    expect(find.byType(WeighInNumber).hitTestable(), findsOneWidget);
    expect(_lines, findsNothing);
  });

  testWidgets('Track: lifting a held finger outside closes the menu in 180 ms '
      'with nothing left', (tester) async {
    await launch(tester, weighed());
    final g = await tester.startGesture(trackCenter(tester));
    await tester.pump(Motion.longPress);
    await tester.pump(const Duration(milliseconds: 600));
    await g.moveTo(const Offset(40, 200));
    await tester.pump();
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final m = motion(tester);
    expect(m.scrim, inExclusiveRange(0, 1));
    expect(m.pill(0), inExclusiveRange(0, 1));
    expect(m.pill(0), m.pill(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_lines, findsNothing);
    expect(find.text('Log food'), findsNothing);
  });

  testWidgets('Track with Remove animations: the final layout on the first '
      'frame, gone on the next', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await launch(tester, weighed());
    await tapTrack(tester);
    final first = layout(tester);
    final m = motion(tester);
    expect([m.scrim, m.stem, m.node], [1, 1, 1]);
    for (var i = 0; i < 3; i++) {
      expect([m.line(i), m.pill(i), m.grow(i)], [1, 1, 1], reason: labels[i]);
    }
    await settle(tester);
    expect(layout(tester), first);
    await tester.tapAt(const Offset(180, 200));
    await tester.pump();
    expect(_lines, findsNothing);
    expect(find.text('Log food'), findsNothing);
  });

  testWidgets('Track: the pills stay clear of each other, the lines and the '
      'bar, wrapping only between words, from 320 to 440 dp at six text '
      'sizes and two densities', (tester) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    await settle(tester);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final text in [1.0, 1.15, 1.3, 1.5, 1.8, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      for (final dpr in [2.0, 3.0]) {
        for (var w = 320; w <= 440; w += 2) {
          tester.view
            ..devicePixelRatio = dpr
            ..physicalSize = Size(w * dpr, 800 * dpr);
          await tester.pump();
          expectClear(tester, '$w dp, ${text}x, ${dpr}x');
        }
      }
    }
  });

  testWidgets('Track at 360 dp: the node 26 dp over the button, Log food '
      'and Log weight 84 dp either side, Start workout straight above', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapTrack(tester);
    await settle(tester);
    final button = tester.getRect(find.bySemanticsLabel('Track').last);
    final paths = lines(tester).paths;
    final stem = paths[0].computeMetrics().first;
    expect(stem.length, 26);
    final node = stem.getTangentForOffset(stem.length)!;
    expect(node.position.dy, closeTo(button.center.dy - 32 - 26, 0.01));
    final r = layout(tester);
    expect(r['Log food']!.center.dx, closeTo(180 - 84, 0.01));
    expect(r['Log weight']!.center.dx, closeTo(180 + 84, 0.01));
    expect(r['Start workout']!.center.dx, 180);
    expect(r['Start workout']!.height, 54);
    expect(r['Log food']!.height, 48);
    expect(r['Log food']!.top - r['Start workout']!.top, 262 - 178);
    expect(node.position.dy - r['Log food']!.bottom, 26);
  });
}
