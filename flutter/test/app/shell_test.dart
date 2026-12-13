import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Tab, TabBar;
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/weigh_in.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import '../onboarding/harness.dart';

/// A started log with a weigh-in and a squat set, so Strength has a
/// percentile.
Rig weighed({bool signedIn = false}) {
  final at = now.minusDays(1);
  final s = Store(started())
    ..dispatch(at, (s) => Commands.logBodyWeight(s, null, at, 180))
    ..dispatch(
      at,
      (_) => [
        SessionStart(
          sessionId: 's1',
          program: Programs.gzclp,
          day: Programs.of(Programs.gzclp).days.first.id,
        ),
      ],
    );
  final squat = s.state.sessionExercises().first;
  assert(squat.name == 'Squat');
  s
    ..dispatch(at, (s) => Commands.logSet(s, squat, 1, 5, 225, at, const {}))
    ..dispatch(at, (s) => Commands.end(s, at, null));
  return Rig(log: s.bytes, signedIn: signedIn);
}

NavigatorState nav(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

Finder scrollOf(Type screen) => find
    .descendant(
      of: find.byType(screen),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    )
    .first;

double offset(WidgetTester tester, Type screen) =>
    tester.state<ScrollableState>(scrollOf(screen)).position.pixels;

/// The platform calls the app makes: haptics and leaving the app.
List<String> platformCalls(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      calls.add('${call.method} ${call.arguments ?? ''}'.trim());
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return calls;
}

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

Offset trackCenter(WidgetTester tester) =>
    tester.getCenter(find.bySemanticsLabel('Track').last);

/// Holds the Track button until its bubbles have risen, and returns the
/// finger.
Future<TestGesture> hold(WidgetTester tester) async {
  final g = await tester.startGesture(trackCenter(tester));
  await tester.pump(Motion.longPress + const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 400));
  return g;
}

double bubbleScale(WidgetTester tester, String label) => tester
    .widget<AnimatedScale>(
      find.ancestor(of: find.text(label), matching: find.byType(AnimatedScale)),
    )
    .scale;

