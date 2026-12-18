import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';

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

String _field(WidgetTester tester, String label) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.bySemanticsLabel(label),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

void main() {
  testWidgets('an exercise with no weight yet: the start fills the next '
      'weight, the light first one, and asks nothing (ADR 88)', (tester) async {
    final h = _deadliftWithNoWeight();
    final ex = h.state.exercisesOf(h.state.nextDay).single;
    expect(ex.weight, isNull);
    await open(tester, h);
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Start workout', last: true);
    expect(
      find.text('Starting weight for deadlift', findRichText: true),
      findsNothing,
    );
    expect(h.state.sessionExercises().single.weight, 95);
    expect(_field(tester, 'Deadlift set 1 weight'), '95');
    await close(tester);
  });

  testWidgets('Top sets prefills the same next weight', (tester) async {
    final h = _deadliftWithNoWeight();
    await open(tester, h);
    await tapText(tester, 'Start or log');
    await tapText(tester, 'Log top sets');
    expect(_field(tester, 'Deadlift top set weight'), '95');
    await close(tester);
  });
}
