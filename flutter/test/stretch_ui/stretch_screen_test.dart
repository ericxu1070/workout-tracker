import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';

import 'harness.dart';

final started = <StretchRoutine>[];
final opened = <StretchRoutine>[];
final named = <String>[];

Future<void> show(
  WidgetTester tester, {
  AppState? log,
  String defaultId = StretchRoutines.idAfterWorkout,
}) async {
  started.clear();
  opened.clear();
  named.clear();
  surface(tester, 360, 4000);
  await tester.pumpWidget(
    app(
      StretchScreen(
        state: log ?? state,
        today: today,
        defaultId: defaultId,
        onStart: started.add,
        onOpen: opened.add,
        onNewRoutine: named.add,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists your routines, the popular ones, then the moves', (
    tester,
  ) async {
    await show(tester);
    for (final t in [
      'Your routines',
      'Evening',
      'Empty',
      'New routine',
      'Routines',
      'Desk reset',
      'Limber 11',
      'Show more',
      'Moves',
      'Pigeon pose',
    ]) {
      expect(find.textContaining(t), findsWidgets, reason: t);
    }
    expect(find.text('1\u00a0min · 3\u00a0moves'), findsOneWidget);
    expect(find.text('0\u00a0min · 0\u00a0moves'), findsOneWidget);
    expect(find.textContaining('Default'), findsOneWidget);
  });

  testWidgets('a tap selects a routine and Start starts it', (tester) async {
    await show(tester);
    await tester.tap(find.textContaining('Desk reset'));
    await tester.pump();
    await tester.tap(find.text('Start routine'));
    expect(started.single.name, 'Desk reset');
  });

  testWidgets('an empty routine cannot start', (tester) async {
    await show(tester);
    await tester.tap(find.textContaining('Empty'));
    await tester.pump();
    await tester.tap(find.text('Start routine'));
    expect(started, isEmpty);
  });

  testWidgets('the chevron opens a routine', (tester) async {
    await show(tester);
    await tester.tap(find.bySemanticsLabel('Open Evening'));
    expect(opened.single.id, 'evening');
  });

  testWidgets('Show more opens the rest, and starts open for a default in '
      'it', (tester) async {
    await show(tester);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    await show(tester, defaultId: 'front-splits');
    expect(find.text('Show less'), findsOneWidget);
  });

  testWidgets('an area chip filters the moves, and again clears it', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Doorway chest stretch'), findsOneWidget);
    await tester.tap(find.text('Hips'));
    await tester.pump();
    expect(find.text('Doorway chest stretch'), findsNothing);
    expect(find.text('Pigeon pose'), findsOneWidget);
    await tester.tap(find.text('Hips'));
    await tester.pump();
    expect(find.text('Doorway chest stretch'), findsOneWidget);
  });

  testWidgets('a move opens its preview, and Close closes it', (tester) async {
    await show(tester);
    await tester.tap(find.text('Doorway chest stretch'));
    await tester.pump();
    expect(find.text('Hold 60 sec'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close').first);
    await tester.pump();
    expect(find.text('Hold 60 sec'), findsNothing);
  });

  testWidgets('New routine asks a name and creates it', (tester) async {
    await show(tester);
    await tester.tap(find.text('New routine'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Morning');
    await tester.pump();
    await tester.tap(find.text('Create routine'));
    await tester.pumpAndSettle();
    expect(named, ['Morning']);
  });
}
