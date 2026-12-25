import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/features.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';

import '../food_ui/fixtures.dart';
import '../food_ui/food_test.dart' as food show open;
import '../onboarding/harness.dart';
import '../settings_ui/harness.dart' as settings show Host;
import '../settings_ui/settings_test.dart' as settings_page show page;

final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  testWidgets('ios.features: the sync folder and Quick log are off, and '
      'Google sign-in is on with its client id', (tester) async {
    expect((hasSyncFolder, hasGoogleSignIn, hasQuickLog), (false, true, false));
  }, variant: ios);

  testWidgets('ios.reminders: no Quick log switch', (tester) async {
    await settings_page.page(tester, settings.Host(), SettingsPage.reminders);
    expect(find.text('Weigh-in'), findsOneWidget);
    expect(find.text('Quick log in notifications'), findsNothing);
  }, variant: ios);

  testWidgets('ios.onboarding: a new install starts at the Account step, '
      'which offers Google and no sync folder', (tester) async {
    final rig = Rig(log: const []);
    await launch(tester, rig);
    expect(Onboarding.steps.first, OnboardingStep.account);
    expect(find.text('Have a log already?'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('folder'), findsNothing);
    expect(find.bySemanticsLabel('Step 1 of 6'), findsOneWidget);
  }, variant: ios);

  testWidgets('ios.settings: no Advanced row for the sync folder, and the '
      'Account tab offers Google sign-in and friends', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Advanced'), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, 'Account');
    expect(find.text('No total yet'), findsOneWidget);
    for (final row in ['Compare with friends', 'Sign in with Google']) {
      await tester.scrollUntilVisible(
        find.text(row),
        200,
        scrollable: find
            .descendant(
              of: find.byType(AccountTab),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(row), findsOneWidget);
    }
  }, variant: ios);

  testWidgets('ios.food: Scan barcode shows, before and after a scan', (
    tester,
  ) async {
    await food.open(tester, Kit(), seed: const []);
    expect(find.text('Packaged food'), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    await food.open(tester, Kit().seeded());
    expect(find.text('Packaged food'), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
  }, variant: ios);
}
