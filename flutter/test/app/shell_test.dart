import 'dart:convert';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Tab, TabBar;
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/app/track_menu.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/weigh_in.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/social/friend_screen.dart';
import 'package:repsilon/social/social_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import '../account/account_model_test.dart' show Server, me;
import '../onboarding/harness.dart';

/// A started log with a weigh-in and a squat set, so Strength has a
/// percentile; that workout done [today], or a day ago.
Rig weighed({bool signedIn = false, Server? server, bool today = false}) {
  final at = today ? now : now.minusDays(1);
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
  return Rig(log: s.bytes, signedIn: signedIn, server: server);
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

/// The haptics among [calls], in order.
List<String> haptics(List<String> calls) => [
  for (final c in calls)
    if (c.startsWith('HapticFeedback.vibrate')) c,
];

const tapHaptic = 'HapticFeedback.vibrate HapticFeedbackType.mediumImpact';
const tickHaptic = 'HapticFeedback.vibrate HapticFeedbackType.lightImpact';
const releaseHaptic = 'HapticFeedback.vibrate';

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

Offset trackCenter(WidgetTester tester) =>
    tester.getCenter(find.bySemanticsLabel('Track').last);

/// Holds the Track button until its menu has bloomed, and returns the
/// finger.
Future<TestGesture> hold(WidgetTester tester) async {
  final g = await tester.startGesture(trackCenter(tester));
  await tester.pump(Motion.longPress + const Duration(milliseconds: 20));
  await tester.pump(const Duration(milliseconds: 600));
  return g;
}

/// The Track menu's scrim, while the menu is on stage.
final trackScrim = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is TrackScrim,
);

/// The Track menu's layer.
final trackLayer = find
    .ancestor(of: trackScrim, matching: find.byType(Stack))
    .first;

/// The caption of the Track menu's bubble [label].
Finder captionText(String label) =>
    find.descendant(of: trackLayer, matching: find.text(label));

/// The Track menu's bubble [label], the press surface.
Finder bubbleOf(String label) => find.descendant(
  of: trackLayer,
  matching: find.byWidgetPredicate((w) => w is Pressable && w.label == label),
);

/// The Track menu's bubble [label], as drawn.
Rect bubbleRect(WidgetTester tester, String label) => tester.getRect(
  find
      .ancestor(of: bubbleOf(label), matching: find.byType(PhysicalShape))
      .first,
);

/// The app at 320 dp and 200% text, just after a weigh-in from Home's row,
/// with its undo bar up.
Future<void> weighedLarge(WidgetTester tester) async {
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await launch(tester, weighed(), width: 320);
  await tapText(tester, 'Weigh-in');
  await tester.tap(find.textContaining('Save ').last);
  await settle(tester);
  expect(find.textContaining('Saved '), findsOneWidget);
}

