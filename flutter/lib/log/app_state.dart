import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import 'body_weight.dart';
import 'builtins.dart';
import 'deleted.dart';
import 'events.dart';
import 'kotlin.dart';
import 'load.dart';
import 'remap.dart';
import 'stats.dart';
import 'strength_state.dart';
import 'time.dart';

typedef SetKey = ({String exercise, Tier tier, int setIndex});

final class LoggedSet {
  const LoggedSet(this.event, this.ts);

  final SetLogged event;
  final Stamp ts;
}

final class ActiveSession {
  const ActiveSession(
    this.id,
    this.program,
    this.day,
    this.startedAt,
    this.sets, {
    this.swaps = const {},
    this.held = const {},
    this.clock = true,
  });

  final String id;
  final Program program;
  final ProgramDay day;
  final Stamp startedAt;
  final Map<SetKey, LoggedSet> sets;
  final Map<(String, Tier), String> swaps;

  /// Every exercise each swapped slot has held this workout, latest last.
  final Map<(String, Tier), List<String>> held;
  final bool clock;

  ActiveSession copyWith({
    Map<SetKey, LoggedSet>? sets,
    Map<(String, Tier), String>? swaps,
    Map<(String, Tier), List<String>>? held,
  }) => ActiveSession(
    id,
    program,
    day,
    startedAt,
    sets ?? this.sets,
    swaps: swaps ?? this.swaps,
    held: held ?? this.held,
    clock: clock,
  );

  /// The key of [ex]'s set [setIndex] as its slot logged it: its own, or one
  /// a swap kept from an exercise the slot held before; its own when none.
  SetKey keyAt(Exercise ex, int setIndex) {
    final SetKey own = (exercise: ex.id, tier: ex.tier, setIndex: setIndex);
    if (sets.containsKey(own)) return own;
    for (final id
        in held[(ex.swappedFrom ?? ex.id, ex.tier)]?.reversed ??
            const <String>[]) {
      final SetKey k = (exercise: id, tier: ex.tier, setIndex: setIndex);
      if (sets.containsKey(k)) return k;
    }
    return own;
  }

  LoggedSet? at(Exercise ex, int setIndex) => sets[keyAt(ex, setIndex)];
}

final class SessionRecord {
  const SessionRecord(
    this.id,
    this.program,
    this.day,
    this.startedAt,
    this.durationSec,
    this.sets, {
    this.setTimes = const [],
    this.clock = true,
    this.swaps = const {},
  });

  final String id;
  final Program program;
  final ProgramDay day;
  final Stamp startedAt;
  final int durationSec;
  final List<SetLogged> sets;
  final List<Stamp> setTimes;
  final bool clock;

  /// What each swapped slot held when the workout ended.
  final Map<(String, Tier), String> swaps;

  bool get top => sets.any((s) => s.sets != null);
  bool get quick => !clock && !top;
  String get title => quick ? 'Quick log' : day.title;

  Map<(String, String, int), int> get setGaps {
    final gaps = <(String, String, int), int>{};
    final n = sets.length < setTimes.length ? sets.length : setTimes.length;
    for (var i = 0; i < n; i++) {
      final s = sets[i];
      gaps[(s.exercise, s.tier, s.setIndex)] = Stamp.secondsBetween(
        i == 0 ? startedAt : setTimes[i - 1],
        setTimes[i],
      );
    }
    return gaps;
  }

  SessionRecord without(SetCleared c) {
    final keep = [
      for (var i = 0; i < sets.length; i++)
        if (!(sets[i].exercise == c.exercise &&
            sets[i].tier == c.tier &&
            sets[i].setIndex == c.setIndex))
          i,
    ];
    return copyWith(
      sets: [for (final i in keep) sets[i]],
      setTimes: [
        for (final i in keep)
          if (i < setTimes.length) setTimes[i],
      ],
    );
  }

  int? get afterLastSet {
    final last = maxWithOrNull(setTimes, (a, b) => a.compareTo(b));
    if (last == null) return null;
    final gap = Stamp.secondsBetween(last, startedAt.plusSeconds(durationSec));
    return gap < 0 ? 0 : gap;
  }

