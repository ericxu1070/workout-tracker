import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';

import 'package:repsilon/workout/top_sets.dart';

import 'harness.dart';

Host _deadliftWithNoWeight() {
  final h = Host(AppState());
  h.seed(
    Commands.saveProgram(
      h.state,
      Program('mine', 'Mine', [
        ProgramDay('d1', 'Day 1', [
          Commands.suggestedSlot(h.state, 'deadlift'),
        ]),
      ], null),
      use: true,
    ),
  );
  h.seed(
    Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, h.state.programId),
  );
  return h;
}

void main() {
  testWidgets('an exercise with no weight yet: the start fills the next '
      'weight, the light first one, and asks nothing (ADR 88)', (tester) async {
    final h = _deadliftWithNoWeight();
    final ex = h.state.exercisesOf(h.state.nextDay).single;
    expect(ex.weight, isNull);
    await open(tester, h, start: true);
    expect(
      find.text('Starting weight for deadlift', findRichText: true),
      findsNothing,
    );
    expect(h.state.sessionExercises().single.weight, 95);
    expect(shownNumber(tester, 'Deadlift set 1 weight'), '95');
    await close(tester);
  });

  testWidgets('Top sets prefills the same next weight', (tester) async {
    final h = _deadliftWithNoWeight();
    await tester.pumpWidget(
      page(
        h,
        (_) => TopSetsSheet(
          state: h.state,
          plates: h.prefs.plates,
          now: () => h.clock,
          apply: h.write,
          onClose: () {},
        ),
      ),
    );
    await tester.pump();
    expect(shownNumber(tester, 'Deadlift top set weight'), '95');
    await close(tester);
  });
}
