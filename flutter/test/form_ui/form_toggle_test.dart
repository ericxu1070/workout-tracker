import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/ui/theme.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xFF000000),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => RepsilonTheme(
    palette: Palettes.darkBlue,
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

void main() {
  testWidgets('Show form reads the body from the bundle and draws it; Hide '
      'form takes it away', (tester) async {
    await tester.pumpWidget(host(const FormToggle('squat')));
    expect(find.text('Show form'), findsOneWidget);
    expect(find.byType(FormView), findsNothing);

    await tester.tap(find.text('Show form'));
    await tester.pump();
    expect(find.text('Hide form'), findsOneWidget);
    final drawn = find.descendant(
      of: find.byType(FormView),
      matching: find.byType(CustomPaint),
    );

    await tester.runAsync(loadFigure);
    await tester.pump();
    expect(Figure.loaded('male'), isTrue);
    expect(drawn, findsOneWidget);

    await tester.tap(find.text('Hide form'));
    await tester.pump();
    expect(find.byType(FormView), findsNothing);
    expect(find.text('Show form'), findsOneWidget);
  });

  testWidgets('an exercise with no motion of its own has no toggle', (
    tester,
  ) async {
    await tester.pumpWidget(host(const FormToggle('unknown')));
    expect(find.text('Show form'), findsNothing);
  });
}
