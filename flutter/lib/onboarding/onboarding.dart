import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../app/app_model.dart';
import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../history/history_math.dart' show MuscleGroup;
import '../log/app_state.dart';
import '../log/builtins.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/plan_file.dart' show PlanProblem;
import '../log/time.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';
import '../settings_ui/body_goal.dart';
import '../settings_ui/day_planner.dart';
import '../settings_ui/program_builder.dart';
import '../settings_ui/setup_screen.dart' show programLifts, typedFiveRms;

/// The first-run setup's steps in the order they are asked:
/// each is saved under its name ([saved]) so a setup killed part way
/// resumes where it stood. Account, Goals and Program keep the Kotlin
/// enum's names. Your plan ([program]) is the last: it starts the first
/// workout or ends the setup for later.
enum OnboardingStep {
  account,
  level,
  goals,
  time,
  place,
  program;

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

  /// Whether the starting weights editor leads with the 5RM rows.
  bool get fiveRmsFirst => this == hacker;

  static Level? of(String? name) =>
      values.where((l) => l.name == name).firstOrNull;
}

/// How much time a week the user has: a span of days of training, lifting
/// or cardio, and a span of hours, neither shared with another option.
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

/// The plan for [level], [aim] and [time] at [place]:
/// its lifting and cardio days lie in [time]'s
/// days, and their minutes in [time]'s hours. Leaner adds cardio days; no
/// goal is a health mix of lifting and hard cardio. A Noob starts on the
/// Basic beginner routine or full body, a Hacker on 5/3/1; Stronger with
/// Less time is GZCLP twice a week below Hacker (Eric 2026-12-18). A
/// barbell program [place] lacks the gear for becomes the Basic beginner
/// routine where it has a barbell, else full body.
WeekPlan planFor(
  Level? level,
  Aim? aim,
  WeekTime time, [
  Place place = Place.gym,
]) {
  final plan = _table(level ?? Level.regular, aim, time);
  if (runsAt(plan.program, place)) return plan;
  return place.gear.contains(Equipment.barbell)
      ? (
          program: 'bbr',
          perWeek: plan.perWeek,
          cardioDays: plan.cardioDays,
          cardioMin: plan.cardioMin,
          hard: plan.hard,
        )
      : (
          program: 'full_body',
          perWeek: time == WeekTime.less ? 2 : time.most - plan.cardioDays,
          cardioDays: plan.cardioDays,
          cardioMin: plan.cardioMin,
          hard: plan.hard,
        );
}

/// The presets built on barbell lifts.
const barbellPrograms = {'gzclp', 'bbr', 'wendler', 'wendler_bbb'};

/// Whether [place] runs preset [id] as it is: a barbell program only where
/// the place has the gear for every exercise.
bool runsAt(String id, Place place) =>
    !barbellPrograms.contains(id) ||
    Programs.of(id).days.every(
      (d) => d.slots.every(
        (s) => fitsGear(const Builtins(), s.ex, {...place.gear}),
      ),
    );

