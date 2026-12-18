import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/program.dart';
import '../engine/programs.dart';
import '../history/history_math.dart' show MuscleGroup;
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/kotlin.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';
import '../settings_ui/body_goal.dart';

/// The first-run setup's steps in the order they are asked (ADR 78, 86):
/// each is saved under its name ([saved]) so a setup killed part way
/// resumes where it stood. Account, Goals, Program and Starting weights keep
/// the Kotlin enum's names.
enum OnboardingStep {
  account,
  level,
  goals,
  time,
  program,
  days,
  startingWeights,
  finish;

  String get saved => name[0].toUpperCase() + name.substring(1);
}

/// How much the user has trained; it changes defaults only, never which
/// steps are asked (Eric 2026-12-16).
enum Level {
  noob(
    'Noob',
    0,
    'New to lifting, or back after a long break. We pick everything and '
        'show you how.',
  ),
  regular(
    'Regular',
    50,
    'You have trained for a few months and know the main lifts.',
  ),
  hacker(
    'Hacker',
    99,
    'Years of training. You know what you want, and we stay out of the way.',
  );

  const Level(this.label, this.lv, this.meaning);

  final String label;
  final int lv;
  final String meaning;

  /// Whether Starting weights leads with the 5RM rows.
  bool get fiveRmsFirst => this == hacker;

  static Level? of(String? name) =>
      values.where((l) => l.name == name).firstOrNull;
}

/// How much time a week the user has: a span of days of training, lifting
/// or cardio, and a span of hours, neither shared with another option
/// (`docs/formulas.md` section 28).
enum WeekTime {
  less('Less', 2, 3, 60, 90),
  normal('Normal', 4, 4, 120, 180),
  more('More', 5, 6, 210, 240);

  const WeekTime(this.label, this.fewest, this.most, this.least, this.longest);

  final String label;
  final int fewest;
  final int most;

  /// The fewest and the most minutes a week, each a whole half hour.
  final int least;
  final int longest;

  /// "5 to 6 days, 2.5 to 3 hours a week".
  String get line {
    String span(int lo, int hi) => lo == hi ? '$lo' : '$lo to $hi';
    String h(int min) => min % 60 == 0 ? '${min ~/ 60}' : '${min / 60}';
    final hours = least == longest
        ? 'about ${h(least)}'
        : '${h(least)} to ${h(longest)}';
    return '${span(fewest, most)} days, $hours '
        '${longest == 60 ? 'hour' : 'hours'} a week';
  }

  static WeekTime? of(String? name) =>
      values.where((t) => t.name == name).firstOrNull;
}

/// The setup's three goals, each saved as a [BodyGoal]; Leaner is a cut,
/// and a Recomp chosen in Settings shows as Leaner too.
enum Aim {
  stronger('Stronger', BodyGoal.stronger),
  bigger('Bigger', BodyGoal.bulk),
  leaner('Leaner', BodyGoal.loseWeight);

  const Aim(this.label, this.goal);

  final String label;
  final BodyGoal goal;

  /// The body goal saved when the user chose No goal, which no [BodyGoal]
  /// reads; null is a goal not chosen yet.
  static const none = 'none';

  static Aim? of(String? goal) => switch (BodyGoal.of(goal)) {
    BodyGoal.stronger => stronger,
    BodyGoal.bulk => bigger,
    BodyGoal.loseWeight || BodyGoal.recomp => leaner,
    null => null,
  };
}

/// The preset suggested for a goal and time, the workouts a week it runs
/// at, and the cardio days a week it adds beside them, each [cardioMin]
/// minutes long and [hard] (vigorous) or not.
typedef WeekPlan = ({
  String program,
  int perWeek,
  int cardioDays,
  int cardioMin,
  bool hard,
});

WeekPlan _lift(String program, int perWeek) => (
  program: program,
  perWeek: perWeek,
  cardioDays: 0,
  cardioMin: 0,
  hard: false,
);

