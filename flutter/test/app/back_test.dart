import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';
import 'package:repsilon/app/workout_bar.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show captionText, nav, weighed;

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

  testWidgets('a session deleted on the cardio page can be undone from Home '
      'once the page closes', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await rig.model.apply(
      Commands.logCardio(
        rig.model.state,
        null,
        const Activity('rowing', 'Rowing'),
        now.plusSeconds(-3600),
        1800,
        5000,
        7.5,
        'Easy',
        now,
      ),
    );
    await settle(tester);
    final was = rig.model.state.cardio.values.single;
    await tapText(tester, 'Cardio');
    await tapText(tester, 'Rowing');
    await tapLabel(tester, 'Delete cardio');
    await tapText(tester, 'Delete session');
    expect(rig.model.state.cardio, isEmpty);
    await backFrom(tester, CardioScreen);
    expect(find.text('Deleted session'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    final back = rig.model.state.cardio.values.single;
    expect(
      (back.id, back.startedAt.format(), back.durationSec, back.distanceM),
      (was.id, was.startedAt.format(), was.durationSec, was.distanceM),
    );
    expect((back.rpe, back.notes), (7.5, 'Easy'));
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('R3: the live workout has its own Back, to Home', (tester) async {
    await launch(tester, weighed());
    await tapText(tester, 'Start workout');
    expect(find.byType(SessionScreen), findsOneWidget);
    await backFrom(tester, WorkoutFlow);
    await tapText(tester, 'Resume workout');
    expect(find.byType(SessionScreen), findsOneWidget);
    await backFrom(tester, WorkoutFlow);
  });

  testWidgets('End workout lands on Home, with nothing left to go back to', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapText(tester, 'Start workout');
    await tapText(tester, 'End workout');
    await tapText(tester, 'End workout');
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(nav(tester).canPop(), isFalse);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('Back from a workout opened on another tab lands on Home', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapText(tester, 'Start workout');
    await backFrom(tester, WorkoutFlow);
    await tapText(tester, 'Progress');
    expect(find.byType(HomeScreen).hitTestable(), findsNothing);
    await tester.tap(find.byType(WorkoutBar));
    await settle(tester);
    expect(find.byType(SessionScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('Train again opens the Track menu, not a workout page', (
    tester,
  ) async {
    await launch(tester, weighed(today: true));
    await tapText(tester, 'Train again');
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(captionText('Workout'), findsOneWidget);
  });
}