WeekPlan _table(Level level, Aim? aim, WeekTime time) => switch ((
  level,
  aim,
  time,
)) {
  (Level.hacker, Aim.stronger, WeekTime.less) => _lift('wendler', 2),
  (Level.hacker, Aim.stronger, WeekTime.normal) => _lift('wendler', 4),
  (Level.hacker, Aim.stronger, WeekTime.more) => _mix(
    'wendler',
    4,
    1,
    30,
    hard: true,
  ),
  (_, Aim.stronger, WeekTime.less) => _lift('gzclp', 2),
  (_, Aim.stronger, WeekTime.normal) => _lift('gzclp', 4),
  (_, Aim.stronger, WeekTime.more) => _lift('gzclp', 5),
  (Level.hacker, Aim.bigger, WeekTime.less) => _lift('wendler_bbb', 2),
  (_, Aim.bigger, WeekTime.less) => _lift('full_body', 2),
  (Level.noob, Aim.bigger, WeekTime.normal) => _lift('full_body', 4),
  (_, Aim.bigger, WeekTime.normal) => _lift('upper_lower', 4),
  (_, Aim.bigger, WeekTime.more) => _lift('ppl', 6),
  (Level.noob, Aim.leaner, WeekTime.less) => _mix('bbr', 2, 1, 15),
  (Level.noob, Aim.leaner, WeekTime.normal) => _mix('bbr', 3, 1, 30),
  (Level.noob, Aim.leaner, WeekTime.more) => _mix('bbr', 3, 3, 35),
  (Level.hacker, Aim.leaner, WeekTime.less) => _mix('wendler_bbb', 2, 1, 20),
  (Level.hacker, Aim.leaner, WeekTime.normal) => _mix('wendler', 3, 1, 20),
  (Level.hacker, Aim.leaner, WeekTime.more) => _mix('wendler', 4, 1, 30),
  (_, Aim.leaner, WeekTime.less) => _mix('full_body', 2, 1, 30),
  (_, Aim.leaner, WeekTime.normal) => _mix('full_body', 3, 1, 30),
  (_, Aim.leaner, WeekTime.more) => _mix('upper_lower', 4, 2, 30),
  (Level.noob, null, WeekTime.less) => _mix('bbr', 2, 1, 15, hard: true),
  (Level.noob, null, WeekTime.normal) => _mix('bbr', 3, 1, 30, hard: true),
  (Level.noob, null, WeekTime.more) => _mix('bbr', 3, 3, 35, hard: true),
  (Level.hacker, null, WeekTime.less) => _mix(
    'wendler_bbb',
    2,
    1,
    20,
    hard: true,
  ),
  (Level.hacker, null, WeekTime.normal) => _mix(
    'wendler',
    3,
    1,
    20,
    hard: true,
  ),
  (Level.hacker, null, WeekTime.more) => _mix('wendler', 3, 3, 35, hard: true),
  (_, null, WeekTime.less) => _mix('full_body', 2, 1, 30, hard: true),
  (_, null, WeekTime.normal) => _mix('full_body', 2, 2, 25, hard: true),
  (_, null, WeekTime.more) => _mix('full_body', 3, 3, 35, hard: true),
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
/// [plan]'s and [place] can run (`BodyGoal.suggested`).
String otherProgram(Aim? aim, WeekPlan plan, [Place place = Place.gym]) => [
  ...BodyGoal.suggested(aim?.goal.name),
  'full_body',
  'upper_lower',
].firstWhere((id) => id != plan.program && runsAt(id, place));

/// How many times a week [program] at [perWeek] workouts trains each muscle
/// group it trains: the workouts a week divided by its days, times the days
/// that train the group.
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

/// The minutes a workout's warm-up takes.
const warmUpMin = 10;

/// The minutes a workout of [program] takes on average: [warmUpMin], then
/// each set's work (`Commands.topSetSec`) and the rest after it
/// (`Commands.restSec`).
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
/// finished, skipped, gone back from or left is a line in [log]. A setup
/// left part way is [paused] until Home's card [reopen]s it or [dismiss]es
/// it.
final class Onboarding extends ChangeNotifier {
  Onboarding(this.prefs, {required bool hasLog, StepLog? log})
    : log = log ?? StepLog(null),
      _step = resume(prefs, hasLog: hasLog) {
    if (_step case final s?) this.log.add(s, StepMark.shown, prefs);
  }

  /// [Prefs.onboarding] once the setup is over.
  static const done = 'done';

  /// The steps this phone asks. Account is left out where it would offer
  /// nothing: an iPhone without Google sign-in, which has no sync folder,
  /// unless the build offers [playData] there.
  static List<OnboardingStep> get steps => [
    for (final s in OnboardingStep.values)
      if (s != OnboardingStep.account ||
          hasGoogleSignIn ||
          hasSyncFolder ||
          playData)
        s,
  ];

  static bool playData = false;

  final Prefs prefs;
  final StepLog log;
  OnboardingStep? _step;
  var _sub = 0;

  /// How many screens [step] holds, at least one; Where do you train sets
  /// it to two at home.
  int Function(OnboardingStep step) screens = (_) => 1;

  /// Whether the last move went forward, so the next screen slides in from
  /// the side it lies on.
  var forward = true;

  /// The step on screen; null once the setup is over.
  OnboardingStep? get step => _step;

  /// The screen of [step] shown, from 0.
  int get sub => _sub;

  /// The step the setup was left on, for Home's "Finish setup" card.
  OnboardingStep? get paused => switch (prefs.setupLeft) {
    final n? => steps.where((s) => s.saved == n).firstOrNull,
    null => null,
  };

  void _go(OnboardingStep? to, int sub, {required bool ahead}) {
    final from = _step;
    forward = ahead;
    _step = to;
    _sub = sub;
    prefs.onboarding = to?.saved ?? done;
    if (to != null && to != from) log.add(to, StepMark.shown, prefs);
    notifyListeners();
  }

  int _screens(OnboardingStep s) => max(1, screens(s));

  /// Moves on from screen [sub] of [from], once: a second tap on a screen
  /// that already slid away does nothing. Past a step's last screen it is
  /// marked finished with its [answer], or [skipped]; past the last step
  /// the setup is over.
  void next(
    OnboardingStep from, {
    int sub = 0,
    bool skipped = false,
    String? answer,
  }) {
    if (_step != from || _sub != sub) return;
    if (sub + 1 < _screens(from)) return _go(from, sub + 1, ahead: true);
    log.add(
      from,
      skipped ? StepMark.skipped : StepMark.finished,
      prefs,
      answer: answer,
    );
    final i = steps.indexOf(from) + 1;
    if (i >= steps.length) return _end();
    _go(steps[i], 0, ahead: true);
  }

  /// The screen before: the step's previous screen, else the last screen of
  /// the step before, marked back. Nothing on the first.
  void back() {
    final s = _step;
    if (s == null) return;
    final i = steps.indexOf(s);
    if (_sub == 0 && i == 0) return;
    log.add(s, StepMark.back, prefs);
    if (_sub > 0) return _go(s, _sub - 1, ahead: false);
    _go(steps[i - 1], _screens(steps[i - 1]) - 1, ahead: false);
  }

  /// Leaves the setup part way, every answer kept, for Home's "Finish
  /// setup" card to resume on this step.
  void leave() {
    final s = _step;
    if (s == null) return;
    log.add(s, StepMark.left, prefs);
    prefs.setupLeft = s.saved;
    _go(null, 0, ahead: true);
  }

  /// Ends the setup for good from the step shown, marked finished with
  /// [answer]: a log restored on Account.
  void end(String answer) {
    if (_step case final s?) {
      log.add(s, StepMark.finished, prefs, answer: answer);
    }
    _end();
  }

  void _end() {
    prefs
      ..profileDue = true
      ..setupLeft = null;
    _go(null, 0, ahead: true);
  }

  /// Opens the setup again on the step it was left on.
  void reopen() {
    final s = paused;
    prefs.setupLeft = null;
    if (s != null) _go(s, 0, ahead: true);
  }

  /// Puts Home's "Finish setup" card away: the setup stays over.
  void dismiss() {
    prefs.setupLeft = null;
    notifyListeners();
  }

  /// The saved step, deciding on the first launch: an install with a log
  /// is done for good, a new one starts at the first step. Steps that
  /// left setup (Your body, Body weight, Reminders, Appearance) resume as
  /// done, those Your plan took in (Your days, Starting weights, Finish)
  /// on Your plan; any other name this version no longer has
  /// restarts the setup. A step resumes at its first screen.
  static OnboardingStep? resume(Prefs prefs, {required bool hasLog}) {
    final saved =
        prefs.onboarding ??
        (prefs.onboarding = hasLog ? done : steps.first.saved);
    if (cut.contains(saved)) prefs.onboarding = done;
    if (saved == done || cut.contains(saved)) return null;
    if (moved.contains(saved)) return OnboardingStep.program;
    return steps.where((s) => s.saved == saved).firstOrNull ?? steps.first;
  }

  /// Saved names of steps that left setup and resume as done.
  static const cut = {'Look', 'Body', 'BodyWeight', 'Reminders'};

  /// Saved names of steps Your plan took in, which resume on it.
  static const moved = {'Days', 'StartingWeights', 'Finish'};
}

/// What happened to a step: shown, finished, skipped, gone back from, left
/// (Leave setup), or, for a screen opened from a step, closed unkept.
enum StepMark { shown, finished, skipped, back, left, discarded }

/// One line per onboarding step shown, finished, skipped, gone back from or
/// left, so drop-off by step can be read back. A finished step
/// carries its answer's kind, a screen opened from a step its
/// `screen` name and `sub` screen; never a weight or a body number. It
/// lives in [file], beside the log and not in it: the Kotlin app reads any
/// new log type as undecodable. Past [cap] lines the oldest go. With no
/// file the lines stay in memory.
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

  void add(
    OnboardingStep step,
    StepMark mark,
    Prefs prefs, {
    String? answer,
    String? screen,
    int? sub,
  }) {
    final line = jsonEncode({
      'at': _clock().toUtc().toIso8601String(),
      'step': step.saved,
      'screen': ?screen,
      'sub': ?sub,
      'mark': mark.name,
      'answer': ?answer,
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

/// The setup's own log: the lines its answers would write, kept in
/// [Prefs.setupDraft] and written to the log only when the setup ends, with
/// the starting weights and 5RMs typed so far.
final class SetupDraft extends ChangeNotifier {
  SetupDraft(this.prefs)
    : _events = [
        for (final l in const LineSplitter().convert(prefs.setupDraft))
          if (LogCodec.decode(l) case final e?) e.event,
      ] {
    final saved = prefs.setupWeights;
    if (saved['weights'] case final Map<String, Object?> w) {
      for (final MapEntry(:key, :value) in w.entries) {
        if (value is int) weights[key] = value;
      }
    }
    if (saved['fiveRm'] case final Map<String, Object?> rm) {
      for (final l in Lift.values) {
        if (rm[l.id] case final String typed) fiveRms[l] = typed;
      }
    }
  }

  final Prefs prefs;
  final List<Event> _events;

  /// Starting weights changed by hand, by [Commands.weightKey].
  final weights = <String, int>{};

  /// The 5RMs typed, as typed.
  final fiveRms = <Lift, String>{};

  List<Event> get events => List.unmodifiable(_events);

  /// [log] with the setup's own lines after it.
  AppState over(AppState log) => fold(log, _events);

  void apply(List<Event> events) {
    if (events.isEmpty) return;
    _events.addAll(events);
    prefs.setupDraft = [
      for (final e in _events) LogCodec.encode(Entry(0, _at, e)),
    ].join('\n');
    notifyListeners();
  }

  void setWeight(String key, int weight) {
    weights[key] = weight;
    _saveWeights();
  }

  void setFiveRm(Lift lift, String typed) {
    fiveRms[lift] = typed;
    _saveWeights();
  }

  void _saveWeights() {
    prefs.setupWeights = {
      'weights': weights,
      'fiveRm': {for (final e in fiveRms.entries) e.key.id: e.value},
    };
    notifyListeners();
  }

  /// The 5RMs typed that parse, for the lifts [state]'s program uses.
  Map<Lift, int> typed(AppState state) =>
      typedFiveRms(fiveRms, programLifts(state)) ?? const {};

  /// What [slot] of [state]'s program starts at: its weight changed by
  /// hand, else from its lift's 5RM typed, else light; a 5/3/1 lift's
  /// supplemental sets at their share of the training max its top set
  /// starts from.
  int weightOf(AppState state, Slot slot) {
    final ex = state.exercise(slot);
    if ((slot.plan, ex.week) case (
      MaxPlan(top: false, :final percents),
      final week?,
    )) {
      for (final d in state.program.days) {
        for (final top in state.slots(state.program, d)) {
          if ((top.ex, top.plan)
              case (final ex, MaxPlan(top: true, percents: final ps))
              when ex == slot.ex) {
            return Wendler.share(
              Wendler.fromShare(weightOf(state, top), ps[week]),
              percents[week],
            );
          }
        }
      }
    }
    final rm = typed(state)[Lift.of(slot.ex)];
    return weights[Commands.weightKey(slot.ex, ex.tier)] ??
        (rm == null
            ? Commands.lightWeight(state, ex)
            : Commands.fromFiveRm(ex, rm));
  }

  /// The lines the setup ends with on [state], its own lines folded in:
  /// the program fitted to [place] and started at the weights shown, or,
  /// on a log already started, its exercises given their first weights.
  List<Event> finish(AppState state, Place place) {
    final fit = fitPlace(state, place).events;
    final plan = fold(state, fit);
    return [
      ...fit,
      ...plan.started
          ? Commands.lightWeights(plan)
          : Commands.startProgram(plan, typed(plan), {
              for (final d in plan.program.days)
                for (final s in plan.slots(plan.program, d))
                  Commands.weightKey(s.ex, plan.exercise(s).tier):
                      ?weights[Commands.weightKey(s.ex, plan.exercise(s).tier)],
            }),
    ];
  }

  void clear() {
    _events.clear();
    weights.clear();
    fiveRms.clear();
    prefs
      ..setupDraft = ''
      ..setupWeights = const {};
    notifyListeners();
  }

  /// Writes the setup's own lines to [model]'s log, with no program start,
  /// and forgets them: for a setup that will not be finished.
  static Future<void> flush(AppModel model) async {
    final draft = SetupDraft(model.prefs);
    if (draft._events.isNotEmpty) await model.apply(draft.events);
    draft.clear();
  }

  static final _at = Stamp(Day(2000, 1, 1), 0, 0);
}

/// [state] with [events] after it.
AppState fold(AppState state, List<Event> events) =>
    events.fold(state, (s, e) => s.apply(Entry(0, SetupDraft._at, e)));

/// [Place.values] by name; Gym when none was chosen.
Place placeOf(String? name) =>
    Place.values.where((p) => p.name == name).firstOrNull ?? Place.gym;

/// A program of the user's own made from [program]: "My" and its name, its
/// first letter lowered unless its first word is all capitals ("My GZCLP").
String myName(Program program) {
  final name = program.name;
  final word = name.split(' ').first;
  return word == word.toUpperCase()
      ? 'My $name'
      : 'My ${name[0].toLowerCase()}${name.substring(1)}';
}

/// [state]'s preset fitted to [place]'s equipment: each exercise it does
/// not allow swapped for the first that does for the same muscle (its main
/// muscles first, then the others) in the builder's order, and the whole
/// saved as a program of the user's own, in use. [swapped] maps a workout
/// id and exercise put in to the one it replaced. No lines when every
/// exercise fits, the program is the user's own, or it would be too long to
/// save.
({List<Event> events, Map<(String, String), String> swapped}) fitPlace(
  AppState state,
  Place place,
) {
  final program = state.program;
  final gear = {...place.gear};
  final b = state.builtins;
  final swapped = <(String, String), String>{};
  if (program.custom) return (events: const [], swapped: swapped);
  final days = [
    for (final d in programDraft(state, program.id).days)
      ProgramDay(d.id, d.title, () {
        final taken = {
          for (final s in d.slots)
            if (fitsGear(b, s.ex, gear)) s.ex,
        };
        return [
          for (final s in d.slots)
            if (taken.contains(s.ex))
              s
            else if ([
                      ...?b.targets(s.ex)?.primary,
                      ...?b.targets(s.ex)?.secondary,
                    ]
                    .expand(
                      (m) => offeredFor(
                        state,
                        BodyPart.of(m),
                        gear: gear,
                        focus: place.focus,
                        home: place.home,
                      ),
                    )
                    .where((id) => !taken.contains(id))
                    .firstOrNull
                case final to?)
              () {
                taken.add(to);
                swapped[(d.id, to)] = s.ex;
                return Slot(
                  to,
                  Tier.custom,
                  b.hold(to) ? Wave.hold : Wave.defaultWave,
                );
              }(),
        ];
      }()),
  ];
  if (swapped.isEmpty) return (events: const [], swapped: swapped);
  try {
    return (
      events: keepingWeek(
        state,
        Commands.saveProgram(
          state,
          Program('', myName(program), days, program.id),
          use: true,
        ),
      ),
      swapped: swapped,
    );
  } on PlanProblem {
    return (events: const [], swapped: const {});
  }
}

/// [events], which put a copy of [state]'s program in use, then the line
/// that keeps [state]'s workouts a week on it.
List<Event> keepingWeek(AppState state, List<Event> events) {
  final after = fold(state, events);
  return [
    ...events,
    ...Commands.chooseProgram(
      after,
      after.programId,
      perWeek: state.workoutsAWeek,
    ),
  ];
}