WeekPlan _mix(
  String program,
  int perWeek,
  int days,
  int min, {
  bool hard = false,
}) => (
  program: program,
  perWeek: perWeek,
  cardioDays: days,
  cardioMin: min,
  hard: hard,
);

/// The plan for [aim] and [time] (`docs/formulas.md` sections 22 and 28):
/// its lifting and cardio days lie in [time]'s days, and their minutes in
/// [time]'s hours. Leaner adds one cardio day; no goal is a health mix of
/// lifting and hard cardio.
WeekPlan planFor(Aim? aim, WeekTime time) => switch ((aim, time)) {
  (Aim.stronger, WeekTime.less) => _lift('gzclp', 2),
  (Aim.stronger, WeekTime.normal) => _lift('gzclp', 4),
  (Aim.stronger, WeekTime.more) => _lift('gzclp', 5),
  (Aim.bigger, WeekTime.less) => _lift('full_body', 2),
  (Aim.bigger, WeekTime.normal) => _lift('upper_lower', 4),
  (Aim.bigger, WeekTime.more) => _lift('ppl', 6),
  (Aim.leaner, WeekTime.less) => _mix('full_body', 2, 1, 30),
  (Aim.leaner, WeekTime.normal) => _mix('full_body', 3, 1, 30),
  (Aim.leaner, WeekTime.more) => _mix('upper_lower', 5, 1, 30),
  (null, WeekTime.less) => _mix('full_body', 2, 1, 30, hard: true),
  (null, WeekTime.normal) => _mix('full_body', 2, 2, 25, hard: true),
  (null, WeekTime.more) => _mix('full_body', 3, 3, 30, hard: true),
};

/// [plan]'s cardio minutes a week.
int cardioMinutes(WeekPlan plan) => plan.cardioDays * plan.cardioMin;

/// The minutes a week [program] at [perWeek] workouts lifts, to the 5
/// minutes.
int liftingMinutes(AppState state, Program program, int perWeek) =>
    mathRound(perWeek * workoutMinutes(state, program) / 5) * 5;

/// The workouts a week [program] runs at in [time] beside [plan]'s cardio:
/// of the days [time] leaves for lifting, the count whose week, to the half
/// hour, lies nearest [time]'s hours, and on a tie nearest [program]'s own.
int daysFor(AppState state, Program program, WeekTime time, WeekPlan plan) {
  int off(int n) {
    final total = liftingMinutes(state, program, n) + cardioMinutes(plan);
    final week = (total / 30).round();
    return max(0, max(time.least - week * 30, week * 30 - time.longest));
  }

  final own = program.workoutsAWeek;
  final fewest = max(1, time.fewest - plan.cardioDays);
  return [for (var n = fewest; n <= time.most - plan.cardioDays; n++) n].reduce(
    (a, b) => off(a) != off(b)
        ? (off(a) < off(b) ? a : b)
        : ((a - own).abs() <= (b - own).abs() ? a : b),
  );
}

/// The plan's other choice: the goal's first suggested preset that is not
/// [plan]'s (`BodyGoal.suggested`).
String otherProgram(Aim? aim, WeekPlan plan) =>
    BodyGoal.suggested(aim?.goal.name).firstWhere((id) => id != plan.program);

/// How many times a week [program] at [perWeek] workouts trains each muscle
/// group it trains: the workouts a week divided by its days, times the days
/// that train the group (`docs/formulas.md` section 22).
Map<MuscleGroup, double> timesAWeek(
  AppState state,
  Program program,
  int perWeek,
) {
  final days = <MuscleGroup, int>{};
  for (final d in program.days) {
    final groups = {
      for (final s in state.slots(program, d))
        for (final m in state.builtins.targets(s.ex)?.primary ?? const [])
          MuscleGroup.ofMuscle(m),
    };
    for (final g in groups) {
      days[g] = (days[g] ?? 0) + 1;
    }
  }
  return {
    for (final MapEntry(:key, :value) in days.entries)
      key: perWeek * value / program.days.length,
  };
}

