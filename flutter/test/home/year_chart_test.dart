import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';
import 'year_log.dart';

void main() {
  final year = fold(demoLog(now, weeks: 52));
  final varied = fold(yearLog(now));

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
      expect(scroll.position.pixels, 0);
      expect(scroll.widget.axisDirection, AxisDirection.left);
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

  Finder inChart(Finder f) =>
      find.descendant(of: find.byType(YearChart), matching: f);
  FinderBase<SemanticsNode> said(Pattern label) =>
      find.semantics.byLabel(label);

  testWidgets('the switch shades the year by each view\'s minutes and says '
      'each day\'s, with no cell for the days ahead', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpWhole(tester, home(demo), 360);
    expect(said('Past year: 11\u00a0days with a workout'), findsOne);
    for (final v in ['Lifting workouts', 'Cardio', 'All activity']) {
      expect(said(v), findsOne, reason: v);
    }
    expect(said('Monday 11 March, 34\u00a0minutes of lifting'), findsOne);
    expect(said('Tuesday 12 March, no lifting'), findsOne);
    await tester.tap(inChart(find.text('Stretch')).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(said('Past year: 7\u00a0days with stretching'), findsOne);
    expect(said('Tuesday 12 March, 10\u00a0minutes of stretching'), findsOne);
    expect(said('Thursday 14 March, today, no stretching'), findsOne);
    expect(said(RegExp('^Friday 15 March')), findsNothing);
    await tester.tap(inChart(find.text('Cardio')).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(said('Past year: 3\u00a0days with cardio'), findsOne);
    expect(said('Saturday 9 March, 30\u00a0minutes of cardio'), findsOne);
    await tester.tap(inChart(find.text('All')).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(said('Past year: 21\u00a0days with activity'), findsOne);
    expect(
      said('Less to More: under 15\u00a0minutes to 90\u00a0minutes or more'),
      findsOne,
    );
    semantics.dispose();
  });

  testWidgets('the switch keeps its view when the log changes and while Home '
      'is hidden, and opens on the view it is given', (tester) async {
    final semantics = tester.ensureSemantics();
    Widget shell(AppState state, {bool hidden = false}) =>
        Offstage(offstage: hidden, child: home(state));
    await pumpWhole(tester, shell(demo), 360);
    await tester.tap(inChart(find.text('Cardio')).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.pumpWidget(shell(year));
    await tester.pumpAndSettle();
    expect(said(RegExp(r'^Past year: .* with cardio$')), findsOne);
    await tester.pumpWidget(shell(year, hidden: true));
    await tester.pumpWidget(shell(year));
    await tester.pumpAndSettle();
    expect(said(RegExp(r'^Past year: .* with cardio$')), findsOne);
    await pumpWhole(tester, home(demo, year: YearView.stretching), 360);
    expect(said('Past year: 7\u00a0days with stretching'), findsOne);
    semantics.dispose();
  });

  testWidgets('a sideways swipe on the chart scrolls the year and keeps the '
      'view', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpWhole(tester, home(varied, year: YearView.stretching), 360);
    final scroll = tester.state<ScrollableState>(
      inChart(find.byType(Scrollable)),
    );
    expect(scroll.position.pixels, 0);
    for (final dx in [300.0, -150.0]) {
      final before = scroll.position.pixels;
      await tester.fling(
        inChart(find.byType(SingleChildScrollView)),
        Offset(dx, 0),
        800,
      );
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, isNot(before), reason: '$dx');
      expect(said(RegExp(r'^Past year: .* with stretching$')), findsOne);
    }
    semantics.dispose();
  });
}
