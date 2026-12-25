import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motion.dart' as form;
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import 'figure_ready.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xFF000000),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => RepsilonTheme(
    palette: darkLook,
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

Widget following(AppModel model, String id) => host(
  ListenableBuilder(listenable: model, builder: (_, _) => FormToggle(id)),
);

final drawn = find.descendant(
  of: find.byType(FormView),
  matching: find.byType(CustomPaint),
);

form.Motion broken(String id) => throw StateError('$id breaks');

void main() {
  solvedApart();
  tearDown(() => Figure.shape = 'male');

  testWidgets('Show form reads the body from the bundle, solves the move in '
      'the background and draws it; Hide form takes it away', (tester) async {
    await tester.pumpWidget(host(const FormToggle('squat')));
    expect(find.text('Show form'), findsOneWidget);
    expect(find.byType(FormView), findsNothing);

    await tester.tap(find.text('Show form'));
    await tester.pump();
    expect(find.text('Hide form'), findsOneWidget);
    expect(drawn, findsNothing);

    await figureReady(tester, 'squat');
    expect(Figure.loaded('male'), isTrue);
    expect(drawn, findsOneWidget);

    await tester.tap(find.text('Hide form'));
    await tester.pump();
    expect(find.byType(FormView), findsNothing);
    expect(find.text('Show form'), findsOneWidget);
  });

  testWidgets('workout.form-once: open opens it by itself once, when built '
      'open or when open turns true, and tells onOpened once; an exercise '
      'with no motion stays shut', (tester) async {
    var opened = 0;
    Widget toggle(bool open, [String id = 'squat']) =>
        host(FormToggle(id, open: open, onOpened: () => opened++));
    await tester.pumpWidget(toggle(false));
    expect(find.text('Show form'), findsOneWidget);
    await tester.pumpWidget(toggle(true));
    await tester.pump();
    expect(find.text('Hide form'), findsOneWidget);
    expect(opened, 1);
    await tester.pumpWidget(toggle(true));
    await tester.pump();
    expect(opened, 1);

    await tester.pumpWidget(Container());
    await tester.pumpWidget(toggle(true, 'no_such_motion'));
    await tester.pump();
    expect(find.byType(FormView), findsNothing);
    expect(opened, 1);
  });

  testWidgets('the open figure sits in a well as tall as a phone row is '
      'wide, since the figure scales with its shorter side', (tester) async {
    await tester.pumpWidget(
      host(const SizedBox(width: 320, child: FormToggle('squat'))),
    );
    await tester.tap(find.text('Show form'));
    await figureReady(tester, 'squat');
    expect(tester.getSize(find.byType(FormView)), const Size(320, 320));
  });

  testWidgets('a body chosen in Settings dresses the open figure', (
    tester,
  ) async {
    final model = AppModel.memory(Stamp.parse('2030-03-11T06:00:00-08:00'));
    expect(Figure.shape, 'male');
    await tester.pumpWidget(following(model, 'squat'));
    await tester.tap(find.text('Show form'));
    await figureReady(tester, 'squat');

    model.changeSettings((p) {
      p.bodyFemale = true;
      p.bodyBuild = 'normal';
    });
    expect(Figure.shape, 'female-normal');
    await tester.pump();
    await figureReady(tester, 'squat');
    expect(Figure.loaded('female-normal'), isTrue);
    expect(drawn, findsOneWidget);
  });

  testWidgets('the body changing under an open Show form never throws, and '
      'the figure wears the new body once it is read', (tester) async {
    final model = AppModel.memory(Stamp.parse('2030-03-11T06:00:00-08:00'));
    await tester.pumpWidget(host(const FormToggle('squat')));
    await tester.tap(find.text('Show form'));
    await figureReady(tester, 'squat');
    expect(drawn, findsOneWidget);

    model.changeSettings((p) {
      p.bodyFemale = true;
      p.bodyBuild = 'bodybuilder';
    });
    expect(Figure.loaded('female-bodybuilder'), isFalse);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(drawn, findsOneWidget);

    await figureReady(tester, 'squat');
    await tester.pump(const Duration(milliseconds: 16));
    expect(Figure.shape, 'female-bodybuilder');
    expect(Motions.ready('squat'), isNotNull);
    expect(drawn, findsOneWidget);
  });

  testWidgets('a playing figure moved to a move not yet solved plays it '
      'once it is', (tester) async {
    Widget at(String id) => host(SizedBox(height: 200, child: FormView(id)));
    await tester.pumpWidget(at('squat'));
    await figureReady(tester, 'squat');
    await tester.pumpWidget(at('deadlift'));
    await tester.pump();
    await figureReady(tester, 'deadlift');
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a move that fails to solve is reported, draws nothing, and is '
      'asked again on another body', (tester) async {
    final was = Motions.solving;
    Motions.solving = broken;
    addTearDown(() => Motions.solving = was);
    Widget dips() => host(SizedBox(height: 200, child: FormView('dips')));
    await tester.pumpWidget(dips());
    await tester.runAsync(
      () => Motions.solved('dips').then<void>((_) {}, onError: (Object _) {}),
    );
    await tester.pump();
    expect(tester.takeException(), isA<StateError>());
    expect(drawn, findsNothing);
    Motions.solving = was;
    await tester.pumpWidget(dips());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => Motions.solved('ohp'));
    expect(Motions.ready('dips'), isNull);
    expect(drawn, findsNothing);
    await tester.runAsync(() => loadFigure('female'));
    Figure.shape = 'female';
    await tester.pumpWidget(dips());
    await figureReady(tester, 'dips');
    expect(drawn, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a body that cannot be read is reported and draws nothing', (
    tester,
  ) async {
    Figure.shape = 'nobody';
    await tester.pumpWidget(
      host(const SizedBox(height: 200, child: FormView('squat'))),
    );
    await tester.runAsync(
      () => loadFigure('nobody').then<void>((_) {}, onError: (Object _) {}),
    );
    await tester.pump();
    expect(tester.takeException(), isA<FlutterError>());
    expect(drawn, findsNothing);
  });

  testWidgets('a figure draws plain until its focus is weighed in the '
      'background, never on this thread', (tester) async {
    final pigeon = stretchFocus['hips_pigeon']!;
    final focus = Focus(pigeon.reach, pigeon.spots);
    await tester.pumpWidget(
      host(SizedBox(height: 200, child: FormView('squat', focus: () => focus))),
    );
    await figureReady(tester, 'squat');
    expect(drawn, findsOneWidget);
    expect(focus.weighed(Figure.shape), isFalse);
    await tester.runAsync(() => focus.weigh(Figure.shape));
    await tester.pump();
    expect(focus.weighed(Figure.shape), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an exercise with no motion of its own has no toggle', (
    tester,
  ) async {
    await tester.pumpWidget(host(const FormToggle('unknown')));
    expect(find.text('Show form'), findsNothing);
  });
}