  SessionRecord copyWith({
    Stamp? startedAt,
    int? durationSec,
    List<SetLogged>? sets,
    List<Stamp>? setTimes,
  }) => SessionRecord(
    id,
    program,
    day,
    startedAt ?? this.startedAt,
    durationSec ?? this.durationSec,
    sets ?? this.sets,
    setTimes: setTimes ?? this.setTimes,
    clock: clock,
    swaps: swaps,
  );
}

final class CardioRun {
  const CardioRun(this.id, this.activity, this.name, this.startedAt);

  final String id;
  final String activity;
  final String name;
  final Stamp startedAt;
}

final class Cardio {
  const Cardio(
    this.id,
    this.activity,
    this.name,
    this.startedAt,
    this.durationSec, {
    this.distanceM,
    this.rpe,
    this.notes,
  });

  final String id;
  final String activity;
  final String name;
  final Stamp startedAt;
  final int durationSec;
  final int? distanceM;
  final double? rpe;
  final String? notes;
}

extension OneOffSet on OneOff {
  SetLogged asSet(Builtins builtins) => SetLogged(
    sessionId: id,
    exercise: exercise,
    tier: Tier.custom.id,
    stage: '',
    setIndex: setIndex,
    targetReps: actualReps,
    actualReps: actualReps,
    targetWeight: 0,
    weight: weight,
    amrap: false,
    addedLb: addedLb,
    bodyweightLb: bodyweightLb,
    left: left,
    right: right,
    seconds: seconds,
    targetSeconds: seconds,
    maxAttempt: maxAttempt,
  ).asHold(builtins);
}

extension SetOneOff on SetLogged {
  OneOff asOneOff() => OneOff(
    id: sessionId,
    exercise: exercise,
    setIndex: setIndex,
    actualReps: actualReps,
    weight: weight,
    addedLb: addedLb,
    bodyweightLb: bodyweightLb,
    left: left,
    right: right,
    seconds: seconds,
    maxAttempt: maxAttempt,
  );
}

extension CardioOf on CardioLogged {
  Cardio toCardio() => Cardio(
    entryId,
    activity,
    name,
    Stamp.parse(startedAt),
    durationSec,
    distanceM: distanceM,
    rpe: rpe,
    notes: notes,
  );
}

final class Exercise {
  const Exercise(
    this.id,
    this.name,
    this.tier,
    this.scheme,
    this.weight, {
    this.week,
    this.swappedFrom,
    this.wave,
    this.plan,
  });

  final String id;
  final String name;
  final Tier tier;
  final Scheme scheme;
  final int? weight;
  final int? week;
  final String? swappedFrom;
  final Wave? wave;
  final Plan? plan;

  (String, Tier) get key => (id, tier);
  String? get stateKey => Slot(id, tier, wave, plan).stateKey;
  List<Scheme> get weeks => wave?.weeks ?? Cycle.weeks;
}

extension ProgramOf on ProgramDefine {
  Program toProgram() => Program(
    program,
    name,
    [
      for (final d in days)
        ProgramDay(d.day, d.title, [
          for (final s in d.exercises)
            Slot(
              s.exercise,
              Tier.custom,
              Wave(s.sets, s.reps),
              switch (s.plan) {
                final p?
                    when s.reps.isNotEmpty &&
                        Plans.valid(p, s.reps.first, Wave.repsMax) =>
                  p,
                _ => null,
              },
            ),
        ]),
    ],
    from,
    weekdays,
  );
}

extension DefineOf on Program {
  ProgramDefine toDefine() => ProgramDefine(
    program: id,
    name: name,
    from: from!,
    days: [
      for (final d in days)
        SplitDay(
          day: d.id,
          title: d.title,
          exercises: [
            for (final s in d.slots)
              SplitSlot(
                exercise: s.ex,
                sets: s.wave!.sets,
                reps: s.wave!.reps,
                plan: s.plan,
              ),
          ],
        ),
    ],
    weekdays: weekdays,
  );
}

