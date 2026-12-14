import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../app/shell_test.dart' show scrollOf, weighed;
import '../onboarding/harness.dart';

void main() {
  for (final (width, text) in [(360.0, 1.0), (320.0, 2.0)]) {
    testWidgets('R14: Account\'s Strength total sits in a card under the '
        'Strength label, its text on the card inset, at $width dp and '
        '${(text * 100).round()}% text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester, weighed(), width: width);
      await tapText(tester, 'Account');
      final total = find.text('No total yet');
      await tester.scrollUntilVisible(
        total,
        200,
        scrollable: scrollOf(AccountTab),
      );
      await tester.pump();
      final card = tester.getRect(
        find.ancestor(of: total, matching: find.byType(Group)),
      );
      expect(card.left, Space.lg);
      expect(card.right, width - Space.lg);
      expect(tester.getRect(total).left, card.left + Space.lg);

      await tester.scrollUntilVisible(
        find.textContaining('Who you are compared with').hitTestable(),
        200,
        scrollable: scrollOf(AccountTab),
      );
      await tester.tap(find.textContaining('Who you are compared with'));
      await settle(tester);
      expect(find.byType(StrengthScreen), findsOneWidget);
      expect(
        find.ancestor(
          of: find.descendant(
            of: find.byType(StrengthScreen),
            matching: find.text('No total yet'),
          ),
          matching: find.byType(Group),
        ),
        findsNothing,
      );
    });
  }
}
