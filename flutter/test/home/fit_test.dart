import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/workout_bar.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'harness.dart';

const scales = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0];

/// Each width takes one density at one text size and the other at the next, so
/// every width is laid out at every size and at both densities.
const densities = [2.0, 3.0];

/// Lays Home out at every width from 320 to 440 dp at each text scale and
/// density, and fails on any overflow, any text cut short by its line limit,
/// any word broken inside itself, or any text past the screen's edges.
Future<void> sweep(
  WidgetTester tester,
  AppState state,
  MuscleView view, {
  Widget? left,
}) async {
  addTearDown(tester.view.reset);
  for (final density in densities) {
    for (var width = 320; width <= 440; width++) {
      for (final scale in scales) {
        if ((width + scales.indexOf(scale)).isOdd == (density == 2)) continue;
        final at = '$width dp, ${scale}x text, ${density}x density';
        tester.view
          ..devicePixelRatio = density
          ..physicalSize = Size(width * density, 800 * density);
        await tester.pumpWidget(
          home(
            state,
            width: width.toDouble(),
            scale: scale,
            view: view,
            workoutLeft: left,
          ),
        );
        expect(tester.takeException(), isNull, reason: at);
        for (final e in find.byType(RichText).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          final text = p.text.toPlainText();
          final why = '"$text" at $at';
          expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
          expect(
            p.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(p.size.width + 0.5),
            reason: 'word broken: $why',
          );
          final box = MatrixUtils.transformRect(
            p.getTransformTo(null),
            Offset.zero & p.size,
          );
          expect(box.left, greaterThanOrEqualTo(-0.5), reason: 'left: $why');
          expect(
            box.right,
            lessThanOrEqualTo(width + 0.5),
            reason: 'right: $why',
          );
        }
      }
    }
  }
}

AppState after(AppState s, List<Event> events, Stamp at) =>
    events.fold(s, (s, e) => s.apply(Entry(0, at, e)));

void main() {
  final done = fold(demoLog(now, trainedToday: true));
  final empty = AppState();
  for (final view in MuscleView.values) {
    testWidgets(
      'the demo with ${view.label} fits every width and text size',
      (tester) => sweep(tester, demo, view),
    );
  }
  testWidgets(
    'Done for today fits every width and text size',
    (tester) => sweep(tester, done, MuscleView.sets),
  );
  testWidgets(
    'an empty log fits every width and text size',
    (tester) => sweep(tester, empty, MuscleView.untrained),
  );
  testWidgets('an open workout with a rest running fits every width and text '
      'size', (tester) async {
    final start = now.plusSeconds(-3 * 3600);
    var open = demo;
    for (var m = Commands.missingWeight(open); m != null;) {
      open = after(open, Commands.startingWeight(open, m, 60), start);
      m = Commands.missingWeight(open);
    }
    open = after(open, Commands.start(open, start), start);
    final prefs = Prefs(MemoryStore())
      ..restEndMillis = (now.epochSecond + 3599) * 1000
      ..restTotalSec = 3600;
    await sweep(
      tester,
      open,
      MuscleView.sets,
      left: WorkoutLeft(state: open, prefs: prefs, now: () => now),
    );
    expect(find.text('Rest 59:59'), findsOneWidget);
  });
}
