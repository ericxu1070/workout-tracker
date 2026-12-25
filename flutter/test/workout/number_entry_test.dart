import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';

import 'harness.dart';

/// Types [keys] as a phone's keyboard does: each goes in where the selection
/// is. `enterText` replaces the whole field, so it cannot see a number that
/// lands beside the old one.
Future<void> pressKeys(WidgetTester tester, String keys) async {
  var sent = tester.testTextInput.editingState!;
  var now = TextEditingValue.fromJSON(sent);
  for (final k in keys.split('')) {
    expect(now.selection.isValid, isTrue);
    final at = now.selection.start + k.length;
    now = now
        .replaced(now.selection, k)
        .copyWith(selection: TextSelection.collapsed(offset: at));
    tester.testTextInput.updateEditingValue(now);
    await tester.pump();
    final answered = tester.testTextInput.editingState!;
    if (!identical(answered, sent)) {
      sent = answered;
      now = TextEditingValue.fromJSON(sent);
    }
  }
}

void main() {
  testWidgets('47 typed over a logged 190 saves 47, not 1904', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final squat = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, squat, 1, 3, 190, h.clock, h.restTargets));
    await open(tester, h);
    await tapLabel(tester, '${squat.name} set 1 weight');
    await tapLabel(tester, 'Type ${squat.name} set 1 weight');
    await pressKeys(tester, '47');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.state.active!.sets.values.single.event.weight, 47);
    await close(tester);
  });
}