extension RoutineOf on StretchRoutineDefine {
  StretchRoutine toRoutine() => StretchRoutine(routine, name, '', '', [
    for (final m in moves)
      if (StretchMoves.of(m.move) case final move?
          when StretchRoutines.holdInRange(m.holdSec))
        move.copyWith(holdSec: m.holdSec),
  ], custom: true);
}

extension RoutineDefine on StretchRoutine {
  StretchRoutineDefine toDefine() => StretchRoutineDefine(
    routine: id,
    name: name,
    moves: [
      for (final m in moves) StretchRoutineMove(move: m.id, holdSec: m.holdSec),
    ],
  );
}

const _keep = Object();

final _catalogMoves = {for (final m in Catalog.all) m.id: m};

/// Where a [Plan] exercise stands beyond its weight: the reps it aims for
/// and the week its weight last changed.
typedef PlanMark = ({int reps, int week});

/// Presets that shipped after users could name programs of their own, so an
/// older log may define a program with one of these IDs. Every later preset
/// has a hyphen in its ID, which a user's program never gets.
const _latePresets = {'bbr', 'wendler', 'wendler_bbb'};

final class AppState {
  AppState({
    this.fiveRm = const {},
    this.programId = Programs.gzclp,
    Map<String, Move>? moves,
    this.increments = const Increments(),
    this.gz = const {},
    this.cycle = const {},
    this.custom = const {},
    this.planMarks = const {},
    this.customPrograms = const {},
    this.perWeek = const {},
    this.dayLists = const {},
    this.next = const {},
    this.active,
    this.sessions = const [],
    this.oneOffs = const {},
    this.bodyWeights = const {},
    this.cardio = const {},
    this.cardioActive,
    this.exerciseMeta = const {},
    this.stretches = const {},
    this.customStretches = const {},
    this.water = const {},
    this.foodEstimates = const {},
    this.strength = const StrengthState(),
    this.remappedFrom = const {},
    this.builtins = const Builtins(),
    this.lastSeq = 0,
  }) : moves = moves ?? _catalogMoves;

  final Map<String, int> fiveRm;
  final String programId;
  final Map<String, Move> moves;
  final Increments increments;
  final Map<(String, Tier), LiftState> gz;
  final Map<String, CycleState> cycle;
  final Map<(String, String), CycleState> custom;
  final Map<(String, String), PlanMark> planMarks;
  final Map<String, Program> customPrograms;

  /// The workouts a week planned for a program, by its id, where a
  /// `program` line set them.
  final Map<String, int> perWeek;
  final Map<(String, String), List<String>> dayLists;
  final Map<String, String> next;
  final ActiveSession? active;
  final List<SessionRecord> sessions;
  final Map<String, SessionRecord> oneOffs;
  final Map<String, BodyWeight> bodyWeights;
  final Map<String, Cardio> cardio;
  final CardioRun? cardioActive;
  final Map<String, ExerciseMeta> exerciseMeta;
  final Map<String, StretchLogged> stretches;
  final Map<String, StretchRoutine> customStretches;
  final Map<String, WaterLogged> water;
  final Map<String, FoodEstimate> foodEstimates;
  final StrengthState strength;
  final Set<String> remappedFrom;
  final Builtins builtins;
  final int lastSeq;

