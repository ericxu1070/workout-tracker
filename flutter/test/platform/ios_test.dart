import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/features.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';

import '../food_ui/fixtures.dart';
import '../food_ui/food_test.dart' as food show open;
import '../onboarding/harness.dart';
import '../settings_ui/harness.dart' as settings show Host;
import '../settings_ui/settings_test.dart' as settings_page show page;
import '../settings_ui/setup_test.dart' as setup show setup;

final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  testWidgets('ios.features: the sync folder, the barcode scanner, '
      'Google sign-in without its client id and Quick log are off', (
    tester,
  ) async {
    expect(
      (hasSyncFolder, hasBarcodeScanner, hasGoogleSignIn, hasQuickLog),
      (false, false, false, false),
    );
  }, variant: ios);

  testWidgets('ios.reminders: no Quick log switch', (tester) async {
    await settings_page.page(tester, settings.Host(), SettingsPage.reminders);
    expect(find.text('Weigh-in'), findsOneWidget);
    expect(find.text('Quick log in notifications'), findsNothing);
  }, variant: ios);

  testWidgets('ios.onboarding: a new install starts at Program, as the '
      'Account step would offer nothing', (tester) async {
    final rig = Rig(log: const []);
    await launch(tester, rig);
    expect(Onboarding.steps.first, OnboardingStep.program);
    expect(rig.prefs.onboarding, OnboardingStep.program.saved);
    expect(find.text('Have a log already?'), findsNothing);
    expect(find.bySemanticsLabel('Step 1 of 6'), findsOneWidget);
  }, variant: ios);

  testWidgets('ios.settings: no Advanced row for the sync folder, and the '
      'Account tab offers no sign-in and no Social', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tapLabel(tester, 'Settings');
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Advanced'), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, 'Account');
    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.text('Social'), findsNothing);
    expect(find.text('Compare with friends'), findsNothing);
    expect(find.text('Strength'), findsWidgets);
  }, variant: ios);

  testWidgets('ios.food: no Scan barcode row; Packaged food shows only '
      'what a backup brought', (tester) async {
    await food.open(tester, Kit(), seed: const []);
    expect(find.text('Packaged food'), findsNothing);
    expect(find.text('Scan barcode'), findsNothing);
    await food.open(tester, Kit().seeded());
    expect(find.text('Packaged food'), findsOneWidget);
    expect(find.text('Scan barcode'), findsNothing);
  }, variant: ios);

  testWidgets('ios.setup: Starting weights offers no Restore log, which reads '
      'the sync folder', (tester) async {
    await setup.setup(tester, settings.Host(build: []));
    expect(find.text('Start program', findRichText: true), findsOneWidget);
    expect(find.text('Restore log', findRichText: true), findsNothing);
  }, variant: ios);
}