Rect undoRect(WidgetTester tester) => tester.getRect(
  find
      .descendant(
        of: find.byType(UndoBar),
        matching: find.byType(PhysicalShape),
      )
      .first,
);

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

  testWidgets('every tab starts just under the status bar, clear of its fade', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 48);
    addTearDown(tester.view.resetPadding);
    await launch(tester, weighed());
    for (final (tab, first) in [
      ('Home', find.bySemanticsLabel('Settings')),
      ('Progress', find.text('Progress').first),
      ('Exercises', find.text('Exercises').first),
    ]) {
      await tapText(tester, tab);
      expect(
        tester.getTopLeft(first.hitTestable().first).dy,
        24 + Space.sm,
        reason: tab,
      );
    }
  });

  testWidgets('holding the Account tab opens Settings once over Account, and '
      'a tap or a hold on another tab does not', (tester) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed());
    final settings = find.byType(SettingsScreen);
    Future<void> press(String tab, Duration time) async {
      final g = await tester.startGesture(
        tester.getCenter(find.text(tab).last),
      );
      await tester.pump(time);
      await g.up();
      await settle(tester);
    }

    await press('Progress', const Duration(seconds: 1));
    await press('Account', const Duration(milliseconds: 100));
    expect(settings, findsNothing);
    for (final from in ['Account', 'Home']) {
      await press(from, const Duration(milliseconds: 50));
      await press('Account', const Duration(seconds: 1));
      expect(settings.hitTestable(), findsOneWidget, reason: 'from $from');
      await back(tester);
      expect(nav(tester).canPop(), isFalse);
      expect(find.byType(AccountTab).hitTestable(), findsOneWidget);
    }
    final action = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: 'Open settings'),
    );
    final node = tester.getSemantics(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Account' &&
            w.properties.customSemanticsActions != null,
      ),
    );
    expect(node.getSemanticsData().customSemanticsActionIds, [action]);
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.customAction,
        viewId: tester.view.viewId,
        nodeId: node.id,
        arguments: action,
      ),
    );
    await settle(tester);
    expect(settings.hitTestable(), findsOneWidget);
    semantics.dispose();
  });

  testWidgets("a quick log's Again logs the same once more, a double tap too, "
      'and Undo clears only the last', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = weighed();
    await launch(tester, rig, width: 320);
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
    home.onQuickLog('Romanian Deadlift', 3, 10, 135, null);
    await settle(tester);
    final first = rig.store.state.oneOffs.keys.single;
    final again = find.text('Again');
    final bar = undoRect(tester);
    for (final label in ['Again', 'Undo']) {
      final r = tester.getRect(find.text(label));
      expect(bar.contains(r.topLeft) && bar.contains(r.bottomRight), isTrue);
    }
    await tester.tap(again);
    await tester.tap(again);
    await settle(tester);
    expect(rig.store.state.oneOffs, hasLength(2));
    expect(find.textContaining('Saved again: Romanian'), findsOneWidget);
    String sets(String id) =>
        '${rig.store.state.oneOffs[id]!.sets.map((s) => (s.exercise, s.weight, s.actualReps))}';
    expect(sets(rig.store.state.oneOffs.keys.last), sets(first));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(rig.store.state.oneOffs.keys, [first]);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('a quick log from Home says Saved with Undo, which clears the '
      'sets it wrote', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await tester.ensureVisible(find.text('Untrained').last);
    await tester.drag(scrollOf(HomeScreen), const Offset(0, 300));
    await settle(tester);
    await tester.tap(find.text('Untrained').first, warnIfMissed: false);
    await settle(tester);
    await tester.ensureVisible(find.text('Log').first);
    await settle(tester);
    await tester.tap(find.text('Log').first);
    await settle(tester);
    expect(rig.store.state.oneOffs, isEmpty);
    await tester.tap(find.textContaining(RegExp(r'^Log \d')));
    await settle(tester);
    final written = rig.store.state.oneOffs.keys.single;
    expect(find.textContaining(RegExp(r'^Saved .+ · \d+ × ')), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(rig.store.state.oneOffs, isEmpty);
    expect(
      utf8.decode(rig.store.bytes).trim().split('\n').last,
      contains('"one_off_clear"'),
    );
    expect(utf8.decode(rig.store.bytes), contains('"id":"$written"'));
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

  testWidgets('tabs.drag-pill: the pill dragged along the bar, past Track, '
      'chooses the tab it is let go over', (tester) async {
    await launch(tester, weighed());
    final from = tester.getCenter(find.text('Home').last);
    final to = tester.getCenter(find.text('Exercises').last);
    final g = await tester.startGesture(from);
    await tester.pump(Motion.longPress);
    for (final t in [0.25, 0.5, 0.75, 1.0]) {
      await g.moveTo(Offset.lerp(from, to, t)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(tester);
    expect(find.byType(ExercisesScreen).hitTestable(), findsOneWidget);
    expect(nav(tester).canPop(), isFalse);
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

  testWidgets(
    'the Account tab signed out signs in and shows the log\'s lifts',
    (tester) async {
      await launch(tester, weighed());
      await tapText(tester, 'Account');
      expect(find.text('Sign in with Google').hitTestable(), findsOneWidget);
      expect(find.text('263 lb').hitTestable(), findsOneWidget);
      expect(
        find
            .text('Log bench press and deadlift to rank your total')
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Squat').hitTestable(), findsOneWidget);
      expect(find.text('Compare with friends'), findsOneWidget);
    },
  );

  testWidgets('the Account tab follows a sign-in while it shows', (
    tester,
  ) async {
    final rig = weighed();
    await launch(tester, rig);
    await tapText(tester, 'Account');
    await tapText(tester, 'Sign in with Google');
    await settle(tester);
    expect(rig.account.ui.signedIn, isTrue);
    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.text('SL').hitTestable(), findsOneWidget);
    await tapLabel(tester, 'Account and backup');
    expect(find.byType(AccountRows), findsOneWidget);
    expect(find.text('Sam Lifter').hitTestable(), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tapLabel(tester, 'Back');
    await tester.scrollUntilVisible(
      find.text('263 lb'),
      300,
      scrollable: scrollOf(AccountTab),
    );
    await settle(tester);
    expect(find.text('263 lb').hitTestable(), findsOneWidget);
  });

  testWidgets('the Account tab reads each friend once a session, a friend '
      'added later too, and shows the picked one beside you; a row opens '
      'their page', (tester) async {
    final server = Server(
      rows: {
        'friendships':
            '[{"requester":"$me","addressee":"f1","status":"accepted"},'
            '{"requester":"f2","addressee":"$me","status":"accepted"}]',
        'profiles':
            '[{"user_id":"f1","display_name":"Alex"},'
            '{"user_id":"f2","display_name":"Blair"}]',
        'lifts':
            '[{"user_id":"f1","session_id":"x1","exercise":"squat",'
            '"name":"Squat","started_at":"2030-03-09T09:00:00-07:00",'
            '"e1rm_lb":300}]',
      },
    );
    final rig = weighed(signedIn: true, server: server);
    final reads = server.paths.where(
      (p) => p.startsWith('rest/v1/lifts?user_id=eq.f'),
    );
    Future<void> beside(String from, String to) async {
      await tester.ensureVisible(find.text(from).first);
      await settle(tester);
      await tester.tap(find.text(from).first);
      await settle(tester);
      await tester.tap(find.text(to).last);
      await settle(tester);
      expect(find.text('All lifts with $to'), findsOneWidget);
      expect(find.text('263 lb'), findsOneWidget);
      expect(find.text('300 lb'), findsOneWidget);
    }

    await launch(tester, rig);
    expect(reads, isEmpty);
    await tapText(tester, 'Account');
    expect(reads, hasLength(2));
    expect(find.text('All lifts with Alex'), findsOneWidget);
    expect(find.text('300 lb'), findsOneWidget);
    await beside('Alex', 'Blair');
    await tapText(tester, 'Home');
    await tapText(tester, 'Account');
    expect(reads, hasLength(2));
    server.rows['friendships'] =
        '${server.rows['friendships']!.replaceFirst(']', '')},'
        '{"requester":"f3","addressee":"$me","status":"accepted"}]';
    server.rows['profiles'] =
        '${server.rows['profiles']!.replaceFirst(']', '')},'
        '{"user_id":"f3","display_name":"Casey"}]';
    await rig.account.social.load();
    await settle(tester);
    expect(reads, hasLength(3));
    await beside('Blair', 'Casey');
    await tapText(tester, 'Home');
    await tapText(tester, 'Account');
    expect(reads, hasLength(3));
    rig.account.refresh();
    await settle(tester);
    expect(reads, hasLength(6));
    await beside('Casey', 'Alex');
    await tapText(tester, 'All lifts with Alex');
    expect(find.byType(FriendScreen), findsOneWidget);
  });

  testWidgets('the Account tab signed out offers Compare with friends, which '
      'signs in and opens Social', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    await tapText(tester, 'Account');
    await tapText(tester, 'Compare with friends');
    expect(rig.account.ui.signedIn, isTrue);
    expect(find.byType(SocialScreen), findsOneWidget);
  });

  testWidgets('Track: a tap opens five bubbles, and each opens its '
      'page', (tester) async {
    await launch(tester, weighed());
    await tapLabel(tester, 'Track');
    for (final b in ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight']) {
      expect(captionText(b).hitTestable(), findsOneWidget, reason: b);
      expect(bubbleOf(b).hitTestable(), findsOneWidget, reason: b);
    }
    await tester.tap(bubbleOf('Food'));
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(trackScrim, findsNothing);
    expect(find.text('Progress').hitTestable(), findsNothing);
    await back(tester);
    expect(find.byType(FoodScreen), findsNothing);

    await tapLabel(tester, 'Track');
    await tester.tap(bubbleOf('Weight'));
    await settle(tester);
    expect(find.byType(WeighInNumber).hitTestable(), findsOneWidget);
    await back(tester);
    expect(find.byType(WeighInNumber).hitTestable(), findsNothing);

    await tapLabel(tester, 'Track');
    await tester.tap(bubbleOf('Workout'));
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsNothing);
    await tester.tap(bubbleOf('Program'));
    await settle(tester);
    expect(find.byType(WorkoutFlow), findsOneWidget);
  });

  testWidgets('Track: tapping outside, the button again or Back closes the '
      'menu', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    await tapLabel(tester, 'Track');
    await tester.tapAt(const Offset(180, 100));
    await settle(tester);
    expect(trackScrim, findsNothing);
    await tapLabel(tester, 'Track');
    await tapLabel(tester, 'Track');
    expect(trackScrim, findsNothing);
    await tapLabel(tester, 'Track');
    await back(tester);
    expect(trackScrim, findsNothing);
    expect(calls, isNot(contains('SystemNavigator.pop')));
    expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
  });

  testWidgets('Track with TalkBack: the button and each bubble are labeled '
      'buttons by their captions, and a bubble opens its page', (tester) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed());
    expect(find.bySemanticsLabel('Stretch'), findsNothing);
    tester.semantics.tap(find.semantics.byLabel('Track'));
    await settle(tester);
    for (final b in ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(b).last),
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
    tester.semantics.tap(find.semantics.byLabel('Food').last);
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Track: press, drag onto a bubble and lift opens its page; a '
      'tap as the menu opens, a tick each time the finger catches a bubble '
      'and none while it stays on one, and one heavier release click for '
      'the pick', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    expect(captionText('Food').hitTestable(), findsOneWidget);
    for (final l in ['Weight', 'Food', 'Workout', 'Food']) {
      await g.moveTo(bubbleRect(tester, l).center);
      await tester.pump(const Duration(milliseconds: 16));
      await g.moveBy(const Offset(2, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(haptics(calls), [
      tapHaptic,
      tickHaptic,
      tickHaptic,
      tickHaptic,
      tickHaptic,
      releaseHaptic,
    ]);
  });

  testWidgets('Track: press and lift away from the bubbles closes them, with '
      'nothing left open', (tester) async {
    final calls = platformCalls(tester);
    await launch(tester, weighed());
    final g = await hold(tester);
    await g.moveTo(const Offset(40, 100));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(trackScrim, findsNothing);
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

  testWidgets('shell.undo-bar: after a weigh-in from Home, the Track bubbles '
      'rise clear of the bar and take taps, at 320 dp and 200% text', (
    tester,
  ) async {
    await weighedLarge(tester);
    await tapLabel(tester, 'Track');
    final bar = undoRect(tester);
    for (final b in ['Cardio', 'Stretch', 'Workout', 'Food', 'Weight']) {
      final caption = tester.getRect(captionText(b));
      expect(bubbleRect(tester, b).overlaps(bar), isFalse, reason: b);
      expect(caption.overlaps(bar), isFalse, reason: b);
      expect(bubbleOf(b).hitTestable(), findsOneWidget, reason: b);
    }
    await tester.tap(bubbleOf('Food'));
    await settle(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('the weigh-in sheet says the weight with its unit, in its '
      'last weigh-in and to TalkBack on its slider', (tester) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed());
    await tapText(tester, 'Weigh-in');
    expect(find.text('Last 180.0 lb'), findsOneWidget);
    final node = tester.getSemantics(
      find
          .descendant(
            of: find.byType(StepSlider),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(node.label, 'Weight');
    expect(node.value, '180.0 lb');
    expect(node.increasedValue, '180.1 lb');
    semantics.dispose();
  });

  testWidgets('shell.undo-bar: a weigh-in sheet opened again covers the bar, '
      'and its controls take taps, at 320 dp and 200% text', (tester) async {
    await weighedLarge(tester);
    await tapText(tester, 'Weigh-in');
    expect(find.textContaining('Saved '), findsOneWidget);
    expect(find.textContaining('Save ').hitTestable(), findsOneWidget);
    expect(
      find.bySemanticsLabel('Weight in pounds').hitTestable(),
      findsOneWidget,
    );
    expect(find.textContaining('Saved ').hitTestable(), findsNothing);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets("shell.undo-bar: Home's end scrolls clear of the bar, and its "
      'last card takes taps, at 320 dp and 200% text', (tester) async {
    await weighedLarge(tester);
    await tester.drag(scrollOf(HomeScreen), const Offset(0, -6000));
    await settle(tester);
    final card = find
        .ancestor(of: find.text('Cardio'), matching: find.byType(Pressable))
        .first;
    expect(tester.getRect(card).overlaps(undoRect(tester)), isFalse);
    expect(find.text('Cardio').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
  });
}