/// [timesAWeek]'s fact for the plan in whole sessions: the fewest and the
/// most times any muscle group but the core is trained in one week, so 1.5
/// a week reads as 1 to 2, and a group not trained every week as "up to".
String timesAWeekLine(AppState state, Program program, int perWeek) {
  final times = [
    for (final MapEntry(:key, :value) in timesAWeek(
      state,
      program,
      perWeek,
    ).entries)
      if (key != MuscleGroup.core) value,
  ]..sort();
  final lo = (times.first + 1e-9).floor();
  final hi = (times.last - 1e-9).ceil();
  final word = hi == 1 ? 'time' : 'times';
  return switch (lo) {
    0 => 'Each muscle up to $hi $word a week',
    _ when lo == hi => 'Each muscle $lo $word a week',
    _ => 'Each muscle $lo to $hi times a week',
  };
}

/// The minutes a workout's warm-up takes (`docs/formulas.md` section 28).
const warmUpMin = 10;

/// The minutes a workout of [program] takes on average: [warmUpMin], then
/// each set's work (`Commands.topSetSec`) and the rest after it
/// (`Commands.restSec`) (`docs/formulas.md` section 28).
int workoutMinutes(AppState state, Program program) {
  var sec = 0;
  for (final d in program.days) {
    for (final s in state.slots(program, d)) {
      final scheme = Schemes.of(s.tier).first;
      final sets = s.wave?.sets ?? scheme.sets;
      final reps = s.wave?.reps.first ?? scheme.reps;
      final rest =
          Commands.restSec(s.tier, reps, const {}) ?? s.tier.defaultRestSec;
      sec += sets * (Commands.topSetSec + rest);
    }
  }
  return warmUpMin + mathRound(sec / program.days.length / 60);
}

/// Where the first-run setup stands, kept in [prefs] as it changes, as
/// `Onboarding` in `ui/Onboarding.kt`: only an install whose log has no
/// program start is shown it, and the first launch decides. A step may hold
/// several screens ([screens]); [sub] is the one shown. Each step shown,
/// finished, skipped or left is a line in [log].
final class Onboarding extends ChangeNotifier {
  Onboarding(this.prefs, {required bool hasLog, StepLog? log})
    : log = log ?? StepLog(null),
      _step = resume(prefs, hasLog: hasLog) {
    if (_step case final s?) this.log.add(s, StepMark.shown, prefs);
  }

  /// [Prefs.onboarding] once the setup is over.
  static const done = 'done';

  /// The steps this phone asks. Account is left out where it would offer
  /// nothing: an iPhone without Google sign-in, which has no sync folder.
  static List<OnboardingStep> get steps => [
    for (final s in OnboardingStep.values)
      if (s != OnboardingStep.account || hasGoogleSignIn || hasSyncFolder) s,
  ];

  final Prefs prefs;
  final StepLog log;
  OnboardingStep? _step;
  var _sub = 0;

  /// How many screens [step] holds, at least one; the Your days step sets
  /// it to its planner's.
  int Function(OnboardingStep step) screens = (_) => 1;

  /// Whether the last move went forward, so the next screen slides in from
  /// the side it lies on.
  var forward = true;

  /// The step on screen; null once the setup is over.
  OnboardingStep? get step => _step;

  /// The screen of [step] shown, from 0.
  int get sub => _sub;

  void _go(OnboardingStep? to, int sub, {required bool ahead}) {
    final from = _step;
    forward = ahead;
    _step = to;
    _sub = sub;
    prefs.onboarding = to?.saved ?? done;
    if (to == null && from != null) prefs.profileDue = true;
    if (to != null && to != from) log.add(to, StepMark.shown, prefs);
    notifyListeners();
  }

