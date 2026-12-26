import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/pick_time.dart';

import '../stretch_ui/sweep.dart' show expectWhole;
import 'harness.dart';

const scales = [1.0, 1.15, 1.3, 1.5, 1.8, 2.0, 3.1];

void main() {
  testWidgets('the time sheet fits every width and text size', (tester) async {
    addTearDown(tester.view.reset);
    final h = gzclp();
    for (final density in [2.0, 3.0]) {
      for (var width = 320; width <= 440; width++) {
        for (final scale in scales) {
          if ((width + scales.indexOf(scale)).isOdd == (density == 2)) continue;
          final at = '$width dp, ${scale}x text, ${density}x density';
          tester.view
            ..devicePixelRatio = density
            ..physicalSize = Size(width * density, 800 * density);
          await tester.pumpWidget(
            KeyedSubtree(
              key: ValueKey((width, scale)),
              child: page(
                h,
                (context) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => pickTime(context, (hour: 12, minute: 59)),
                  child: const SizedBox.expand(),
                ),
                width: width.toDouble(),
                scale: scale,
              ),
            ),
          );
          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: at);
          expect(find.text('59'), findsOneWidget, reason: at);
          expectWhole(at, width.toDouble());
        }
      }
    }
  });
}
