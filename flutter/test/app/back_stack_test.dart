import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/settings_ui/program_builder.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';

import '../onboarding/harness.dart';
import 'keyboard_test.dart' show exercises, typeInSearch;
import 'shell_test.dart' show back, nav, offset, scrollOf;

void main() {
  testWidgets('nav.back-stack: two pushes over Exercises and Back twice '
      'return to the same filter, search and scroll (ADR 86)', (tester) async {
    await exercises(tester);
    await tester.tap(find.bySemanticsLabel('Muscle: All muscles').last);
    await settle(tester);
    await tapText(tester, 'Quads');
    await typeInSearch(tester, 'squat');
    await settle(tester);
    await tester.drag(scrollOf(ExercisesScreen), const Offset(0, -200));
    await settle(tester);
    await tapText(tester, 'Squat');
    await back(tester);
    final at = offset(tester, ExercisesScreen);
    expect(at, greaterThan(0));

    await tapText(tester, 'Squat');
    expect(find.byType(LiftScreen), findsOneWidget);
    await tapText(tester, 'Percentile');
    await tester.tap(find.text('Strength').hitTestable().last);
    await settle(tester);
    expect(find.byType(StrengthScreen), findsOneWidget);

    await back(tester);
    expect(find.byType(LiftScreen).hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    expect(nav(tester).canPop(), isFalse);
    expect(offset(tester, ExercisesScreen), at);
    expect(find.bySemanticsLabel('Muscle: Quads'), findsWidgets);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .controller
          .text,
      'squat',
    );
  });

  testWidgets('with no program yet, Add to program builds one', (tester) async {
    await exercises(tester);
    await typeInSearch(tester, 'squat');
    await tapText(tester, 'Squat');
    await settle(tester);
    await tapText(tester, 'Add to program');
    await settle(tester);
    await tapText(tester, 'New program');
    await settle(tester);
    expect(find.byType(ProgramBuilder), findsOneWidget);
  });
}