  AppState copyWith({
    Map<String, int>? fiveRm,
    String? programId,
    Map<String, Move>? moves,
    Increments? increments,
    Map<(String, Tier), LiftState>? gz,
    Map<String, CycleState>? cycle,
    Map<(String, String), CycleState>? custom,
    Map<(String, String), PlanMark>? planMarks,
    Map<String, Program>? customPrograms,
    Map<String, int>? perWeek,
    Map<(String, String), List<String>>? dayLists,
    Map<String, String>? next,
    Object? active = _keep,
    List<SessionRecord>? sessions,
    Map<String, SessionRecord>? oneOffs,
    Map<String, BodyWeight>? bodyWeights,
    Map<String, Cardio>? cardio,
    Object? cardioActive = _keep,
    Map<String, ExerciseMeta>? exerciseMeta,
    Map<String, StretchLogged>? stretches,
    Map<String, StretchRoutine>? customStretches,
    Map<String, WaterLogged>? water,
    Map<String, FoodEstimate>? foodEstimates,
    StrengthState? strength,
    Set<String>? remappedFrom,
    Builtins? builtins,
    int? lastSeq,
  }) => AppState(
    fiveRm: fiveRm ?? this.fiveRm,
    programId: programId ?? this.programId,
    moves: moves ?? this.moves,
    increments: increments ?? this.increments,
    gz: gz ?? this.gz,
    cycle: cycle ?? this.cycle,
    custom: custom ?? this.custom,
    planMarks: planMarks ?? this.planMarks,
    customPrograms: customPrograms ?? this.customPrograms,
    perWeek: perWeek ?? this.perWeek,
    dayLists: dayLists ?? this.dayLists,
    next: next ?? this.next,
    active: identical(active, _keep) ? this.active : active as ActiveSession?,
    sessions: sessions ?? this.sessions,
    oneOffs: oneOffs ?? this.oneOffs,
    bodyWeights: bodyWeights ?? this.bodyWeights,
    cardio: cardio ?? this.cardio,
    cardioActive: identical(cardioActive, _keep)
        ? this.cardioActive
        : cardioActive as CardioRun?,
    exerciseMeta: exerciseMeta ?? this.exerciseMeta,
    stretches: stretches ?? this.stretches,
    customStretches: customStretches ?? this.customStretches,
    water: water ?? this.water,
    foodEstimates: foodEstimates ?? this.foodEstimates,
    strength: strength ?? this.strength,
    remappedFrom: remappedFrom ?? this.remappedFrom,
    builtins: builtins ?? this.builtins,
    lastSeq: lastSeq ?? this.lastSeq,
  );

  bool get started => fiveRm.isNotEmpty;
  Program get program => programOf(programId);

  /// The workouts a week the program in use plans: the number the user
  /// chose for it, else its own (`Program.workoutsAWeek`).
  int get workoutsAWeek => perWeek[programId] ?? program.workoutsAWeek;
  ProgramDay get nextDay => rotation(program, next[programId]).first;

  Program programOf(String id) => customPrograms[id] ?? Programs.of(id);

  /// The presets to choose from: all but one whose ID a program of the user's
  /// own has.
  List<Program> get presets => [
    for (final p in Programs.all)
      if (!customPrograms.containsKey(p.id)) p,
  ];

  List<SessionRecord> get records => oneOffs.isEmpty
      ? sessions
      : sortedWith([
          ...sessions,
          ...oneOffs.values,
        ], (a, b) => a.startedAt.compareTo(b.startedAt));

  /// Finished workouts, oldest first: every session but a quick log, which
  /// the README says is not a workout.
  List<SessionRecord> get workouts => [
    for (final s in sessions)
      if (!s.quick) s,
  ];

  List<ProgramDay> rotation(Program p, String? dayId) {
    final found = p.days.indexWhere((d) => d.id == dayId);
    final i = found < 0 ? 0 : found;
    final order = [...p.days.skip(i), ...p.days.take(i)];
    final live = [
      for (final d in order)
        if (slots(p, d).isNotEmpty) d,
    ];
    return live.isEmpty ? order : live;
  }

  CycleState? cycleState(String ex, Wave? wave) =>
      wave == null ? cycle[ex] : custom[(ex, wave.key)];

  String name(String id) => moves[id]?.name ?? id;

  int step(String id) {
    if (builtins.hold(id)) return 0;
    final s = increments.step(moves[id]?.lower ?? false);
    return isAssisted(id, exerciseMeta[id]) ? i32(-s) : s;
  }

  int planDelta(String id, Plan plan) {
    final lb = switch (plan) {
      WeightPlan(:final lb) => lb,
      RepsPlan(:final lb) => lb,
      LinearPlan(:final lb) => lb,
      KeepPlan() || MaxPlan() => 0,
    };
    return isAssisted(id, exerciseMeta[id]) ? i32(-lb) : lb;
  }

