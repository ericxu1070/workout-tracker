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
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';
import '../settings_ui/body_goal.dart';
import '../settings_ui/day_planner.dart';
import '../settings_ui/program_builder.dart';
import '../settings_ui/setup_screen.dart' show programLifts, typedFiveRms;

/// The first-run setup's steps in the order they are asked (ADR 78, 86):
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

/// How much time a week the user has for lifting: a span of workouts.
enum WeekTime {
  less('Less', 2, 3),
  normal('Normal', 3, 4),
  more('More', 5, 6);

  const WeekTime(this.label, this.fewest, this.most);

  final String label;
  final int fewest;
  final int most;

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
/// at, and whether the week holds the cardio goal too.
typedef WeekPlan = ({String program, int perWeek, bool cardio});

/// The plan for [aim] (none: as Bigger) and [time], by sessions a week per
/// muscle (`docs/formulas.md` sections 22 and 28).
WeekPlan planFor(Aim? aim, WeekTime time) => switch ((aim, time)) {
  (Aim.stronger, WeekTime.less) => (
    program: 'gzclp',
    perWeek: 3,
    cardio: false,
  ),
  (Aim.stronger, WeekTime.normal) => (
    program: 'gzclp',
    perWeek: 4,
    cardio: false,
  ),
  (Aim.stronger, WeekTime.more) => (
    program: 'gzclp',
    perWeek: 5,
    cardio: false,
  ),
  (Aim.leaner, WeekTime.less) => (
    program: 'full_body',
    perWeek: 3,
    cardio: false,
  ),
  (Aim.leaner, WeekTime.normal) => (
    program: 'full_body',
    perWeek: 3,
    cardio: true,
  ),
  (Aim.leaner, WeekTime.more) => (
    program: 'upper_lower',
    perWeek: 4,
    cardio: true,
  ),
  (_, WeekTime.less) => (program: 'full_body', perWeek: 3, cardio: false),
  (_, WeekTime.normal) => (program: 'upper_lower', perWeek: 4, cardio: false),
  (_, WeekTime.more) => (program: 'ppl', perWeek: 6, cardio: false),
};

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

/// [timesAWeek]'s fact for the plan: the fewest and the most times a week
/// any muscle group but the core is trained.
String timesAWeekLine(AppState state, Program program, int perWeek) {
  final times = [
    for (final MapEntry(:key, :value) in timesAWeek(
      state,
      program,
      perWeek,
    ).entries)
      if (key != MuscleGroup.core) value,
  ]..sort();
  String n(double x) =>
      x == x.roundToDouble() ? '${x.toInt()}' : x.toStringAsFixed(1);
  final (lo, hi) = (n(times.first), n(times.last));
  return lo == hi
      ? 'Each muscle $lo ${lo == '1' ? 'time' : 'times'} a week'
      : 'Each muscle $lo to $hi times a week';
}

/// The minutes a workout of [program] takes on average: each set's work
/// (`Commands.topSetSec`) and the rest after it (`Commands.restSec`), warm-up
/// sets left out (`docs/formulas.md` section 28).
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
  return mathRound(sec / program.days.length / 60);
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
  /// nothing: an iPhone without Google sign-in, which has no sync folder.
  static List<OnboardingStep> get steps => [
    for (final s in OnboardingStep.values)
      if (s != OnboardingStep.account || hasGoogleSignIn || hasSyncFolder) s,
  ];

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
  /// on Your plan (ADR 78, 86); any other name this version no longer has
  /// restarts the setup (ADR 29). A step resumes at its first screen.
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
/// left, so drop-off by step can be read back (ADR 86). A finished step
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

/// The setup's own log (ADR 78): the lines its answers would write, kept in
/// [Prefs.setupDraft] and written to the log only when the setup ends, with
/// the starting weights and 5RMs typed so far.
final class SetupDraft extends ChangeNotifier {
  SetupDraft(this.prefs)
    : _events = [
        for (final l in const LineSplitter().convert(prefs.setupDraft))
          if (LogCodec.decode(l) case final e?) e.event,
      ] {
    if (prefs.setupWeights.isEmpty) return;
    final {'weights': Map w, 'fiveRm': Map rm} =
        jsonDecode(prefs.setupWeights) as Map<String, dynamic>;
    weights.addAll(w.cast<String, int>());
    for (final MapEntry(:key, :value) in rm.cast<String, String>().entries) {
      if (Lift.values.where((l) => l.id == key).firstOrNull case final l?) {
        fiveRms[l] = value;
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
    prefs.setupWeights = jsonEncode({
      'weights': weights,
      'fiveRm': {for (final e in fiveRms.entries) e.key.id: e.value},
    });
    notifyListeners();
  }

  /// The 5RMs typed that parse, for the lifts [state]'s program uses.
  Map<Lift, int> typed(AppState state) =>
      typedFiveRms(fiveRms, programLifts(state)) ?? const {};

  /// What [slot] of [state]'s program starts at: its weight changed by
  /// hand, else from its lift's 5RM typed, else light.
  int weightOf(AppState state, Slot slot) {
    final ex = state.exercise(slot);
    final rm = typed(state)[Lift.of(slot.ex)];
    return weights[Commands.weightKey(slot.ex, ex.tier)] ??
        (rm == null
            ? Commands.firstWeight(state.builtins, slot.ex)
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
      ..setupWeights = '';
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

/// A program of the user's own made from [program]: "My" and its name.
String myName(Program program) =>
    'My ${program.name[0].toLowerCase()}${program.name.substring(1)}';

/// [state]'s preset fitted to [place]'s equipment: each exercise it does
/// not allow swapped for the first that does for the same muscle (its main
/// muscles first, then the others) in the builder's order, and the whole
/// saved as a program of the user's own, in use. [swapped] maps a workout
/// id and exercise put in to the one it replaced. No lines when every
/// exercise fits, or the program is the user's own.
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
  return (
    events: Commands.saveProgram(
      state,
      Program('', myName(program), days, program.id),
      use: true,
    ),
    swapped: swapped,
  );
}
