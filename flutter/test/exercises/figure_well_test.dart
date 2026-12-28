import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/ui/icons.dart';

import '../history/fixtures.dart';
import '../stretch_ui/harness.dart' show run;

FormView well(WidgetTester tester) => tester.widget(
  find.descendant(of: find.byType(FigureWell), matching: find.byType(FormView)),
);

Widget squat({bool still = false}) {
  final r = recorder();
  return Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: Live(
        r,
        (s) => LiftScreen(
          state: s,
          id: 'squat',
          now: () => now,
          apply: r.apply,
          onBack: () {},
          onStrength: () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'a row shows its move still, its muscles lit, and kept as an image',
    (tester) async {
      await tester.pumpWidget(
        app(const SizedBox.square(dimension: 56, child: FigureWell('bench'))),
      );
      final f = well(tester);
      expect((f.id, f.still, f.keep), ('bench', 1, true));
      expect(f.focus!(), Worked.of('bench'));
    },
  );

  testWidgets('an exercise with no motion of its own shows a dumbbell', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const SizedBox.square(dimension: 56, child: FigureWell('zz_mine'))),
    );
    expect(find.byType(FormView), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is GlyphIcon && w.glyph == Glyph.dumbbell,
      ),
      findsOneWidget,
    );
  });

  testWidgets("the page plays the rep from the row's still pose, drawing "
      'back as it goes, and rests when the page goes', (tester) async {
    surface(tester, 360, 2400);
    await tester.pumpWidget(app(squat()));
    expect((well(tester).still, well(tester).turning), (1, 0));
    final from = figureSeconds('squat');
    await run(tester, 1000);
    expect(figureSeconds('squat') - from, closeTo(1, 0.01));
    expect(well(tester).still, isNot(1));
    expect(well(tester).turning, greaterThan(0.99));
    expect(well(tester).moving, isTrue);
    await tester.pumpWidget(app(const SizedBox()));
    expect(figureSeconds('squat'), from);
  });

  testWidgets('a page that stops and plays again, or turns to another '
      'exercise, rests the one it leaves', (tester) async {
    Widget well(String id, bool playing) =>
        app(SizedBox(height: 200, child: FigureWell(id, playing: playing)));
    await tester.pumpWidget(well('squat', true));
    final rest = figureSeconds('squat');
    for (final playing in [true, false, true]) {
      await tester.pumpWidget(well('squat', playing));
      await run(tester, 500);
      expect(figureSeconds('squat') > rest, playing);
    }
    await tester.pumpWidget(well('bench', true));
    final from = figureSeconds('bench');
    await run(tester, 500);
    expect(figureSeconds('squat'), rest);
    expect(figureSeconds('bench') - from, closeTo(0.5, 0.01));
  });

  testWidgets('with Remove animations the page stands still, as in its row', (
    tester,
  ) async {
    surface(tester, 360, 2400);
    await tester.pumpWidget(app(squat(still: true)));
    await tester.pumpAndSettle();
    final f = well(tester);
    expect((f.still, f.turning, f.moving), (1, 0, false));
  });

  testWidgets('with Remove animations a playing figure skips its zoom', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: const SizedBox(
              height: 200,
              child: FigureWell('squat', playing: true),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(well(tester).turning, 1);
  });

  testWidgets('tapping the figure opens it in 3D in step with the page, '
      'and Close shuts it', (tester) async {
    surface(tester, 360, 2400);
    await tester.pumpWidget(app(squat()));
    await tester.tap(find.bySemanticsLabel('Show Squat in 3D'));
    await run(tester, 500);
    expect(find.text('Close'), findsOneWidget);
    final big = tester.widget<FormView>(
      find.byWidgetPredicate((w) => w is FormView && w.still == null),
    );
    expect(big.id, 'squat');
    expect(big.time!(), figureSeconds('squat'));
    expect(tester.getSize(find.byWidget(big)).height, 380);
    await tester.tap(find.text('Close'));
    await run(tester, 500);
    expect(find.text('Close'), findsNothing);
  });
}
