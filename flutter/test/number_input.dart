import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';

Finder numberField(String label) =>
    find.byWidgetPredicate((w) => w is NumberField && w.label == label);

Finder numberInput(String label) => find.descendant(
  of: numberField(label),
  matching: find.byType(EditableText),
);

/// The number [label]'s field holds.
String numberIn(WidgetTester tester, String label) =>
    tester.widget<NumberField>(numberField(label)).value;

/// Taps [label]'s number where it turns, which opens its number pad.
Future<void> openNumber(WidgetTester tester, String label) async {
  if (numberInput(label).evaluate().isNotEmpty) return;
  await tester.ensureVisible(numberField(label));
  await tester.pump();
  await tester.tap(numberField(label));
  await tester.pump();
  await tester.pump();
}

Future<void> typeNumber(WidgetTester tester, String label, String text) async {
  await openNumber(tester, label);
  await tester.enterText(numberInput(label), text);
  await tester.pump();
}

/// The slider a screen reader hears where [label]'s number turns.
SemanticsNode numberSlider(WidgetTester tester, String label) =>
    tester.getSemantics(find.bySemanticsLabel(label).last);

/// Turns [label]'s number one step, the way a screen reader does.
Future<void> turnNumber(WidgetTester tester, String label, int by) async {
  await tester.ensureVisible(numberField(label));
  await tester.pump();
  final node = numberSlider(tester, label);
  node.owner!.performAction(
    node.id,
    by > 0 ? SemanticsAction.increase : SemanticsAction.decrease,
  );
  await tester.pump();
}
