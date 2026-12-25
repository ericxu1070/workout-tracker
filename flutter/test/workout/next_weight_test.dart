import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/ui/components.dart' show NumberField, Txt;
import 'package:repsilon/workout/top_sets.dart';

import '../looks.dart';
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

const _weight = 'Deadlift top set weight';

final _field = find.byWidgetPredicate(
  (w) => w is NumberField && w.label == _weight,
);

String _typed(WidgetTester tester) => tester.widget<NumberField>(_field).value;

/// The color of the number shown behind the empty weight field, or null when
/// the field holds text.
Color? _grayWeight(WidgetTester tester) {
  final gray = find.descendant(of: _field, matching: find.byType(Txt));
  return gray.evaluate().isEmpty ? null : tester.widget<Txt>(gray).color;
}

Future<void> _openSheet(WidgetTester tester, Host h) async {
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

  testWidgets('Top sets shows the same next weight', (tester) async {
    final h = _deadliftWithNoWeight();
    await _openSheet(tester, h);
    expect(shownNumber(tester, _weight), '95');
    await close(tester);
  });

  testWidgets('Top sets: the next weight is gray and the field\'s hint, the '
      'check logs it, and a logged one is in the text color', (tester) async {
    final h = _deadliftWithNoWeight();
    await _openSheet(tester, h);
    expect(_typed(tester), '');
    expect(_grayWeight(tester), darkLook.fg3);
    expect(
      tester.getSemantics(find.bySemanticsLabel(_weight)),
      isSemantics(
        label: _weight,
        hint: 'Suggested',
        value: '95',
        isSlider: true,
      ),
    );

    await tapWrite(tester, 'Log Deadlift top set');
    final set = h.state.active!.sets.values.single.event;
    expect((set.weight, set.count, set.sets), (95, 5, 3));
    expect(_typed(tester), '95');
    expect(_grayWeight(tester), darkLook.fg);

    await tapWrite(tester, 'Clear Deadlift top set');
    expect(_typed(tester), '');
    expect(shownNumber(tester, _weight), '95');
    await close(tester);
  });

  testWidgets('Top sets: a typed digit replaces the gray weight, and the '
      'check logs the gray one again once it is deleted', (tester) async {
    final h = _deadliftWithNoWeight();
    await _openSheet(tester, h);
    await type(tester, _weight, '1');
    expect(_typed(tester), '1');
    expect(_grayWeight(tester), isNull);
    await type(tester, _weight, '');
    expect(_grayWeight(tester), darkLook.fg3);
    await tapWrite(tester, 'Log Deadlift top set');
    expect(h.state.active!.sets.values.single.event.weight, 95);
    await tapWrite(tester, 'Clear Deadlift top set');

    await type(tester, _weight, '105');
    await tapWrite(tester, 'Log Deadlift top set');
    expect(h.state.active!.sets.values.single.event.weight, 105);
    expect(_typed(tester), '105');
    await close(tester);
  });

  testWidgets('Top sets: a logged weight deleted and left comes back in the '
      'text color, not the gray next weight', (tester) async {
    final h = _deadliftWithNoWeight();
    await _openSheet(tester, h);
    await type(tester, _weight, '105');
    await tapWrite(tester, 'Log Deadlift top set');
    await type(tester, _weight, '');
    expect(shownNumber(tester, _weight), '105');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump();
    expect(_typed(tester), '105');
    expect(h.state.active!.sets.values.single.event.weight, 105);
    await close(tester);
  });
}
