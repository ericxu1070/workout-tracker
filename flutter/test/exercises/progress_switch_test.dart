import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/ui/components.dart';

import '../app/shell_test.dart' show scrollOf, weighed;
import '../onboarding/harness.dart';

void main() {
  for (final width in [320.0, 360.0, 400.0, 440.0]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('R9: switching Weight, Per body weight and Percentile at '
          'the end of the lift page leaves the switch where it was, at '
          '$width dp and ${(text * 100).round()}% text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await launch(tester, weighed(), width: width);
        await tapText(tester, 'Account');
        await tester.scrollUntilVisible(
          find.text('Squat'),
          300,
          scrollable: scrollOf(AccountTab),
        );
        await tapText(tester, 'Squat');
        expect(find.byType(LiftScreen), findsOneWidget);
        final scroll = tester.state<ScrollableState>(scrollOf(LiftScreen));
        final switcher = find.descendant(
          of: find.byType(LiftScreen),
          matching: find.byType(Segmented),
        );
        await tester.scrollUntilVisible(
          switcher,
          200,
          scrollable: scrollOf(LiftScreen),
        );
        for (final label in [
          'Percentile',
          'Weight',
          'Per body weight',
          'Percentile',
          'Per body weight',
          'Weight',
        ]) {
          await Scrollable.ensureVisible(tester.element(switcher));
          await tester.pump();
          final before = tester.getRect(switcher);
          final at = scroll.position.pixels;
          await tester.tapAt(
            tester.getCenter(
              find
                  .descendant(
                    of: switcher,
                    matching: find.bySemanticsLabel(label),
                  )
                  .first,
            ),
          );
          await settle(tester);
          final shown = tester.widget<Segmented>(switcher);
          expect(shown.options[shown.selected], label);
          expect(tester.getRect(switcher), before, reason: 'to $label');
          expect(scroll.position.pixels, at, reason: 'to $label');
        }
      });
    }
  }
}
