import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

void main() {
  final year = fold(demoLog(now, weeks: 52));

  for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0), (440.0, 1.3)]) {
    testWidgets('at $width dp and ${scale * 100}% text, every month label is '
        'whole in the view at every scroll offset, one column at a time', (
      tester,
    ) async {
      await pumpWhole(
        tester,
        home(year, palette: Palettes.darkBlue, width: width, scale: scale),
        width,
      );
      final labels = find.descendant(
        of: find.byType(YearChart),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MonthLabels,
        ),
      );
      final scroll = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(YearChart),
          matching: find.byType(Scrollable),
        ),
      );
      final painter =
          tester.widget<CustomPaint>(labels).painter! as MonthLabels;
      final view = scroll.position.viewportDimension;
      expect(tester.getSize(labels).width, view);
      final last = scroll.position.maxScrollExtent;
      expect(last, greaterThan(0));
      var steps = 0;
      for (var at = 0.0; ; at = (at + painter.pitch).clamp(0, last)) {
        scroll.position.jumpTo(at);
        await tester.pump();
        final placed = painter.place(tester.getSize(labels));
        expect(placed, isNotEmpty, reason: '$at');
        for (final (i, l) in placed.indexed) {
          expect(l.x, greaterThanOrEqualTo(0), reason: '${l.text} at $at');
          expect(
            l.x + l.width,
            lessThanOrEqualTo(view + 1e-9),
            reason: '${l.text} at $at',
          );
          if (i > 0) {
            final p = placed[i - 1];
            expect(p.x + p.width, lessThan(l.x), reason: '${l.text} at $at');
          }
          expect(monthAbbr, contains(l.text));
        }
        steps++;
        if (at == last) break;
      }
      expect(steps, greaterThan(yearWeeks ~/ 2));
    });
  }

  testWidgets('the month at the view\'s left edge keeps its label while it '
      'shows', (tester) async {
    await pumpWhole(tester, home(year, width: 360), 360);
    final labels = find.descendant(
      of: find.byType(YearChart),
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is MonthLabels,
      ),
    );
    final painter = tester.widget<CustomPaint>(labels).painter! as MonthLabels;
    final placed = painter.place(tester.getSize(labels));
    expect(placed.first.x, 0);
    expect(placed.last.text, 'MAR');
  });
}
