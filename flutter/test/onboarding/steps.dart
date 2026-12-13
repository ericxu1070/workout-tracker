import 'package:flutter/widgets.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/store.dart';

import '../settings_ui/harness.dart';

/// [host]'s setup opened on [step], over an empty log and signed out.
WidgetBuilder stepPage(Host host, OnboardingStep step) {
  host.model.prefs.onboarding = step.saved;
  final flow = Onboarding(host.model.prefs, hasLog: false);
  final account = AccountModel(
    prefs: MemoryStore(),
    api: Supabase('https://example.supabase.co', 'key', (_, _, _, _) async {
      throw StateError('signed out: nothing is sent');
    }),
    bytes: host.model.bytes,
    state: () => host.model.state,
    restoreLog: host.model.restoreText,
    now: host.model.now,
    offsetOf: host.model.offsetOf,
  );
  return (_) => OnboardingScreen(
    flow: flow,
    nav: host.nav,
    account: account,
    onDone: () {},
  );
}
