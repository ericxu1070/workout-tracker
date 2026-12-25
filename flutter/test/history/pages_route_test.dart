import 'package:flutter_test/flutter_test.dart';

import '../number_input.dart';

import 'package:material_ui/material_ui.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/exercises/body_weight_screen.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../stretch_ui/harness.dart' show FakeCoach;
import 'fixtures.dart';

/// The tab [screen] in the app's own MaterialApp frame, with Remove
/// animations on so a lift's figure stands still and a settle ends.
Future<AppModel> launch(
  WidgetTester tester,
  Widget Function(Pages pages, BuildContext context) screen,
) async {
  surface(tester, 360, 2400);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final model = AppModel.memory(now, demoLog(now));
  final pages = Pages(model, (_) => FakeCoach());
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => RepsilonTheme(
        palette: darkLook,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: darkLook.fg),
          child: child!,
        ),
      ),
      home: Builder(builder: (context) => screen(pages, context)),
    ),
  );
  await tester.pumpAndSettle();
  return model;
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the Progress tab opens a workout, and back', (tester) async {
    final model = await launch(
      tester,
      (pages, context) => pages.history(context, FakePick(null).call),
    );
    expect(find.byType(HistoryScreen), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('All').first));
    await tester.pumpAndSettle();
    final newest = model.state.sessions.last;
    await tester.tap(find.text(newest.title).first);
    await tester.pumpAndSettle();
    expect(find.byType(SessionScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(SessionScreen), findsNothing);
    expect(find.byType(HistoryScreen), findsOneWidget);
  });

  testWidgets('the Exercises tab opens a lift and Body weight, and back', (
    tester,
  ) async {
    await launch(tester, (pages, context) => pages.exercises(context));
    expect(find.byType(ExercisesScreen), findsOneWidget);
    await tester.tap(find.text('Squat').first);
    await tester.pumpAndSettle();
    expect(find.byType(LiftScreen), findsOneWidget);
    await back(tester);
    await tester.tap(find.text('Body weight'));
    await tester.pumpAndSettle();
    expect(find.byType(BodyWeightScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(BodyWeightScreen), findsNothing);
    expect(find.byType(ExercisesScreen), findsOneWidget);
  });

  testWidgets(
    'the Exercises tab opens Strength, whose lift opens on Percentile',
    (tester) async {
      final model = await launch(
        tester,
        (pages, context) => pages.exercises(context),
      );
      await tester.tap(find.text('Strength').first);
      await tester.pumpAndSettle();
      expect(find.byType(StrengthScreen), findsOneWidget);
      final year = model.prefs.birthYear;
      await turnNumber(tester, 'Birth year', -1);
      await tester.pumpAndSettle();
      expect(model.prefs.birthYear, isNot(year));
      await tester.tap(find.text('Squat').last);
      await tester.pumpAndSettle();
      expect(find.byType(LiftScreen), findsOneWidget);
      expect(find.textContaining('percentile').hitTestable(), findsWidgets);
      await back(tester);
      await back(tester);
      expect(find.byType(StrengthScreen), findsNothing);
      expect(find.byType(ExercisesScreen), findsOneWidget);
    },
  );

  testWidgets('shell.back-keeps-place: a page keeps its scroll under a pushed '
      'one, and starts fresh once popped', (tester) async {
    await launch(tester, (pages, context) => pages.exercises(context));
    surface(tester, 360, 640);
    await tester.pumpAndSettle();
    final list = find.descendant(
      of: find.byType(ExercisesScreen),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    double offset() =>
        tester.state<ScrollableState>(list.first).position.pixels;
    await tester.drag(list.first, const Offset(0, -80));
    await tester.pumpAndSettle();
    final row = find
        .descendant(
          of: find.byType(ExercisesScreen),
          matching: find.text('Squat'),
        )
        .hitTestable();
    final at = offset();
    expect(at, greaterThan(0));
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    expect(find.byType(LiftScreen), findsOneWidget);
    await back(tester);
    expect(offset(), at);

    final strength = find.descendant(
      of: find.byType(StrengthScreen),
      matching: find.byType(Scrollable),
    );
    double strengthOffset() =>
        tester.state<ScrollableState>(strength.first).position.pixels;
    await tester.scrollUntilVisible(
      find.text('Strength'),
      200,
      scrollable: list.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Strength').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.drag(strength.first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(strengthOffset(), greaterThan(0));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Strength').hitTestable().first);
    await tester.pumpAndSettle();
    expect(strengthOffset(), 0);
  });
}
