import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import '../stretch_ui/sweep.dart' show eachFit;
import 'harness.dart';

/// Lays Home out at every width from 320 to 440 dp at each text scale and
/// density, and fails on any overflow, any text cut short by its line limit,
/// any word broken inside itself, or any text past the screen's edges.
Future<void> sweep(WidgetTester tester, AppState state, MuscleView view) async {
  await eachFit(
    tester,
    (scale) => home(state, width: double.infinity, scale: scale, view: view),
    (at, width) {
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final text = p.text.toPlainText();
        final why = '"$text" at $at';
        expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
        expect(
          p.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.01),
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
    },
  );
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
  testWidgets('an open workout fits every width and text '
      'size', (tester) async {
    final start = now.plusSeconds(-3 * 3600);
    var open = demo;
    for (var m = Commands.missingWeight(open); m != null;) {
      open = after(open, Commands.startingWeight(open, m, 60), start);
      m = Commands.missingWeight(open);
    }
    open = after(open, Commands.start(open, start), start);
    await sweep(tester, open, MuscleView.sets);
    expect(find.text('Resume workout'), findsOneWidget);
  });
}
