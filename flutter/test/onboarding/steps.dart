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
/// gym, the plan for them in the setup's own log; a [blank] step's own
/// answer not given yet, the goal [goal] in place of Bigger, [time] in place
/// of a normal week, the place [place] in place of Gym, or the level
/// [level] in place of Regular, its home screen when [place] is a home one.
WidgetBuilder stepPage(
  Host host,
  OnboardingStep step, {
  bool blank = false,
  String goal = 'bulk',
  WeekTime time = WeekTime.normal,
  Place place = Place.gym,
  Level level = Level.regular,
}) {
  host.model.prefs
    ..onboarding = step.saved
    ..level = blank && step == OnboardingStep.level ? null : level.name
    ..bodyGoal = blank && step == OnboardingStep.goals ? null : goal
    ..weekTime = blank && step == OnboardingStep.time ? null : time.name
    ..place = blank && step == OnboardingStep.place ? null : place.name;
  final plan = planFor(level, Aim.of(goal), time, place);
  SetupDraft(host.model.prefs).apply(
    Commands.chooseProgram(
      host.model.state,
      plan.program,
      perWeek: plan.perWeek,
    ),
  );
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
