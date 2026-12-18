import 'package:flutter/widgets.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/program_builder.dart' show Place;

import '../settings_ui/harness.dart';

/// [host]'s setup opened on [step], over an empty log and signed out, its
/// answers so far a Regular who wants to get bigger in a normal week at the
/// gym, the plan in the setup's own log; a [blank] step's own answer not
/// given yet, the goal [goal] in place of Bigger, or the place [place] in
/// place of Gym, its home screen when [place] is a home one.
WidgetBuilder stepPage(
  Host host,
  OnboardingStep step, {
  bool blank = false,
  String goal = 'bulk',
  Place place = Place.gym,
}) {
  host.model.prefs
    ..onboarding = step.saved
    ..level = blank && step == OnboardingStep.level ? null : 'regular'
    ..bodyGoal = blank && step == OnboardingStep.goals ? null : goal
    ..weekTime = blank && step == OnboardingStep.time ? null : 'normal'
    ..place = blank && step == OnboardingStep.place ? null : place.name;
  SetupDraft(host.model.prefs)
      .apply(Commands.chooseProgram(host.model.state, 'upper_lower'));
  final flow = Onboarding(host.model.prefs, hasLog: false);
  if (step == OnboardingStep.place && place.home) {
    flow.screens = (_) => 2;
    flow.next(step);
    flow.screens = (_) => 1;
  }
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
