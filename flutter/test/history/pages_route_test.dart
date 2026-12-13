import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/exercises/body_weight_screen.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/exercises/strength_page.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show FakeCoach;
import 'fixtures.dart';

/// [go] pushed from a button, in the app's own MaterialApp frame, with
/// Remove animations on so a lift's figure stands still and a settle ends.
Future<AppModel> launch(
  WidgetTester tester,
  void Function(Pages pages, BuildContext context) go,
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
        palette: Palettes.darkBlue,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: Palettes.darkBlue.fg),
          child: child!,
        ),
      ),
      home: Builder(
        builder: (context) => Center(
          child: GestureDetector(
            onTap: () => go(pages, context),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return model;
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Pages.history opens a workout, and back', (tester) async {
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

  testWidgets('Pages.exercises opens a lift and Body weight, and back', (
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
    await back(tester);
    expect(find.byType(ExercisesScreen), findsNothing);
  });

  testWidgets(
    'Pages.exercises opens Strength, whose lift opens on Percentile',
    (tester) async {
      final model = await launch(
        tester,
        (pages, context) => pages.exercises(context),
      );
      await tester.tap(find.text('Strength').first);
      await tester.pumpAndSettle();
      expect(find.byType(StrengthPage), findsOneWidget);
      final year = model.prefs.birthYear;
      await tester.tap(find.bySemanticsLabel('Earlier birth year').first);
      await tester.pumpAndSettle();
      expect(model.prefs.birthYear, isNot(year));
      await tester.tap(find.text('Squat').last);
      await tester.pumpAndSettle();
      expect(find.byType(LiftScreen), findsOneWidget);
      expect(find.textContaining('percentile').hitTestable(), findsWidgets);
      await back(tester);
      await back(tester);
      expect(find.byType(StrengthPage), findsNothing);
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
    await tester.drag(list.first, const Offset(0, -600));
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
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(offset(), 0);
  });
}
