import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart' show Tab;

import '../app/shell_test.dart' show weighed;
import '../onboarding/harness.dart';
import '../workout/harness.dart' as workout;

/// What a screen reader steps through, in its order.
List<String> reached(WidgetTester tester) => [
  for (final n in tester.semantics.simulatedAccessibilityTraversal()) n.label,
];

void main() {
  testWidgets('an open sheet in a tab is all a screen reader reaches, and '
      'closing it gives the page and the tab bar back', (tester) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed(), width: 390);
    final page = reached(tester);
    expect(page, containsAll([for (final t in Tab.values) t.label]));

    await tester.tap(
      find.bySemanticsLabel(RegExp('streak', caseSensitive: false)).first,
    );
    await settle(tester);
    final sheet = reached(tester);
    expect(sheet.first, startsWith('Today'));
    expect(sheet, isNot(contains(Tab.progress.label)));
    expect(sheet.toSet().intersection(page.toSet()), isEmpty);

    await tester.tapAt(const Offset(20, 60));
    await settle(tester);
    expect(reached(tester), page);
    semantics.dispose();
  });

  testWidgets('a sheet inside a card far down the page is reached alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await launch(tester, weighed(), width: 390);
    await tapText(tester, 'Untrained');
    final log = find.bySemanticsLabel(RegExp('^Log ')).first;
    await tester.ensureVisible(log);
    await settle(tester);
    await tester.tap(log);
    await settle(tester);
    final sheet = reached(tester);
    expect(sheet, isNotEmpty);
    expect(sheet, isNot(contains(Tab.progress.label)));
    expect(sheet, isNot(contains('Untrained')));
    semantics.dispose();
  });

  testWidgets('a sheet over the workout is reached alone', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = workout.gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await tester.pumpWidget(workout.flow(h, width: 390));
    await tester.pump(const Duration(seconds: 1));
    final end = find.text('End workout').last;
    await tester.ensureVisible(end);
    await tester.pump(const Duration(seconds: 1));
    final page = reached(tester);
    await tester.tap(end);
    await tester.pump(const Duration(seconds: 1));
    final sheet = reached(tester);
    expect(sheet, isNotEmpty);
    expect(sheet.length, lessThan(page.length));
    expect(sheet, isNot(contains('Back')));
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });
}