void main() {
  testWidgets('tabs.kept: switching tabs pushes no route and keeps each '
      "tab's scroll", (tester) async {
    await launch(tester, weighed());
    await tester.drag(scrollOf(HomeScreen), const Offset(0, -300));
    await settle(tester);
    final home = offset(tester, HomeScreen);
    expect(home, greaterThan(0));

    await tapText(tester, 'Exercises');
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    expect(nav(tester).canPop(), isFalse);
    await tester.drag(scrollOf(ExercisesScreen), const Offset(0, -400));
    await settle(tester);
    final exercises = offset(tester, ExercisesScreen);
    expect(exercises, greaterThan(0));

    await tapText(tester, 'Progress');
    expect(find.byType(HistoryScreen).hitTestable(), findsOneWidget);
    expect(find.byType(ExercisesScreen).hitTestable(), findsNothing);
    expect(nav(tester).canPop(), isFalse);

    await tapText(tester, 'Home');
    expect(offset(tester, HomeScreen), home);
    await tapText(tester, 'Exercises');
    expect(offset(tester, ExercisesScreen), exercises);
    expect(nav(tester).canPop(), isFalse);
  });

  testWidgets('a tab swaps in place on the first frame, with no slide', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tester.tap(find.text('Progress').last, warnIfMissed: false);
    await tester.pump();
    expect(tester.getTopLeft(find.byType(HistoryScreen)).dx, 0);
    expect(find.byType(HistoryScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('tabs.home: Back from another tab returns to Home, and Back on '
      'Home leaves the app', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    await tapText(tester, 'Account');
    expect(find.byType(AccountTab).hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    await back(tester);
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets('Back with a sheet open on a tab closes the sheet only', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapText(tester, 'Exercises');
    await tapText(tester, 'All muscles');
    expect(find.text('Muscle').hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.text('Muscle').hitTestable(), findsNothing);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('tabs.keyboard-hides: the bar steps aside while the keyboard '
      'is up', (tester) async {
    await launch(tester, weighed());
    expect(find.bySemanticsLabel('Track'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await settle(tester);
    expect(find.bySemanticsLabel('Track'), findsNothing);
    expect(find.text('Progress'), findsNothing);
    tester.view.resetViewInsets();
    await settle(tester);
    expect(find.bySemanticsLabel('Track'), findsOneWidget);
  });

  testWidgets('a sheet on a tab rises over the tab bar, which takes no tap '
      'under it', (tester) async {
    await launch(tester, weighed());
    await tapText(tester, 'Exercises');
    final home = tester.getCenter(find.text('Home').last);
    await tapText(tester, 'All muscles');
    final hit = tester.hitTestOnBinding(home).path.map((e) => e.target).toSet();
    final inSheet = find.descendant(
      of: find.byType(Sheet),
      matching: find.byWidgetPredicate((_) => true),
    );
    expect(inSheet.evaluate().any((e) => hit.contains(e.renderObject)), isTrue);
    await tester.tapAt(home);
    await settle(tester);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    expect(find.byType(HomeScreen).hitTestable(), findsNothing);
  });

  testWidgets('the Account tab signed out signs in and ranks the log', (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapText(tester, 'Account');
    expect(find.text('Sign in with Google').hitTestable(), findsOneWidget);
    expect(find.text('Estimated 1RM 263 lb').hitTestable(), findsOneWidget);
    expect(find.text('Squat').hitTestable(), findsOneWidget);
    expect(find.text('Social'), findsOneWidget);
  });

  testWidgets('the Account tab follows a sign-in while it shows', (
    tester,
  ) async {
    final rig = weighed();
    await launch(tester, rig);
    await tapText(tester, 'Account');
    await tapText(tester, 'Sign in with Google');
    await settle(tester);
    expect(rig.account.ui.signedIn, isTrue);
    expect(find.byType(AccountRows), findsOneWidget);
    expect(find.text('Sam Lifter').hitTestable(), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tester.ensureVisible(find.text('Estimated 1RM 263 lb'));
    await settle(tester);
    expect(find.text('Estimated 1RM 263 lb').hitTestable(), findsOneWidget);
  });

  testWidgets('Track: a tap raises three bubbles, and a bubble opens its '
      'page', (tester) async {
    await launch(tester, weighed());
    await tapLabel(tester, 'Track');
    for (final b in ['Start workout', 'Log weight', 'Log food']) {
      expect(find.text(b).hitTestable(), findsOneWidget, reason: b);
    }
    await tapText(tester, 'Log food');
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(find.text('Log food'), findsNothing);
    expect(find.text('Progress').hitTestable(), findsNothing);
    await back(tester);
    expect(find.byType(FoodScreen), findsNothing);

    await tapLabel(tester, 'Track');
    await tapText(tester, 'Log weight');
    expect(find.byType(WeighInNumber).hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.byType(WeighInNumber).hitTestable(), findsNothing);

    await tapLabel(tester, 'Track');
    await tapText(tester, 'Start workout');
    expect(find.byType(WorkoutFlow), findsOneWidget);
  });

  testWidgets('Track: tapping outside, the button again or Back closes the '
      'bubbles', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    await tapLabel(tester, 'Track');
    await tester.tapAt(const Offset(180, 200));
    await settle(tester);
    expect(find.text('Log food'), findsNothing);
    await tapLabel(tester, 'Track');
    await tapLabel(tester, 'Track');
    expect(find.text('Log food'), findsNothing);
    await tapLabel(tester, 'Track');
    await back(tester);
    expect(find.text('Log food'), findsNothing);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('Track with TalkBack: the button and each bubble are labeled '
      'buttons, and a bubble opens its page', (tester) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed());
    tester.semantics.tap(find.semantics.byLabel('Track'));
    await settle(tester);
    for (final b in ['Start workout', 'Log weight', 'Log food']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(b).first),
        matchesSemantics(
          label: b,
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
        reason: b,
      );
    }
    tester.semantics.tap(find.semantics.byLabel('Log food'));
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Track: press, drag onto a bubble and lift opens its page; the '
      'bubble swells with a tick as the finger enters it', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    expect(find.text('Log food').hitTestable(), findsOneWidget);
    expect(bubbleScale(tester, 'Log food'), 1);
    await g.moveTo(tester.getCenter(find.text('Log weight')));
    await tester.pump();
    await g.moveTo(tester.getCenter(find.text('Log food')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubbleScale(tester, 'Log food'), greaterThan(1));
    expect(bubbleScale(tester, 'Log weight'), 1);
    expect(
      calls.where((c) => c.contains('HapticFeedbackType.selectionClick')),
      hasLength(2),
    );
    await g.up();
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
  });

  testWidgets('Track: press and lift away from the bubbles closes them, with '
      'nothing left open', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    await g.moveTo(const Offset(40, 200));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(find.text('Log food'), findsNothing);
    expect(nav(tester).canPop(), isFalse);
    expect(find.byType(FoodScreen), findsNothing);
    await tapText(tester, 'Progress');
    expect(find.byType(HistoryScreen).hitTestable(), findsOneWidget);
    await back(tester);
    await back(tester);
    expect(calls, contains('SystemNavigator.pop'));
  });

  testWidgets("Home's rows open their pages: weigh-in, water, meals, cardio", (
    tester,
  ) async {
    await launch(tester, weighed());
    await tapText(tester, 'Weigh-in');
    expect(find.byType(WeighInNumber).hitTestable(), findsOneWidget);
    await back(tester);
    await tapText(tester, 'Water');
    expect(find.text('Water').hitTestable(), findsWidgets);
    expect(nav(tester).canPop(), isTrue);
    await back(tester);
    await tapText(tester, 'Meals');
    expect(find.byType(FoodScreen), findsOneWidget);
    await back(tester);
    await tapText(tester, 'Cardio');
    expect(nav(tester).canPop(), isTrue);
  });
}