  int bump(String id) {
    final b = increments.cycleBump;
    return isAssisted(id, exerciseMeta[id]) ? i32(-b) : b;
  }

  List<Slot> slots(Program program, ProgramDay day) {
    if (program.custom) return day.slots;
    final custom = dayLists[(program.id, day.id)];
    final kept = program.gzclp ? Tier.t3 : Tier.cycle;
    if (custom == null) return day.slots;
    return [
      for (final s in day.slots)
        if (s.fixed) s,
      for (final ex in custom) Slot(ex, kept),
    ];
  }

  Exercise exercise(Slot slot) {
    final id = slot.ex;
    final tier = slot.tier;
    if ((slot.wave, slot.plan) case (final w?, final MaxPlan plan)) {
      final max = custom[(id, Wendler.key)];
      final week = (max?.week ?? 0).clamp(0, w.reps.length - 1);
      return Exercise(
        id,
        name(id),
        tier,
        Scheme(w.sets, w.reps[week], plan.top),
        max == null ? null : Wendler.share(max.base, plan.percents[week]),
        week: week,
        wave: w,
        plan: plan,
      );
    }
    if ((slot.wave, slot.plan, slot.stateKey) case (
      final w?,
      final plan?,
      final key?,
    )) {
      final bottom = w.reps.first;
      final reps = switch (plan) {
        RepsPlan(:final top) => (planMarks[(id, key)]?.reps ?? bottom).clamp(
          bottom,
          top,
        ),
        _ => bottom,
      };
      return Exercise(
        id,
        name(id),
        tier,
        Scheme(w.sets, reps, plan is LinearPlan),
        custom[(id, key)]?.base,
        wave: w,
        plan: plan,
      );
    }
    if (tier.cyclic) {
      final c = cycleState(id, slot.wave);
      final weeks = slot.wave?.weeks ?? Cycle.weeks;
      return Exercise(
        id,
        name(id),
        tier,
        weeks[c?.week ?? 0],
        c == null ? null : Cycle.weight(c, step(id)),
        week: c?.week ?? 0,
        wave: slot.wave,
      );
    }
    final g = gz[(id, tier)];
    return Exercise(
      id,
      name(id),
      tier,
      Schemes.of(tier)[g?.stage ?? 0],
      g?.weight,
    );
  }

  List<Exercise> exercises(Program program, ProgramDay day) => [
    for (final s in slots(program, day)) exercise(s),
  ];

  List<Exercise> exercisesOf(ProgramDay day) => exercises(program, day);

  Exercise performed(Exercise ex) {
    final sub = active?.swaps[ex.key];
    if (sub == null) return ex;
    int? last;
    for (final s in records.reversed) {
      final w = _lastWeight(s.sets, sub);
      if (w != null) {
        last = w;
        break;
      }
    }
    return Exercise(
      sub,
      name(sub),
      ex.tier,
      ex.scheme,
      last,
      week: ex.week,
      swappedFrom: ex.id,
      wave: ex.wave,
      plan: ex.plan,
    );
  }

  static int? _lastWeight(List<SetLogged> sets, String exercise) {
    for (final s in sets.reversed) {
      if (s.exercise == exercise) return s.weight;
    }
    return null;
  }

  List<Exercise> sessionExercises() {
    final a = active;
    if (a == null) return const [];
    return [for (final e in exercises(a.program, a.day)) performed(e)];
  }

  AppState apply(Entry entry) => _apply(entry, null);

