import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';

import 'harness.dart';

String shown(WidgetTester tester, String label) => tester
    .widgetList<NumberField>(find.byType(NumberField))
    .firstWhere((f) => f.label == label)
    .value;

Finder said(String text) => find.text(text, findRichText: true);

Finder maxSwitches() => find.bySemanticsLabel(RegExp(r'max attempt$'));

void main() {
  testWidgets('Undo after a log takes the set out, stops its rest and keeps '
      'the numbers typed', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    final set = '${ex.name} set 1';
    await open(tester, h);
    await type(tester, '$set weight', '147');
    await tapWrite(tester, 'Log $set');
    expect(h.state.active!.at(ex, 1)!.event.weight, 147);
    expect(h.prefs.restEndMillis, isNot(0));
    await answerEffort(tester);
    expect(said('Logged $set'), findsOneWidget);

    await tapText(tester, 'Undo');
    await tester.pump(const Duration(seconds: 1));
    expect(h.state.active!.at(ex, 1), isNull);
    expect(h.prefs.restEndMillis, 0);
    expect(shown(tester, '$set weight'), '147');
    await close(tester);
  });

  testWidgets('a set edited after its log offers no new Undo, and clears to '
      'the gray numbers', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    final set = '${ex.name} set 1';
    await open(tester, h);
    await type(tester, '$set weight', '147');
    await tapWrite(tester, 'Log $set');
    await answerEffort(tester);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    expect(said('Logged $set'), findsNothing);

    await type(tester, '$set weight', '150');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(seconds: 1));
    expect(h.state.active!.at(ex, 1)!.event.weight, 150);
    expect(said('Logged $set'), findsNothing);

    await tapWrite(tester, 'Clear $set');
    await tester.pump(const Duration(seconds: 1));
    expect(h.state.active!.at(ex, 1), isNull);
    expect(shown(tester, '$set weight'), '');
    await close(tester);
  });

  testWidgets('Undo after an edit brings back the number typed first', (
    tester,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    final set = '${ex.name} set 1';
    await open(tester, h);
    await type(tester, '$set weight', '147');
    await tapWrite(tester, 'Log $set');
    await answerEffort(tester);
    await type(tester, '$set weight', '150');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.state.active!.at(ex, 1)!.event.weight, 150);

    await tapText(tester, 'Undo');
    await tester.pump(const Duration(seconds: 1));
    expect(h.state.active!.at(ex, 1), isNull);
    expect(shown(tester, '$set weight'), '147');
    await close(tester);
  });

  testWidgets('Max attempt shows on the current single and where it is on', (
    tester,
  ) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final name = h.state.sessionExercises().first.name;
    await open(tester, h);
    await type(tester, '$name set 1 reps', '1');
    await type(tester, '$name set 2 reps', '1');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(seconds: 1));
    expect(shown(tester, '$name set 2 reps'), '1');
    expect(maxSwitches(), findsOneWidget);

    await tapLabel(tester, '$name set 1 max attempt');
    await tapWrite(tester, 'Log $name set 1');
    await answerEffort(tester);
    expect(maxSwitches(), findsNWidgets(2));
    await close(tester);
  });
}
