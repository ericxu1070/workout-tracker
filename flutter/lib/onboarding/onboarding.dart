import 'dart:math';

import 'package:flutter/foundation.dart';

import '../log/body_weight.dart';
import '../log/commands.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';

/// The first-run setup's steps in the order they are asked: those of
/// `OnboardingStep` in `ui/Onboarding.kt` less its last, Appearance, with
/// Goals moved up to come before Program (ADR 78);
/// each is saved under the Kotlin enum's name ([saved]) so a carried-over
/// setup resumes where it stood.
enum OnboardingStep {
  account,
  goals,
  program,
  startingWeights,
  body,
  bodyWeight,
  reminders;

  String get saved => name[0].toUpperCase() + name.substring(1);
}

/// Where the first-run setup stands, kept in [prefs] as it changes, as
/// `Onboarding` in `ui/Onboarding.kt`: only an install whose log has no
/// program start is shown it, and the first launch decides.
final class Onboarding extends ChangeNotifier {
  Onboarding(this.prefs, {required bool hasLog})
    : _step = resume(prefs, hasLog: hasLog);

  /// [Prefs.onboarding] once the setup is over.
  static const done = 'done';

  /// The steps this phone asks. Account is left out where it would offer
  /// nothing: an iPhone without Google sign-in, which has no sync folder.
  static List<OnboardingStep> get steps => [
    for (final s in OnboardingStep.values)
      if (s != OnboardingStep.account || hasGoogleSignIn || hasSyncFolder) s,
  ];

  final Prefs prefs;
  OnboardingStep? _step;

  /// Whether the last move went forward, so the next step slides in from
  /// the side it lies on.
  var forward = true;

  /// The step on screen; null once the setup is over.
  OnboardingStep? get step => _step;

  void _go(OnboardingStep? to) {
    final from = _step;
    forward = to == null || from == null || to.index > from.index;
    _step = to;
    prefs.onboarding = to?.saved ?? done;
    notifyListeners();
  }

  /// Moves on from [from], once: a second tap on a step that already slid
  /// away does nothing.
  void next(OnboardingStep from) {
    if (_step != from) return;
    final i = steps.indexOf(from) + 1;
    _go(i < steps.length ? steps[i] : null);
  }

  void back() {
    if (_step case final s? when steps.indexOf(s) > 0) {
      _go(steps[steps.indexOf(s) - 1]);
    }
  }

  /// Ends the setup for good, finished or left part way.
  void leave() => _go(null);

  /// The saved step, deciding on the first launch: an install with a log
  /// is done for good, a new one starts at the first step. The cut
  /// Appearance step was the last, so it resumes as done (ADR 78); any other
  /// name this version no longer has restarts the setup (ADR 29).
  static OnboardingStep? resume(Prefs prefs, {required bool hasLog}) {
    final saved =
        prefs.onboarding ??
        (prefs.onboarding = hasLog ? done : steps.first.saved);
    if (saved == 'Look') prefs.onboarding = done;
    if (saved == done || saved == 'Look') return null;
    return steps.where((s) => s.saved == saved).firstOrNull ?? steps.first;
  }
}

/// The weigh-in slider's stops: [count] + 1 weights from [min] in [step]
/// lb, starting at stop [start], the reference weight when there is one
/// ([centered]), as `WeighInScale` in `log/BodyWeight.kt`.
final class WeighInScale {
  const WeighInScale(
    this.min,
    this.step,
    this.count,
    this.start, {
    required this.centered,
  });

  final double min;
  final double step;
  final int count;
  final int start;
  final bool centered;

  double lb(int stop) =>
      mathRound((min + stop.clamp(0, count) * step) * 10) / 10.0;
}

/// Stops around [last]: 5 lb either side in tenths when it was weighed
/// within 3 days of [today], 25 lb in halves when older, and 80 to 400 lb
/// in whole pounds from 170 with no weigh-in at all.
WeighInScale weighInScale(BodyWeight? last, Day today) {
  if (last == null) return const WeighInScale(80, 1, 320, 90, centered: false);
  final recent = last.at.toLocalDate().compareTo(today.minusDays(3)) >= 0;
  final (span, step) = recent ? (5.0, 0.1) : (25.0, 0.5);
  final half = doubleToInt(span / step);
  final below = min(
    half,
    mathRound((last.lb - Commands.bodyWeightMin) * 10) ~/ mathRound(step * 10),
  );
  return WeighInScale(
    last.lb - below * step,
    step,
    below + half,
    below,
    centered: true,
  );
}

/// Today's weigh-in, which the Body weight step edits rather than adding a
/// second; null when none was logged today.
BodyWeight? todaysWeighIn(List<BodyWeight> weighIns, Day today) =>
    weighIns.lastOrNull?.at.toLocalDate() == today ? weighIns.last : null;