  AppState _apply(Entry entry, Set<Object>? own) {
    final s = copyWith(lastSeq: lastSeq > entry.seq ? lastSeq : entry.seq);
    switch (entry.event) {
      case ProgramStart e:
        return s.copyWith(fiveRm: e.fiveRm, programId: e.program);
      case ProgramChosen(:final program, perWeek: final n):
        return s.copyWith(
          programId: program,
          perWeek: {
            ..._without(perWeek, program),
            if (n != null && n >= 1 && n <= 7) program: n,
          },
        );
      case IncrementsSet e:
        return s.copyWith(
          increments: Increments(e.upperStep, e.lowerStep, e.cycleBump),
        );
      case ExerciseDefine e:
        return s.copyWith(
          moves: {
            ...moves,
            e.exercise: Move(e.exercise, e.name, lower: e.lower),
          },
          builtins: builtins.define(e.exercise),
        );
      case DayExercises e:
        return s.copyWith(
          dayLists: {...dayLists, (e.program, e.day): e.exercises},
        );
      case ProgramDefine e:
        final p = e.toProgram();
        if (!_latePresets.contains(p.id) &&
                Programs.all.any((b) => b.id == p.id) ||
            !p.validSplit) {
          return s;
        }
        final old = customPrograms[p.id];
        return s.copyWith(
          customPrograms: {...customPrograms, p.id: p},
          next: _repoint(old, p),
          perWeek: old == null || old.workoutsAWeek == p.workoutsAWeek
              ? null
              : _without(perWeek, p.id),
        );
      case ProgramRemove e:
        final p = customPrograms[e.program];
        if (p == null) return s;
        return s.copyWith(
          customPrograms: _without(customPrograms, p.id),
          perWeek: _without(perWeek, p.id),
          programId: programId == p.id ? p.from! : programId,
        );
      case ProgressionEvent e:
        return s
            ._progress(e, entry.ts)
            .copyWith(
              strength: strength.observeProgression(
                e,
                builtins,
                exerciseMeta[e.exercise],
              ),
            );
      case SessionStart e:
        var program = programOf(e.program);
        if (_latePresets.contains(program.id) && program.day(e.day) == null) {
          program = Programs.of(program.id);
        }
        final day = program.day(e.day);
        if (day == null) return s;
        return s.copyWith(
          active: ActiveSession(
            e.sessionId,
            program,
            day,
            entry.ts,
            const {},
            clock: e.mode != 'top' && e.mode != 'quick',
          ),
        );
      case SetLogged e:
        final a = active;
        if (a == null || a.id != e.sessionId) return s;
        final tier = Tier.of(e.tier);
        if (tier == null) return s;
        final SetKey key = (
          exercise: e.exercise,
          tier: tier,
          setIndex: e.setIndex,
        );
        return s.copyWith(
          active: a.copyWith(
            sets: {
              ...a.sets,
              key: LoggedSet(e.asHold(builtins), a.sets[key]?.ts ?? entry.ts),
            },
          ),
        );
      case ExerciseSwap e:
        final a = active;
        if (a == null || a.id != e.sessionId) return s;
        final tier = Tier.of(e.tier);
        if (tier == null) return s;
        final key = (e.exercise, tier);
        final sub = e.substitute;
        return s.copyWith(
          active: a.copyWith(
            swaps: sub == null
                ? _without(a.swaps, key)
                : {...a.swaps, key: sub},
            held: {
              ...a.held,
              key: [
                for (final id in a.held[key] ?? [e.exercise])
                  if (id != (sub ?? e.exercise)) id,
                sub ?? e.exercise,
              ],
            },
          ),
        );
      case SetCleared e:
        final tier = Tier.of(e.tier);
        if (tier == null) return s;
        final a = active;
        if (a == null || a.id != e.sessionId) {
          return s.copyWith(
            sessions: [
              for (final r in sessions)
                if (r.id != e.sessionId)
                  r
                else if (r.without(e) case final kept when kept.sets.isNotEmpty)
                  kept,
            ],
          );
        }
        return s.copyWith(
          active: a.copyWith(
            sets: _without(a.sets, (
              exercise: e.exercise,
              tier: tier,
              setIndex: e.setIndex,
            )),
          ),
        );
      case BodyWeightLogged e:
        final at = Stamp.tryParse(e.at);
        if (at == null) return s;
        return s.copyWith(
          bodyWeights: _with(
            own,
            bodyWeights,
            e.entryId,
            BodyWeight(e.entryId, at, e.weight),
          ),
        );
      case BodyWeightCleared e:
        return s.copyWith(bodyWeights: _without(bodyWeights, e.entryId));
      case CardioStart e:
        return s.copyWith(
          cardioActive: CardioRun(e.entryId, e.activity, e.name, entry.ts),
        );
      case CardioLogged e:
        if (Stamp.tryParse(e.startedAt) == null) return s;
        return s.copyWith(
          cardio: _with(own, cardio, e.entryId, e.toCardio()),
          cardioActive: cardioActive?.id != e.entryId ? cardioActive : null,
        );
      case CardioCleared e:
        return s.copyWith(
          cardio: _without(cardio, e.entryId),
          cardioActive: cardioActive?.id != e.entryId ? cardioActive : null,
        );
      case SessionEdit e:
        if (e.startedAt case final t? when Stamp.tryParse(t) == null) return s;
        return s.copyWith(
          sessions: [
            for (final r in sessions)
              if (r.id == e.sessionId)
                r.copyWith(
                  durationSec: e.durationSec,
                  startedAt: e.startedAt == null
                      ? r.startedAt
                      : Stamp.parse(e.startedAt!),
                )
              else
                r,
          ],
        );
      case SessionEnd e:
        final a = active;
        if (a == null || a.id != e.sessionId) return s;
        if (a.sets.isEmpty) return s.copyWith(active: null);
        final logged = sortedWith(
          a.sets.values,
          (x, y) => x.ts.compareTo(y.ts),
        );
        final start = a.clock ? a.startedAt : Stamp.tryParse(e.startedAt);
        if (start == null) return s;
        final record = SessionRecord(
          a.id,
          a.program,
          a.day,
          start,
          e.durationSec,
          [for (final l in logged) l.event],
          setTimes: [for (final l in logged) l.ts],
          clock: a.clock,
          swaps: a.swaps,
        );
        return s.copyWith(
          active: null,
          sessions: [...sessions, record],
          next: e.counts == false || record.quick ? next : _advanced(a),
          strength: record.quick
              ? strength
              : strength.observeSets(
                  record.sets,
                  builtins,
                  exerciseMeta,
                  () => dailyBodyWeight().inEffect(start.toLocalDate()),
                ),
        );
      case SessionDiscard e:
        return active?.id == e.sessionId ? s.copyWith(active: null) : s;
      case OneOff e:
        final r =
            oneOffs[e.id] ??
            SessionRecord(
              e.id,
              program,
              nextDay,
              entry.ts,
              0,
              const [],
              clock: false,
            );
        final sets = sortedWith([
          for (final x in r.sets)
            if (x.setIndex != e.setIndex) x,
          e.asSet(builtins),
        ], (a, b) => a.setIndex.compareTo(b.setIndex));
        final first = sets[0];
        final stage =
            '${sets.length}x${first.left ?? first.seconds ?? first.actualReps}';
        return s.copyWith(
          oneOffs: _with(
            own,
            oneOffs,
            e.id,
            r.copyWith(
              sets: [for (final x in sets) x.copyWith(stage: stage)],
              setTimes: [for (final _ in sets) r.startedAt],
            ),
          ),
        );
      case OneOffCleared e:
        return s.copyWith(oneOffs: _without(oneOffs, e.id));
      case ExerciseMeta e:
        return s.copyWith(exerciseMeta: {...exerciseMeta, e.exercise: e});
      case StretchLogged e:
        return s.copyWith(stretches: _with(own, stretches, e.id, e));
      case StretchCleared e:
        return s.copyWith(stretches: _without(stretches, e.id));
      case StretchRoutineDefine e:
        if (StretchRoutines.ids.contains(e.routine)) return s;
        return s.copyWith(
          customStretches: {...customStretches, e.routine: e.toRoutine()},
        );
      case StretchRoutineRemove e:
        return s.copyWith(
          customStretches: _without(customStretches, e.routine),
        );
      case WaterLogged e:
        return s.copyWith(water: _with(own, water, e.id, e));
      case WaterCleared e:
        return s.copyWith(water: _without(water, e.id));
      case FoodEstimate e:
        return s.copyWith(foodEstimates: _with(own, foodEstimates, e.meal, e));
      case ExerciseRemap e:
        return s.copyWith(remappedFrom: {...remappedFrom, e.from});
    }
  }

