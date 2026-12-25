import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/player_screen.dart';

import '../platform/screen_calls.dart';
import 'harness.dart';

final class Calls {
  final left = <StretchLogged>[];
  var backs = 0;
}

Future<(FakeCoach, Calls)> start(
  WidgetTester tester,
  StretchRoutine routine,
) async {
  surface(tester, 360, 1400);
  final coach = FakeCoach();
  final calls = Calls();
  await tester.pumpWidget(
    app(
      StretchPlayerScreen(
        routine: routine,
        coach: coach,
        now: () => now,
        onBack: () => calls.backs++,
        onLeave: calls.left.add,
      ),
    ),
  );
  await tester.pump();
  return (coach, calls);
}

FormView figure(WidgetTester tester) => tester.widget(
  find.byWidgetPredicate((w) => w is FormView && w.still == null),
);

StretchRoutine get evening => state.customStretches['evening']!;

void main() {
  testWidgets('counts down getting ready, then the hold', (tester) async {
    final (coach, _) = await start(tester, evening);
    expect(find.text('Move 1 of 3'), findsOneWidget);
    expect(find.text('Get ready'), findsOneWidget);
    expect(find.bySemanticsLabel('8'), findsOneWidget);
    await run(tester, 1000);
    expect(find.bySemanticsLabel('7'), findsOneWidget);
    await run(tester, 7000);
    expect(find.text('sec'), findsOneWidget);
    expect(find.bySemanticsLabel('5'), findsOneWidget);
    expect(coach.played.map((c) => c.words), ['Pigeon pose', 'Start']);
  });

  testWidgets('pause stops the clock and the voice; resume goes on', (
    tester,
  ) async {
    final (coach, _) = await start(tester, evening);
    await run(tester, 2000);
    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pump();
    expect(coach.hushed, 1);
    expect(find.bySemanticsLabel('Resume'), findsOneWidget);
    await run(tester, 5000);
    expect(find.bySemanticsLabel('6'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Resume'));
    await tester.pump();
    await run(tester, 1000);
    expect(find.bySemanticsLabel('5'), findsOneWidget);
  });

  testWidgets('a one-sided move switches to its second side', (tester) async {
    await start(tester, evening);
    expect(find.text('Side 1'), findsOneWidget);
    await run(tester, 8000 + 5000);
    expect(find.text('Switch'), findsOneWidget);
    expect(find.text('Side 2'), findsOneWidget);
    await run(tester, 3000);
    expect(find.text('sec'), findsOneWidget);
    expect(find.text('Side 2'), findsOneWidget);
  });

  testWidgets('skips go to the next and the previous move', (tester) async {
    final (coach, _) = await start(tester, evening);
    await tester.tap(find.bySemanticsLabel('Next move'));
    await tester.pump();
    expect(find.text('Move 2 of 3'), findsOneWidget);
    expect(coach.hushed, 1);
    await tester.tap(find.bySemanticsLabel('Previous move'));
    await tester.pump();
    expect(find.text('Move 1 of 3'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('the last move says so, and the end logs what was held', (
    tester,
  ) async {
    final (_, calls) = await start(tester, evening);
    await tester.tap(find.bySemanticsLabel('Next move'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Next move'));
    await tester.pump();
    expect(find.text('Last move'), findsOneWidget);
    await run(tester, 8000 + 15000 + 3000 + 15000);
    expect(find.text('Routine done'), findsOneWidget);
    expect(find.text('Evening · 41 sec · 1 of 3 moves held'), findsOneWidget);
    await tester.tap(find.text('Log routine'));
    await tester.pump();
    expect(calls.left.single.moves, ['hips_pigeon']);
    expect(
      LogCodec.encode(Entry(1, now, calls.left.single)),
      '{"v":2,"seq":1,"ts":"2030-03-14T19:00:00-07:00","type":"stretch",'
      '"id":"st1899770400","at":"2030-03-14T19:00:00-07:00",'
      '"routine":"evening","duration_sec":41,"moves":["hips_pigeon"]}',
    );
    expect(calls.backs, 1);
  });

  testWidgets('Back on Routine done logs the moves held, and a second way out '
      'logs nothing more', (tester) async {
    final (_, calls) = await start(tester, evening);
    await run(tester, 9000);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Next move'));
      await tester.pump();
    }
    expect(find.text('Routine done'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pump();
    expect(calls.left.single.moves, ['hips_pigeon']);
    await tester.tap(find.text('Log routine'));
    await tester.pump();
    expect((calls.left.length, calls.backs), (1, 1));
  });

  testWidgets('nothing held ends with Close and logs nothing', (tester) async {
    final (_, calls) = await start(tester, evening);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Next move'));
      await tester.pump();
    }
    expect(find.text('Routine done'), findsOneWidget);
    await tester.tap(find.text('Close'));
    expect(calls.backs, 1);
    expect(calls.left, isEmpty);
  });

  testWidgets('leaving mid-routine logs the moves already held', (
    tester,
  ) async {
    final (_, early) = await start(tester, evening);
    await tester.tap(find.bySemanticsLabel('Back'));
    expect(early.left, isEmpty);
    expect(early.backs, 1);
    await tester.pumpWidget(const SizedBox());
    final (_, calls) = await start(tester, evening);
    await run(tester, 9000);
    await tester.tap(find.bySemanticsLabel('Back'));
    expect(calls.left.single.moves, ['hips_pigeon']);
    expect(calls.left.single.durationSec, 9);
  });

  testWidgets('stretch.player.screen-on: the screen stays on from the start, '
      'through a pause, until the routine ends', (tester) async {
    final screen = screenCalls(tester);
    await start(tester, evening);
    expect(screen, [('keepOn', true)]);
    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Resume'));
    await tester.pump();
    expect(screen, [('keepOn', true)]);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.bySemanticsLabel('Next move'));
      await tester.pump();
    }
    expect(find.text('Routine done'), findsOneWidget);
    expect(screen, [('keepOn', true), ('keepOn', false)]);
    await tester.pumpWidget(const SizedBox());
    expect(screen, [('keepOn', true), ('keepOn', false)]);
  });

  testWidgets('stretch.player.screen-on: leaving mid-routine lets the screen '
      'go', (tester) async {
    final screen = screenCalls(tester);
    await start(tester, evening);
    await run(tester, 9000);
    await tester.pumpWidget(const SizedBox());
    expect(screen, [('keepOn', true), ('keepOn', false)]);
  });

  testWidgets('the figure turns to the second side with the move', (
    tester,
  ) async {
    await start(tester, evening);
    expect(figure(tester).id, 'hips_pigeon');
    expect(figure(tester).mirror, isFalse);
    expect(figure(tester).time, isNull);
    await run(tester, 8000 + 5000);
    expect(figure(tester).mirror, isTrue);
  });

  testWidgets("a dynamic move's figure keeps in step with its reps", (
    tester,
  ) async {
    await start(tester, StretchRoutines.athleticsDynamic());
    expect(figure(tester).time!(), 0);
    await run(tester, 8250);
    final at = figure(tester).time!();
    await run(tester, 500);
    expect(at, greaterThan(0));
    expect(figure(tester).time!(), greaterThan(at));
  });

  testWidgets('a dynamic move shows its phase and rep', (tester) async {
    await start(tester, StretchRoutines.athleticsDynamic());
    await run(tester, 8000);
    expect(find.text('Rep 1 of 5'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
    await run(tester, 1750);
    expect(find.text('Hold'), findsOneWidget);
  });

  testWidgets('every control has a spoken label', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester, evening);
    for (final label in ['Back', 'Previous move', 'Pause', 'Next move']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
        ),
        reason: label,
      );
    }
    expect(find.bySemanticsLabel('8'), findsOneWidget);
    expect(tester.semantics.find(find.bySemanticsLabel('8')).label, '8');
    handle.dispose();
  });
}
