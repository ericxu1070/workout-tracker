import 'package:flutter/widgets.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/store.dart';

import '../settings_ui/harness.dart';

/// [host]'s setup opened on [step], over an empty log and signed out, its
/// answers so far a Regular who wants to get bigger in a normal week; a
/// [blank] step's own answer not given yet, or the goal [goal] in place of
/// Bigger and [time] in place of a normal week; the plan for them in use.
WidgetBuilder stepPage(
  Host host,
  OnboardingStep step, {
  bool blank = false,
  String goal = 'bulk',
  WeekTime time = WeekTime.normal,
}) {
  host.model.prefs
    ..onboarding = step.saved
    ..level = blank && step == OnboardingStep.level ? null : 'regular'
    ..bodyGoal = blank && step == OnboardingStep.goals ? null : goal
    ..weekTime = blank && step == OnboardingStep.time ? null : time.name;
  final plan = planFor(Aim.of(goal), time);
  host.model.apply(
    Commands.chooseProgram(
      host.model.state,
      plan.program,
      perWeek: plan.perWeek,
    ),
  );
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