  Map<String, String> _advanced(ActiveSession a) {
    final p = customPrograms[a.program.id] ?? a.program;
    final i = p.days.indexWhere((d) => d.id == a.day.id);
    if (i < 0) return next;
    return {...next, p.id: p.days[(i + 1) % p.days.length].id};
  }

  Map<String, String> _repoint(Program? old, Program updated) {
    final at = next[updated.id];
    if (at == null) return next;
    if (updated.day(at) != null) return next;
    final i = old == null ? -1 : old.days.indexWhere((d) => d.id == at);
    ProgramDay? after;
    if (i >= 0) {
      for (final d in [...old!.days.skip(i + 1), ...old.days.take(i)]) {
        if (updated.day(d.id) != null) {
          after = d;
          break;
        }
      }
    }
    return after == null
        ? _without(next, updated.id)
        : {...next, updated.id: after.id};
  }

  AppState _progress(ProgressionEvent e, Stamp ts) {
    final tier = Tier.of(e.tier);
    if (tier == null) return this;
    if (tier.cyclic) {
      final base = e.cycleBase;
      if (base == null) return this;
      final c = CycleState(base, i32((e.cycleWeek ?? 1) - 1));
      if (tier == Tier.cycle) return copyWith(cycle: {...cycle, e.exercise: c});
      final scheme = e.scheme;
      if (scheme == null) return this;
      final key = (e.exercise, scheme);
      final reps = toIntOrNull(substringAfter(e.toStage, 'x', ''));
      final week = Plans.weekOf(ts.date.epochDay);
      return copyWith(
        custom: {...custom, key: c},
        planMarks: reps == null || scheme.contains(',')
            ? null
            : {
                ...planMarks,
                key: (
                  reps: reps,
                  week: e.kindId == ChangeKind.stageChange.id
                      ? planMarks[key]?.week ?? week
                      : week,
                ),
              },
      );
    }
    final kind = ChangeKind.of(e.kindId);
    final stage = Schemes.stageIndex(tier, e.toStage);
    final prev = gz[(e.exercise, tier)];
    final LiftState state;
    if (prev == null ||
        kind == ChangeKind.initial ||
        kind == ChangeKind.reset) {
      state = LiftState(e.toWeight, stage, e.toWeight);
    } else if (kind == ChangeKind.manualEdit) {
      state = Progression.manualEdit(prev, e.toWeight).copyWith(stage: stage);
    } else {
      state = prev.copyWith(weight: e.toWeight, stage: stage);
    }
    final five = e.fiveRm;
    return copyWith(
      gz: {...gz, (e.exercise, tier): state},
      fiveRm: five != null && tier == Tier.t1
          ? {...fiveRm, e.exercise: five}
          : fiveRm,
    );
  }

  /// How often an event copied a whole map; counted only in debug builds.
  static int copies = 0;

  static AppState fold(Iterable<Entry> entries) {
    final all = entries.toList();
    final builtins = Builtins.of([
      for (final e in all)
        if (e.event case ExerciseDefine d) d.exercise,
    ]);
    final own = Set<Object>.identity();
    return withoutDeleted(remapped(all, builtins))
        .fold(AppState(builtins: builtins), (s, e) => s._apply(e, own));
  }
}

/// [m] with [v] at [key]: in place when [m] is one of [own], the maps this
/// fold made and no state outside it holds, else a copy.
Map<K, V> _with<K, V>(Set<Object>? own, Map<K, V> m, K key, V v) {
  if (own != null && own.contains(m)) return m..[key] = v;
  assert(++AppState.copies > 0);
  final out = {...m, key: v};
  own?.add(out);
  return out;
}

Map<K, V> _without<K, V>(Map<K, V> m, K key) => {...m}..remove(key);
