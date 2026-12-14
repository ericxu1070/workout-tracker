import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/lifting.dart';
import 'package:repsilon/workout/session.dart';
import 'package:repsilon/workout/top_sets.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show nav, weighed;

/// Taps the page's own Back and checks it leaves [page] for Home.
Future<void> backFrom(WidgetTester tester, Type page) async {
  expect(find.byType(page), findsOneWidget);
  final back = find.descendant(
    of: find.byType(page),
    matching: find.bySemanticsLabel('Back'),
  );
  expect(back.hitTestable(), findsOneWidget, reason: '$page has Back');
  await tester.tap(back.hitTestable());
  await settle(tester);
  expect(find.byType(page), findsNothing);
  expect(nav(tester).canPop(), isFalse);
}

void main() {
  testWidgets('W1: Stretching, Cardio and live cardio each have their own '
      'Back and a large title', (tester) async {
    await launch(tester, weighed());

    await tapText(tester, 'Stretching');
    expect(find.text('Stretching'), findsOneWidget);
    await backFrom(tester, StretchScreen);

    await tapText(tester, 'Cardio');
    expect(find.text('Cardio'), findsOneWidget);
    await backFrom(tester, CardioScreen);

    await tapText(tester, 'Cardio');
    await tapText(tester, 'Start cardio');
    await tester.enterText(find.byType(EditableText).last, 'Running');
    await settle(tester);
    await guard(tester);
    await tapText(tester, 'Running');
    expect(find.byType(CardioRunScreen), findsOneWidget);
    expect(find.text('Cardio'), findsOneWidget);
    await backFrom(tester, CardioScreen);
  });

  testWidgets('R3: the workout, top sets and the live workout each have '
      'their own Back', (tester) async {
    await launch(tester, weighed());
    await tapText(tester, 'Start workout');
    expect(find.byType(LiftingScreen), findsOneWidget);
    await backFrom(tester, WorkoutFlow);

    await tapText(tester, 'Start workout');
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Log top sets');
    expect(find.byType(TopSetsScreen), findsOneWidget);
    await backFrom(tester, WorkoutFlow);

    await tapText(tester, 'Resume workout');
    await tapText(tester, 'Cancel');
    expect(find.byType(LiftingScreen), findsOneWidget);
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Start workout');
    await tapText(tester, 'Save and continue');
    expect(find.byType(SessionScreen), findsOneWidget);
    await backFrom(tester, WorkoutFlow);
  });
}
