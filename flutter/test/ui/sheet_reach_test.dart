import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart' show Tab;

import '../app/shell_test.dart' show weighed;
import '../cardio/fixtures.dart' as cardio;
import '../onboarding/harness.dart';
import '../stretch_ui/harness.dart' as plain;
import '../workout/harness.dart' as workout;

/// What a screen reader can reach. An overlay's child whose portal is not in
/// the tree never gets to the platform, so it does not count. The framework's
/// own simulated traversal skips a portal that has no children of its own.
List<String> reached(WidgetTester tester) {
  final root = tester
      .binding
      .renderViews
      .first
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!;
  final portals = <Object>{};
  bool find(SemanticsNode n) {
    if (n.traversalParentIdentifier case final id?) portals.add(id);
    n.visitChildren(find);
    return true;
  }

  final labels = <String>[];
  bool read(SemanticsNode n) {
    final portal = n.traversalChildIdentifier;
    if (portal != null && !portals.contains(portal)) return true;
    if (!n.isMergedIntoParent && n.getSemanticsData().label.isNotEmpty) {
      labels.add(n.getSemanticsData().label);
    }
    n.visitChildren(read);
    return true;
  }

  find(root);
  read(root);
  return labels;
}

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
    expect(sheet, contains(startsWith('Today')));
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

  testWidgets('the activity picker over Cardio is reached alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = cardio.Recorder(() => cardio.now, cardio.cardioSeed);
    await tester.pumpWidget(plain.app(cardio.cardio(log)));
    await settle(tester);
    final page = reached(tester);
    final past = find.text('Log past session').last;
    await tester.ensureVisible(past);
    await tester.tap(past);
    await settle(tester);
    final picker = reached(tester);
    expect(picker, contains('Search'));
    expect(picker, isNot(contains('Start cardio')));
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(reached(tester), page);
    semantics.dispose();
  });
}
