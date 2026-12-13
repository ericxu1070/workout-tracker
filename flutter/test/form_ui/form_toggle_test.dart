import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xFF000000),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => RepsilonTheme(
    palette: Palettes.darkBlue,
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

Widget following(AppModel model, String id) => host(
  ListenableBuilder(listenable: model, builder: (_, _) => FormToggle(id)),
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

  testWidgets('a body chosen in Settings dresses the open figure', (
    tester,
  ) async {
    final model = AppModel.memory(Stamp.parse('2030-03-11T06:00:00-08:00'));
    expect(Figure.shape, 'male');
    await tester.pumpWidget(following(model, 'squat'));
    await tester.tap(find.text('Show form'));
    await tester.runAsync(loadFigure);
    await tester.pump();

    model.changeSettings((p) {
      p.bodyFemale = true;
      p.bodyBuild = 'normal';
    });
    expect(Figure.shape, 'female-normal');
    await tester.pump();
    await tester.runAsync(loadFigure);
    await tester.pump();
    expect(Figure.loaded('female-normal'), isTrue);
    expect(
      find.descendant(
        of: find.byType(FormView),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });

  testWidgets('an exercise with no motion of its own has no toggle', (
    tester,
  ) async {
    await tester.pumpWidget(host(const FormToggle('unknown')));
    expect(find.text('Show form'), findsNothing);
  });
}
