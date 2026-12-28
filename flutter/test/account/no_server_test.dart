import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/features.dart';
import 'package:repsilon/settings/store.dart';

import '../onboarding/account_wiring_test.dart' show networkReturns;
import '../onboarding/harness.dart';
import 'account_model_test.dart' show me;

void project(Project p) {
  Project.current = p;
  addTearDown(() => Project.current = Project.built);
}

final phones = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  testWidgets('Google sign-in needs the URL, the key and the client ID of '
      'the platform', (tester) async {
    final ios = !hasSyncFolder;
    for (final (p, shows) in const [
      (Project('u', 'k', 'android', 'ios'), true),
      (Project('', 'k', 'android', 'ios'), false),
      (Project('u', '', 'android', 'ios'), false),
      (Project('u', 'k', '', ''), false),
    ]) {
      project(p);
      expect(hasGoogleSignIn, shows);
    }
    project(const Project('u', 'k', 'android', ''));
    expect(hasGoogleSignIn, !ios);
    project(const Project('u', 'k', '', 'ios'));
    expect(hasGoogleSignIn, ios);
  }, variant: phones);

  testWidgets('without a server a new install is offered no sign-in', (
    tester,
  ) async {
    project(const Project('', '', '', ''));
    await launch(tester, Rig());
    expect(Onboarding.steps.contains(OnboardingStep.account), hasSyncFolder);
    expect(find.text('Sign in'), findsNothing);
    expect(
      find.text('Start fresh'),
      hasSyncFolder ? findsOneWidget : findsNothing,
    );
  }, variant: phones);

  testWidgets('without a server there is no sign-in, account or friends, and '
      'a kept session neither sends nor goes', (tester) async {
    project(const Project('', '', '', ''));
    final kept = MemoryStore();
    Account(
      Supabase('u', 'k', (_, _, _, _) async => const Reply(503, '')),
      kept,
      now: () => now.epochSecond,
    ).adopt(const Session('a', 'r', 1796503600, me, email: 'sam@example.com'));
    Map<String, Object?> held() => {for (final k in kept.keys) k: kept[k]};
    final before = held();
    expect(before, isNotEmpty);
    final sent = <String>[];
    final rig = Rig(log: started());
    final account = accountOf(rig.model, kept, (method, url, _, _) async {
      sent.add('$method $url');
      return const Reply(503, '');
    });
    await launch(tester, rig, account: account);
    expect(account.ui.signedIn, isFalse);

    await rig.model.apply([WaterLogged(id: 'c1', at: now.format(), ml: 250)]);
    await tester.pump(const Duration(seconds: 21));
    await networkReturns(tester);
    await tester.pump(const Duration(seconds: 3));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);

    await tapLabel(tester, 'Settings');
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Signed out'), findsNothing);
    expect(
      find.text('Backup and sync'),
      hasSyncFolder ? findsOneWidget : findsNothing,
    );
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tapText(tester, 'Account');
    expect(find.bySemanticsLabel('Account and backup'), findsNothing);
    final list = find
        .descendant(
          of: find.byType(AccountTab),
          matching: find.byType(Scrollable),
        )
        .first;
    for (var i = 0; i < 12; i++) {
      expect(find.text('Compare with friends'), findsNothing);
      expect(find.text('Sign in with Google'), findsNothing);
      await tester.drag(list, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(sent, isEmpty);
    expect(held(), before);
  }, variant: phones);
}
