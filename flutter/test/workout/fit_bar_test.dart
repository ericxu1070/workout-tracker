import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';

import 'flow_test.dart' show mixed;
import 'harness.dart';

/// Short screens, a keyboard and landscape: the heights the sweep in
/// fit_test.dart, 800 dp high, leaves out.
const screens = [
  (320.0, 568.0, 0.0),
  (320.0, 568.0, 260.0),
  (360.0, 640.0, 0.0),
  (390.0, 800.0, 320.0),
  (440.0, 914.0, 0.0),
  (480.0, 320.0, 0.0),
  (568.0, 320.0, 0.0),
  (667.0, 375.0, 0.0),
  (844.0, 390.0, 200.0),
  (914.0, 411.0, 0.0),
];

void main() {
  for (final (i, kind) in [
    'barbell',
    'one-sided',
    'hold',
    'one-sided hold',
  ].indexed) {
    testWidgets('the next-set bar fits short screens: $kind', (t) async {
      addTearDown(t.view.reset);
      final h = i == 0 ? gzclp() : mixed();
      h.seed(Commands.start(h.state, h.clock));
      for (final ex in h.state.sessionExercises().take(i)) {
        for (var n = 1; n <= ex.scheme.sets; n++) {
          h.seed(
            Commands.logSet(
              h.state,
              ex,
              n,
              ex.scheme.reps,
              ex.weight ?? 0,
              h.clock,
              h.restTargets,
            ),
          );
        }
      }
      for (final resting in [false, true]) {
        h.prefs
          ..restEndMillis = resting ? (h.clock.epochSecond + 100) * 1000 : 0
          ..restTotalSec = 180;
        for (final (w, height, keyboard) in screens) {
          for (final scale in [1.0, 1.3, 1.5, 2.0]) {
            final at = '$w x $height, keyboard $keyboard, text $scale';
            t.view
              ..devicePixelRatio = 2
              ..physicalSize = Size(w * 2, height * 2)
              ..viewInsets = FakeViewPadding(bottom: keyboard * 2);
            await t.pumpWidget(flow(h, width: w, scale: scale));
            await t.pump();
            expect(t.takeException(), isNull, reason: at);
            final bar = find.byType(BottomBar);
            expect(t.getRect(bar).top, greaterThanOrEqualTo(0), reason: at);
            final read = [
              for (final n in t.semantics.simulatedAccessibilityTraversal())
                if (n.label.startsWith(RegExp(r'Next, |Log$|Log set \d+ of')))
                  n.label.split(' ').last,
            ];
            expect(read.first, 'weight', reason: 'read $read at $at');
            expect(
              read.indexWhere((l) => l == 'RPE'),
              anyOf(-1, read.length - 2),
              reason: 'read $read at $at',
            );
            expect(
              read.last,
              matches(RegExp(r'^(Log|\d+)$')),
              reason: 'read $read at $at',
            );
            for (final e
                in find
                    .descendant(of: bar, matching: find.byType(RichText))
                    .evaluate()) {
              final p = e.renderObject! as RenderParagraph;
              final why = '"${p.text.toPlainText()}" at $at';
              expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
              final box = MatrixUtils.transformRect(
                p.getTransformTo(null),
                Offset.zero & p.size,
              );
              expect(box.left, greaterThanOrEqualTo(-0.5), reason: why);
              expect(box.right, lessThanOrEqualTo(w + 0.5), reason: why);
            }
          }
        }
      }
      await close(t);
    });
  }
}