  int _screens(OnboardingStep s) => max(1, screens(s));

  /// Moves on from screen [sub] of [from], once: a second tap on a screen
  /// that already slid away does nothing. Past a step's last screen it is
  /// marked finished, or [skipped].
  void next(OnboardingStep from, {int sub = 0, bool skipped = false}) {
    if (_step != from || _sub != sub) return;
    if (sub + 1 < _screens(from)) return _go(from, sub + 1, ahead: true);
    log.add(from, skipped ? StepMark.skipped : StepMark.finished, prefs);
    final i = steps.indexOf(from) + 1;
    _go(i < steps.length ? steps[i] : null, 0, ahead: true);
  }

  /// The screen before: the step's previous screen, else the last screen of
  /// the step before. Nothing on the first.
  void back() {
    final s = _step;
    if (s == null) return;
    if (_sub > 0) return _go(s, _sub - 1, ahead: false);
    final i = steps.indexOf(s);
    if (i > 0) _go(steps[i - 1], _screens(steps[i - 1]) - 1, ahead: false);
  }

  /// Ends the setup for good, finished or left part way; every answer
  /// already given stays.
  void leave() {
    if (_step case final s?) log.add(s, StepMark.left, prefs);
    _go(null, 0, ahead: true);
  }

  /// The saved step, deciding on the first launch: an install with a log
  /// is done for good, a new one starts at the first step. Steps that
  /// came after Starting weights and left setup (Your body, Body weight,
  /// Reminders, Appearance) resume as done (ADR 78, 86); any other name this
  /// version no longer has restarts the setup (ADR 29). A step resumes at
  /// its first screen.
  static OnboardingStep? resume(Prefs prefs, {required bool hasLog}) {
    final saved =
        prefs.onboarding ??
        (prefs.onboarding = hasLog ? done : steps.first.saved);
    if (cut.contains(saved)) prefs.onboarding = done;
    if (saved == done || cut.contains(saved)) return null;
    return steps.where((s) => s.saved == saved).firstOrNull ?? steps.first;
  }

  /// Saved names of steps that left setup and resume as done.
  static const cut = {'Look', 'Body', 'BodyWeight', 'Reminders'};
}

/// What happened to a step: shown, finished, skipped, or left (Leave setup).
enum StepMark { shown, finished, skipped, left }

/// One line per onboarding step shown, finished, skipped or left, so drop-off
/// by step can be read back (ADR 86). It lives in [file], beside the log and
/// not in it: the Kotlin app reads any new log type as undecodable. Past
/// [cap] lines the oldest go. With no file the lines stay in memory.
final class StepLog {
  StepLog(this.file, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const name = 'onboarding_steps.jsonl';
  static const cap = 300;

  final File? file;
  final DateTime Function() _clock;
  final _lines = <String>[];
  var _read = false;

  /// The lines written so far, oldest first.
  List<String> get lines => List.unmodifiable(_lines);

  void add(OnboardingStep step, StepMark mark, Prefs prefs) {
    final line = jsonEncode({
      'at': _clock().toUtc().toIso8601String(),
      'step': step.saved,
      'mark': mark.name,
      'level': ?prefs.level,
    });
    _write = _write.then((_) => _append(line));
  }

  Future<void> _write = Future.value();

  /// Every line written so far is on disk.
  Future<void> get flushed => _write;

  Future<void> _append(String line) async {
    final f = file;
    if (!_read && f != null && await f.exists()) {
      _lines.insertAll(0, await f.readAsLines());
    }
    _read = true;
    _lines.add(line);
    final over = _lines.length - cap;
    if (over > 0) _lines.removeRange(0, over);
    if (f == null) return;
    if (over > 0) {
      await f.writeAsString('${_lines.join('\n')}\n', flush: true);
    } else {
      await f.writeAsString('$line\n', mode: FileMode.append, flush: true);
    }
  }
}
