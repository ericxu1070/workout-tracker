import '../engine/activities.dart';
import '../engine/cycle.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../engine/strength.dart';
import '../stretch/stretch_move.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'builtins.dart';
import 'events.dart';
import 'kotlin.dart';
import 'load.dart';
import 'picks.dart';
import 'plan_file.dart';
import 'stats.dart';
import 'strength_state.dart';
import 'time.dart';

sealed class Deletion {
  const Deletion();
}

final class WorkoutDeletion extends Deletion {
  const WorkoutDeletion(this.id);

  final String id;
}

final class ExerciseDeletion extends Deletion {
  const ExerciseDeletion(this.sessionId, this.exercise, this.tier);

  final String sessionId;
  final String exercise;
  final String tier;
}

final class CardioDeletion extends Deletion {
  const CardioDeletion(this.id);

  final String id;
}

final class WeighInDeletion extends Deletion {
  const WeighInDeletion(this.id);

  final String id;
}

typedef Range = ({int first, int last});

/// The rest a custom-tier set of an exercise at a number of reps gets.
typedef CustomRest = int Function(String exercise, int reps);

bool _within(int x, Range r) => x >= r.first && x <= r.last;

int _clamp(int x, Range r) => x < r.first
    ? r.first
    : x > r.last
    ? r.last
    : x;

abstract final class Commands {
  static List<Event> setup(Map<Lift, int> fiveRm, String program) {
    const inc = Increments();
    return [
      ProgramStart(
        fiveRm: {for (final e in fiveRm.entries) e.key.id: e.value},
        program: program,
      ),
      IncrementsSet(
        upperStep: inc.upperStep,
        lowerStep: inc.lowerStep,
        cycleBump: inc.cycleBump,
      ),
      for (final m in Catalog.original)
        ExerciseDefine(exercise: m.id, name: m.name, lower: m.lower),
      for (final MapEntry(key: lift, value: rm) in fiveRm.entries) ...[
        ProgressionEvent(
          exercise: lift.id,
          tier: Tier.t1.id,
          kindId: ChangeKind.initial.id,
          toWeight: Progression.t1FromFiveRm(rm),
          toStage: Schemes.t1[0].label,
          fiveRm: rm,
        ),
        ProgressionEvent(
          exercise: lift.id,
          tier: Tier.t2.id,
          kindId: ChangeKind.initial.id,
          toWeight: _atLeastBar(Progression.t2FromFiveRm(rm)),
          toStage: Schemes.t2[0].label,
        ),
        _cycleEvent(
          lift.id,
          ChangeKind.initial,
          null,
          CycleState(_atLeastBar(Cycle.baseFromFiveRm(rm))),
          inc.step(!lift.upper),
          null,
          null,
        ),
      ],
    ];
  }

  /// Starts [state]'s program with no numbers typed: each main lift's first
  /// weight stands in its 5RM, and every exercise starts at [lightWeight],
  /// so no workout asks for one.
  static List<Event> setupLight(AppState state) {
    final start = [
      ProgramStart(
        fiveRm: {
          for (final l in Lift.values) l.id: firstWeight(state.builtins, l.id),
        },
        program: state.programId,
      ),
      ...setup(const {}, state.programId).skip(1),
    ];
    return [...start, ...lightWeights(_fold(state, start))];
  }

  /// Starts [state]'s program from the 5RMs typed, any of them or none:
  /// each of its exercises on a typed lift starts at [fromFiveRm], and every
  /// other one light, at [lightWeight], so no workout asks for a weight.
  /// An exercise in [weights], by [weightKey], starts at that weight; then
  /// the 5RMs are only `program_start`'s and every exercise starts as a
  /// light start's does.
  static List<Event> startProgram(
    AppState state,
    Map<Lift, int> fiveRm, [
    Map<String, int> weights = const {},
  ]) {
    if (fiveRm.isEmpty && weights.isEmpty) return setupLight(state);
    final start = [
      ProgramStart(
        fiveRm: {
          for (final l in Lift.values)
            l.id: fiveRm[l] ?? firstWeight(state.builtins, l.id),
        },
        program: state.programId,
      ),
      ...setup(weights.isEmpty ? fiveRm : const {}, state.programId).skip(1),
    ];
    var s = _fold(state, start);
    final events = [...start];
    for (final day in s.program.days) {
      for (final ex in s.exercisesOf(day)) {
        final rm = fiveRm[Lift.of(ex.id)];
        final e = startingWeight(
          s,
          ex,
          weights[weightKey(ex.id, ex.tier)] ??
              (rm == null ? lightWeight(s, ex) : fromFiveRm(ex, rm)),
        );
        events.addAll(e);
        s = _fold(s, e);
      }
    }
    return events;
  }

  /// The key of an exercise's starting weight: its id and its tier.
  static String weightKey(String id, Tier tier) => '$id/${tier.id}';

  /// What [ex] starts at from its lift's 5RM [rm]: GZCLP's 85% at T1 and
  /// 65% at T2, a 3-week cycle's week 1 at 65%, 5/3/1's week's share of
  /// the training max the 5RM gives, and under another [Plan] the load for
  /// its reps that leaves the custom tier's reps in reserve. A [Lift] is
  /// done with a barbell, so never under the empty bar.
  static int fromFiveRm(Exercise ex, int rm) =>
      _atLeastBar(switch ((ex.tier, ex.plan)) {
        (Tier.t1, _) => Progression.t1FromFiveRm(rm),
        (Tier.t2, _) => Progression.t2FromFiveRm(rm),
        (_, MaxPlan(:final percents)) => Wendler.share(
          Wendler.fromFiveRm(rm),
          percents[ex.week ?? 0],
        ),
        (_, _?) => suggestLoad(
          e1rm(rm.toDouble(), 5),
          ex.scheme.reps,
          targetRir(ex.tier),
        ),
        _ => Cycle.baseFromFiveRm(rm),
      });

  static int _atLeastBar(int w) => w < Wendler.bar ? Wendler.bar : w;

  /// The weight [ex] is done at next, the one every screen shows and
  /// prefills: its own, else an estimate from its last workout, else a
  /// light start ([lightWeight]).
  static int nextWeight(AppState state, Exercise ex, Plates plates) =>
      ex.weight ??
      (ex.plan is MaxPlan ? lightWeight(state, ex, plates) : null) ??
      estimate(state, ex, plates) ??
      (state.builtins.factor(ex.id, state.exerciseMeta[ex.id]) != null
          ? 0
          : lightWeight(state, ex, plates));

  /// Where [ex], never logged, starts: a 5/3/1 lift from the 5RM its latest
  /// set of 5 reps or more estimates, else from the user's lifts most like
  /// it ([relatedWeight]), else at its [firstWeight]; a barbell lift never
  /// under the empty bar.
  static int lightWeight(AppState state, Exercise ex, [Plates? plates]) {
    final w =
        ex.plan is MaxPlan &&
            state.records.any(
              (r) =>
                  r.sets.any((x) => x.exercise == ex.id && x.actualReps >= 5),
            )
        ? fromFiveRm(ex, fiveRmGuess(state, ex))
        : relatedWeight(state, ex, plates ?? Plates()) ??
              firstWeight(state.builtins, ex.id);
    return state.builtins.gear(ex.id) == Equipment.barbell ? _atLeastBar(w) : w;
  }

  /// Chooses program [id] and, once started, gives each of its exercises
  /// with no weight its [lightWeight]; [perWeek] as [chooseProgram].
  static List<Event> chooseLight(AppState state, String id, {int? perWeek}) {
    final chosen = chooseProgram(state, id, perWeek: perWeek);
    return state.started && chosen.isNotEmpty
        ? [...chosen, ...lightWeights(_fold(state, chosen))]
        : chosen;
  }

  /// [lightWeight] for every exercise of every day of [state]'s program
  /// that has no weight yet.
  static List<Event> lightWeights(AppState state) {
    var s = state;
    final events = <Event>[];
    for (final day in s.program.days) {
      for (final ex in s.exercisesOf(day)) {
        final e = startingWeight(s, ex, lightWeight(s, ex));
        events.addAll(e);
        s = _fold(s, e);
      }
    }
    return events;
  }

  /// [nextWeight] for each exercise of [state]'s next workout that has no
  /// weight yet, so the workout opens with a light start filled in.
  static List<Event> lightDay(AppState state, Plates plates) {
    var s = state;
    final events = <Event>[];
    for (Exercise? ex; (ex = missingWeight(s)) != null;) {
      final e = startingWeight(s, ex!, nextWeight(s, ex, plates));
      if (e.isEmpty) break;
      events.addAll(e);
      s = _fold(s, e);
    }
    return events;
  }

  static AppState _fold(AppState s, List<Event> events) =>
      events.fold(s, (s, e) => s.apply(Entry(0, _anyTime, e)));

  /// A first weight for someone who has never lifted: the empty bar, 95 lb
  /// on the deadlift, no added weight on a bodyweight move, and 10 lb on
  /// anything else.
  static int firstWeight(Builtins builtins, String id) => id == 'deadlift'
      ? 95
      : switch (builtins.gear(id)) {
          Equipment.barbell => 45,
          Equipment.bodyweight => 0,
          _ => 10,
        };

  static ProgressionEvent _cycleEvent(
    String id,
    ChangeKind kind,
    Exercise? from,
    CycleState to,
    int step,
    String? sessionId,
    Wave? wave,
  ) => ProgressionEvent(
    exercise: id,
    tier: (wave == null ? Tier.cycle : Tier.custom).id,
    kindId: kind.id,
    fromWeight: from?.weight,
    toWeight: Cycle.weight(to, step),
    fromStage: from?.scheme.label,
    toStage: (wave?.weeks ?? Cycle.weeks)[to.week].label,
    sessionId: sessionId,
    cycleWeek: i32(to.week + 1),
    cycleBase: to.base,
    scheme: wave?.key,
  );

  static ProgressionEvent _planEvent(
    Exercise ex,
    ChangeKind kind,
    PlanState to,
    String? sessionId,
  ) => ProgressionEvent(
    exercise: ex.id,
    tier: Tier.custom.id,
    kindId: kind.id,
    fromWeight: ex.weight,
    toWeight: to.weight,
    fromStage: ex.weight == null ? null : ex.scheme.label,
    toStage: Scheme(ex.scheme.sets, to.reps, false).label,
    sessionId: sessionId,
    cycleWeek: 1,
    cycleBase: to.weight,
    scheme: ex.stateKey,
  );

  static ProgressionEvent _maxEvent(
    Exercise ex,
    MaxPlan plan,
    ChangeKind kind,
    CycleState to,
    String? sessionId,
  ) => ProgressionEvent(
    exercise: ex.id,
    tier: Tier.custom.id,
    kindId: kind.id,
    fromWeight: ex.weight,
    toWeight: Wendler.share(to.base, plan.percents[to.week]),
    fromStage: ex.weight == null ? null : ex.scheme.label,
    toStage: Scheme(ex.scheme.sets, ex.wave!.reps[to.week], true).label,
    sessionId: sessionId,
    cycleWeek: i32(to.week + 1),
    cycleBase: to.base,
    scheme: Wendler.key,
  );

  static ProgressionEvent _cycleEventOf(
    AppState state,
    Exercise ex,
    ChangeKind kind,
    CycleState to,
    String? sessionId,
  ) => _cycleEvent(ex.id, kind, ex, to, state.step(ex.id), sessionId, ex.wave);

  static final List<ExerciseRemap> _merges = [
    const ExerciseRemap(from: 'pull_ups', to: 'pull_up', bodyweight: true),
    const ExerciseRemap(from: 'incl', to: 'incline_db_press'),
    for (final (to, from) in _mergeNames)
      for (final f in from.split(' ')) ExerciseRemap(from: f, to: to),
  ];

  static const _mergeNames = [
    ('pec_deck', 'pec_dec pec_deck_fly machine_fly'),
    (
      'reverse_pec_deck',
      'reverse_pec_dec reverse_pec_deck_fly rear_delt_machine',
    ),
    ('cable_rear_delt_fly', 'cable_rear_delt_flys cable_reverse_fly'),
    ('dumbbell_bench_press', 'db_bench db_bench_press dumbbell_bench'),
    (
      'incline_bench_press',
      'incline_barbell_bench_press incline_barbell_press',
    ),
    ('close_grip_bench_press', 'close_grip_bench cgbp'),
    ('machine_chest_press', 'chest_press_machine'),
    ('dumbbell_shoulder_press', 'db_shoulder_press dumbbell_ohp db_ohp'),
    ('machine_shoulder_press', 'shoulder_press_machine'),
    ('cable_lateral_raise', 'cable_lateral_raises cable_lateral'),
    ('shrug', 'shrugs dumbbell_shrug dumbbell_shrugs db_shrug db_shrugs'),
    ('t_bar_row', 't_bar_rows tbar_row'),
    ('chest_supported_row', 'chest_supported_rows chest_supported_db_row'),
    (
      'straight_arm_pulldown',
      'straight_arm_pulldowns straight_arm_lat_pulldown',
    ),
    ('dumbbell_curl', 'dumbbell_curls db_curl db_curls'),
    ('preacher_curl', 'preacher_curls'),
    ('incline_dumbbell_curl', 'incline_curl incline_curls incline_db_curl'),
    ('cable_curl', 'cable_curls cable_bicep_curl'),
    ('skullcrusher', 'skullcrushers skull_crusher skull_crushers'),
    ('front_squat', 'front_squats'),
    ('hack_squat', 'hack_squats'),
    ('lunge', 'lunges dumbbell_lunge dumbbell_lunges'),
    ('hip_thrust', 'hip_thrusts barbell_hip_thrust'),
    ('seated_calf_raise', 'seated_calf_raises'),
    ('hip_abduction', 'hip_abductor abductor abductors'),
    ('hip_adduction', 'hip_adductor adductor adductors'),
    ('back_extension', 'back_extensions hyperextension hyperextensions'),
    ('cable_crunch', 'cable_crunches'),
    ('goblet_squat', 'goblet_squats'),
    (
      'dumbbell_fly',
      'dumbbell_flys dumbbell_flyes dumbbell_flies db_fly db_flys db_flyes',
    ),
    (
      'seated_leg_curl',
      'seated_leg_curls seated_hamstring_curl seated_hamstring_curls',
    ),
    ('incline_push_up', 'incline_push_ups incline_pushup incline_pushups'),
    ('knee_push_up', 'knee_push_ups knee_pushup knee_pushups'),
    ('diamond_push_up', 'diamond_push_ups diamond_pushup diamond_pushups'),
    ('archer_push_up', 'archer_push_ups archer_pushup archer_pushups'),
    ('pike_push_up', 'pike_push_ups pike_pushup pike_pushups'),
    (
      'elevated_pike_push_up',
      'elevated_pike_push_ups elevated_pike_pushup feet_elevated_pike_push_up decline_pike_push_up',
    ),
    ('wall_handstand_push_up', 'wall_handstand_push_ups wall_hspu'),
    (
      'scapular_pull_up',
      'scapular_pull_ups scap_pull_up scap_pull_ups scap_pulls',
    ),
    (
      'negative_pull_up',
      'negative_pull_ups pull_up_negative pull_up_negatives',
    ),
    ('l_sit_pull_up', 'l_sit_pull_ups'),
    ('archer_pull_up', 'archer_pull_ups'),
    ('bench_dip', 'bench_dips'),
    ('ring_dip', 'ring_dips'),
    (
      'bodyweight_squat',
      'bodyweight_squats air_squat air_squats bw_squat bw_squats',
    ),
    (
      'bulgarian_split_squat',
      'bulgarian_split_squats bulgarian_squat bulgarian_squats bss rfess rear_foot_elevated_split_squat',
    ),
    ('shrimp_squat', 'shrimp_squats'),
    ('glute_bridge', 'glute_bridges hip_bridge hip_bridges'),
    (
      'nordic_curl',
      'nordic_curls nordics nordic_hamstring_curl nordic_hamstring_curls',
    ),
    ('hanging_knee_raise', 'hanging_knee_raises'),
    ('hanging_leg_raise', 'hanging_leg_raises'),
    ('toes_to_bar', 'toes_to_bars t2b ttb'),
    ('ab_wheel_rollout', 'ab_wheel ab_wheel_rollouts ab_rollout ab_rollouts'),
    (
      'single_leg_deadlift',
      'single_leg_deadlifts single_leg_rdl single_leg_rdls single_leg_romanian_deadlift sl_rdl sldl',
    ),
    (
      'single_leg_calf_raise',
      'single_leg_calf_raises one_leg_calf_raise one_leg_calf_raises',
    ),
    (
      'single_arm_rear_delt_fly',
      'single_arm_rear_delt_flys one_arm_rear_delt_fly single_arm_db_rear_delt_fly',
    ),
    (
      'single_arm_cable_rear_delt_fly',
      'single_arm_cable_rear_delt_flys one_arm_cable_rear_delt_fly',
    ),
    (
      'single_arm_lateral_raise',
      'single_arm_lateral_raises single_arm_db_lateral_raise single_arm_dumbbell_lateral_raise',
    ),
    (
      'single_arm_cable_lateral_raise',
      'single_arm_cable_lateral_raises one_arm_cable_lateral_raise',
    ),
    ('single_arm_cable_curl', 'single_arm_cable_curls one_arm_cable_curl'),
    (
      'single_arm_dumbbell_curl',
      'single_arm_dumbbell_curls single_arm_db_curl one_arm_dumbbell_curl one_arm_db_curl',
    ),
    (
      'one_arm_push_up',
      'one_arm_push_ups one_arm_pushup one_arm_pushups single_arm_push_up',
    ),
    (
      'one_arm_pull_up',
      'one_arm_pull_ups one_arm_pullup one_arm_pullups single_arm_pull_up',
    ),
    ('side_plank', 'side_planks'),
    ('wall_sit', 'wall_sits wall_squat_hold'),
    ('dead_hang', 'dead_hangs bar_hang'),
    ('flexed_arm_hang', 'flexed_arm_hangs bent_arm_hang'),
    ('l_sit', 'l_sits l_sit_hold'),
    ('hollow_hold', 'hollow_body_hold hollow_body hollow_holds'),
    ('superman_hold', 'superman_holds'),
    ('wall_handstand_hold', 'wall_handstand'),
    ('glute_bridge_hold', 'glute_bridge_holds hip_bridge_hold'),
  ];

  static final _catalogIds = {for (final m in Catalog.all) m.id};

  static List<Event> merge(AppState state) => [
    for (final r in _merges)
      if (state.moves.containsKey(r.from) &&
          !state.remappedFrom.contains(r.from) &&
          !_catalogIds.contains(r.from))
        r,
  ];

  /// Puts [id] in use, planned at [perWeek] workouts a week when given,
  /// else at its own.
  static List<Event> chooseProgram(AppState state, String id, {int? perWeek}) =>
      id == state.programId &&
          (perWeek == null || perWeek == state.workoutsAWeek)
      ? const []
      : [ProgramChosen(program: id, perWeek: perWeek)];

  static List<Event> setIncrements(AppState state, Increments to) =>
      to.upperStep == state.increments.upperStep &&
          to.lowerStep == state.increments.lowerStep &&
          to.cycleBump == state.increments.cycleBump
      ? const []
      : [
          IncrementsSet(
            upperStep: to.upperStep,
            lowerStep: to.lowerStep,
            cycleBump: to.cycleBump,
          ),
        ];

  static Exercise? missingWeight(AppState state, [ProgramDay? day]) {
    for (final ex in state.exercisesOf(day ?? state.nextDay)) {
      if (ex.weight == null) return ex;
    }
    return null;
  }

  static List<Event> startingWeight(AppState state, Exercise ex, int weight) {
    if (ex.weight != null ||
        ex.plan is MaxPlan && state.custom[(ex.id, Wendler.key)] != null) {
      return const [];
    }
    final w = _atLeast0(round5(weight.toDouble()));
    return [
      if ((ex.plan, ex.week) case (final MaxPlan plan, final week?))
        _maxEvent(
          ex,
          plan,
          ChangeKind.initial,
          CycleState(Wendler.fromShare(w, plan.percents[week]), week),
          null,
        )
      else if (ex.plan != null)
        _planEvent(ex, ChangeKind.initial, (
          weight: w,
          reps: ex.scheme.reps,
          week: 0,
        ), null)
      else if (ex.tier.cyclic)
        _cycleEvent(
          ex.id,
          ChangeKind.initial,
          null,
          CycleState(w),
          state.step(ex.id),
          null,
          ex.wave,
        )
      else
        ProgressionEvent(
          exercise: ex.id,
          tier: ex.tier.id,
          kindId: ChangeKind.initial.id,
          toWeight: w,
          toStage: Schemes.of(ex.tier)[0].label,
        ),
    ];
  }

  static List<Event> start(AppState state, Stamp now) =>
      state.active != null ||
          state.cardioActive != null ||
          !state.started ||
          missingWeight(state) != null ||
          state.exercisesOf(state.nextDay).isEmpty
      ? const []
      : [
          SessionStart(
            sessionId: 's${now.epochSecond}',
            program: state.programId,
            day: state.nextDay.id,
          ),
        ];

  static List<Event> logSet(
    AppState state,
    Exercise ex,
    int setIndex,
    int reps,
    int weight,
    Stamp now,
    Map<Tier, int> restTargets, {
    double? rpe,
    int? sets,
    int? right,
    CustomRest? customRest,
    bool maxAttempt = false,
  }) {
    final a = state.active;
    if (a == null) return const [];
    final key = a.keyAt(ex, setIndex);
    if (key.exercise != ex.id) return const [];
    final existing = a.sets[key]?.event;
    final prev = sets != null
        ? null
        : maxWithOrNull([
            for (final e in a.sets.entries)
              if (e.key != key) e.value,
          ], (x, y) => x.ts.compareTo(y.ts));
    final scheme = ex.scheme;
    final target = ex.weight ?? 0;
    final event = _bodyweight(
      state,
      state.builtins,
      _sided(
        state.builtins,
        SetLogged(
          sessionId: a.id,
          exercise: ex.id,
          tier: ex.tier.id,
          stage: scheme.label,
          setIndex: setIndex,
          targetReps: scheme.reps,
          actualReps: _atLeast0(reps),
          targetWeight: target,
          weight: _atLeast0(weight),
          amrap: sets == null && scheme.amrap && setIndex == scheme.sets,
          restSec: existing != null
              ? existing.restSec
              : prev == null
              ? null
              : i32(Stamp.secondsBetween(prev.ts, now)),
          restTargetSec: existing != null
              ? existing.restTargetSec
              : prev == null
              ? null
              : switch (Tier.of(prev.event.tier)) {
                  null => null,
                  final t => restSec(
                    t,
                    prev.event.targetReps,
                    restTargets,
                    exercise: prev.event.exercise,
                    custom: customRest,
                  ),
                },
          rpe: _halfStep(rpe),
          sets: sets == null ? null : _clamp(sets, topSets),
          maxAttempt: maxAttempt && reps == 1,
        ),
        right,
      ).asHold(state.builtins),
      existing,
      now,
    );
    return existing != null && _sameSet(event, existing) ? const [] : [event];
  }

  static SetLogged _sided(Builtins builtins, SetLogged e, int? right) {
    if (!builtins.oneSided(e.exercise)) return e;
    final r = _atLeast0(right ?? e.actualReps);
    return e.copyWith(
      actualReps: e.actualReps < r ? e.actualReps : r,
      left: e.actualReps,
      right: r,
    );
  }

  static SetLogged _bodyweight(
    AppState state,
    Builtins builtins,
    SetLogged e,
    SetLogged? existing,
    Stamp now,
  ) => !builtins.calisthenics(e.exercise)
      ? e
      : e.copyWith(
          addedLb: signedAdded(
            e.exercise,
            e.weight.toDouble(),
            state.exerciseMeta[e.exercise],
          ),
          bodyweightLb: existing?.bodyweightLb ?? state.snapshotBodyweight(now),
        );

  static List<Event> quickLog(
    AppState state,
    String name,
    int sets,
    int reps,
    int? weight,
    Stamp now, {
    int? right,
    bool maxAttempt = false,
  }) {
    if (!state.started || !_within(sets, quickSets)) return const [];
    final found = _findOrDefine(state, name);
    if (found == null) return const [];
    final (exercise, define) = found;
    final builtins = _defined(state, exercise, define);
    final counts = builtins.hold(exercise) ? quickSeconds : quickReps;
    if (!_within(reps, counts) || (right != null && !_within(right, counts))) {
      return const [];
    }
    var n = now.epochSecond;
    while (state.oneOffs.containsKey('o$n')) {
      n++;
    }
    final id = 'o$n';
    return [
      ...define,
      for (var i = 1; i <= sets; i++)
        _bodyweight(
          state,
          builtins,
          _sided(
            builtins,
            SetLogged(
              sessionId: id,
              exercise: exercise,
              tier: Tier.custom.id,
              stage: '',
              setIndex: i,
              targetReps: reps,
              actualReps: reps,
              targetWeight: 0,
              weight: _atLeast0(weight ?? 0),
              amrap: false,
              maxAttempt: maxAttempt && reps == 1 && (right ?? 1) == 1,
            ),
            right,
          ).asHold(builtins),
          null,
          now,
        ).asOneOff(),
    ];
  }

  static int? restSec(
    Tier tier,
    int reps,
    Map<Tier, int> restTargets, {
    String exercise = '',
    CustomRest? custom,
  }) => tier == Tier.custom
      ? custom?.call(exercise, reps) ?? Wave.restSec(reps)
      : restTargets[tier];

  static List<Event> clearSet(AppState state, Exercise ex, int setIndex) {
    final a = state.active;
    if (a == null) return const [];
    final key = a.keyAt(ex, setIndex);
    if (!a.sets.containsKey(key)) return const [];
    return [
      SetCleared(
        sessionId: a.id,
        exercise: key.exercise,
        tier: ex.tier.id,
        setIndex: setIndex,
      ),
    ];
  }

  static List<Event> restoreSet(AppState state, SetLogged e) {
    final a = state.active;
    if (a == null || a.id != e.sessionId) return const [];
    final tier = Tier.of(e.tier);
    if (tier == null) return const [];
    return a.sets.containsKey((
          exercise: e.exercise,
          tier: tier,
          setIndex: e.setIndex,
        ))
        ? const []
        : [e];
  }

  static List<Event> delete(AppState state, Deletion target) =>
      switch (target) {
        WorkoutDeletion(:final id) =>
          state.oneOffs.containsKey(id)
              ? [OneOffCleared(id: id)]
              : _clearSets(state, id, (_) => true),
        ExerciseDeletion(:final sessionId, :final exercise, :final tier) =>
          state.oneOffs.containsKey(sessionId)
              ? [OneOffCleared(id: sessionId)]
              : _clearSets(
                  state,
                  sessionId,
                  (s) => s.exercise == exercise && s.tier == tier,
                ),
        CardioDeletion(:final id) =>
          state.cardio.containsKey(id) ? clearCardio(state, id) : const [],
        WeighInDeletion(:final id) => clearBodyWeight(state, id),
      };

  static List<Event> _clearSets(
    AppState state,
    String id,
    bool Function(SetLogged) which,
  ) {
    for (final s in state.sessions) {
      if (s.id != id) continue;
      return [
        for (final x in s.sets)
          if (which(x))
            SetCleared(
              sessionId: id,
              exercise: x.exercise,
              tier: x.tier,
              setIndex: x.setIndex,
            ),
      ];
    }
    return const [];
  }

  static int? setWeight(AppState state, Exercise ex, int setIndex) {
    final sets = state.active?.sets ?? const {};
    for (var i = setIndex - 1; i >= 1; i--) {
      final w =
          sets[(exercise: ex.id, tier: ex.tier, setIndex: i)]?.event.weight;
      if (w != null) return w;
    }
    return ex.weight;
  }

  static List<Event> editWeight(AppState state, Exercise ex, int weight) {
    if (ex.swappedFrom != null) return const [];
    final from = ex.weight;
    if (from == null) return startingWeight(state, ex, weight);
    if ((ex.plan, ex.week) case (final MaxPlan plan, final week?)) {
      final max = state.custom[(ex.id, Wendler.key)];
      final to = Wendler.fromShare(
        _atLeast0(round5(weight.toDouble())),
        plan.percents[week],
      );
      return max == null || to == max.base
          ? const []
          : [
              _maxEvent(
                ex,
                plan,
                ChangeKind.manualEdit,
                CycleState(to, max.week),
                null,
              ),
            ];
    }
    if (ex.plan != null) {
      final to = _atLeast0(round5(weight.toDouble()));
      return to == from
          ? const []
          : [
              _planEvent(ex, ChangeKind.manualEdit, (
                weight: to,
                reps: ex.scheme.reps,
                week: 0,
              ), null),
            ];
    }
    if (ex.tier.cyclic) {
      final c = state.cycleState(ex.id, ex.wave);
      if (c == null) return const [];
      final to = Cycle.manualEdit(c, weight, state.step(ex.id));
      return to == c
          ? const []
          : [_cycleEventOf(state, ex, ChangeKind.manualEdit, to, null)];
    }
    final g = state.gz[ex.key];
    if (g == null) return const [];
    final to = Progression.manualEdit(g, weight);
    if (to.weight == from) return const [];
    return [
      ProgressionEvent(
        exercise: ex.id,
        tier: ex.tier.id,
        kindId: ChangeKind.manualEdit.id,
        fromWeight: from,
        toWeight: to.weight,
        fromStage: ex.scheme.label,
        toStage: ex.scheme.label,
      ),
    ];
  }

  static List<int?> reps(AppState state, Exercise ex) {
    final a = state.active;
    return [
      for (var i = 1; i <= ex.scheme.sets; i++)
        a == null || a.swaps.containsKey(ex.key)
            ? null
            : a
                  .sets[(exercise: ex.id, tier: ex.tier, setIndex: i)]
                  ?.event
                  .count,
    ];
  }

  static Outcome _outcome(AppState state, Exercise ex, List<int?> reps) {
    final g = state.gz[ex.key];
    if (g == null) return const Unchanged();
    final lift = Lift.of(ex.id);
    return Progression.progress(
      ex.tier,
      g,
      reps,
      lift?.increment ?? Schemes.t3Increment,
      lift?.t2ResetBump ?? 0,
    );
  }

  static Exercise? pendingFiveRm(AppState state) {
    final a = state.active;
    if (a == null) return null;
    for (final ex in state.exercises(a.program, a.day)) {
      if (!ex.tier.cyclic &&
          _outcome(state, ex, reps(state, ex)) is NeedsFiveRm) {
        return ex;
      }
    }
    return null;
  }

  static List<ProgressionEvent> _progressions(
    AppState state,
    Program program,
    ProgramDay day,
    String? sessionId,
    int? newFiveRm,
    List<int?> Function(Exercise) repsOf,
    Day today,
  ) {
    final seen = <(String, Tier)>{};
    final out = <ProgressionEvent>[];
    for (final ex in state.exercises(program, day)) {
      if (!seen.add(ex.key)) continue;
      final from = ex.weight;
      if (from == null) continue;
      final reps = repsOf(ex);
      if (ex.plan case final MaxPlan plan) {
        final max = state.custom[(ex.id, Wendler.key)];
        if (!plan.top || max == null) continue;
        final step = Cycle.advance(
          max,
          reps,
          Lift.of(ex.id)?.increment ?? state.bump(ex.id),
          ex.weeks,
        );
        if (step != null) {
          out.add(_maxEvent(ex, plan, step.$1, step.$2, sessionId));
        }
        continue;
      }
      if (ex.plan case final LinearPlan plan) {
        final step = Linear.advance(
          from,
          reps,
          sets: ex.scheme.sets,
          target: ex.scheme.reps,
          lb: state.planDelta(ex.id, plan),
          more: state.planDelta(ex.id, WeightPlan(0, plan.more)),
        );
        if (step != null) {
          out.add(
            _planEvent(ex, step.$1, (
              weight: step.$2,
              reps: ex.scheme.reps,
              week: Plans.weekOf(today.epochDay),
            ), sessionId),
          );
        }
        continue;
      }
      if ((ex.plan, ex.wave, ex.stateKey) case (
        final plan?,
        final wave?,
        final key?,
      )) {
        final step = Plans.advance(
          plan,
          (
            weight: from,
            reps: ex.scheme.reps,
            week:
                state.planMarks[(ex.id, key)]?.week ??
                Plans.weekOf(today.epochDay),
          ),
          reps,
          sets: ex.scheme.sets,
          bottom: wave.reps.first,
          week: Plans.weekOf(today.epochDay),
          delta: state.planDelta(ex.id, plan),
          repStep: state.builtins.hold(ex.id) ? Plans.holdStep : 1,
        );
        if (step != null) {
          out.add(_planEvent(ex, step.$1, step.$2, sessionId));
        }
        continue;
      }
      if (ex.tier.cyclic) {
        final c = state.cycleState(ex.id, ex.wave);
        if (c == null) continue;
        final step = Cycle.advance(c, reps, state.bump(ex.id), ex.weeks);
        if (step == null) continue;
        out.add(_cycleEventOf(state, ex, step.$1, step.$2, sessionId));
        continue;
      }
      switch (_outcome(state, ex, reps)) {
        case Unchanged():
          break;
        case Change(:final kind, :final to):
          out.add(
            ProgressionEvent(
              exercise: ex.id,
              tier: ex.tier.id,
              kindId: kind.id,
              fromWeight: from,
              toWeight: to.weight,
              fromStage: ex.scheme.label,
              toStage: Schemes.of(ex.tier)[to.stage].label,
              sessionId: sessionId,
            ),
          );
        case NeedsFiveRm():
          final rm = round5((newFiveRm ?? fiveRmGuess(state, ex)).toDouble());
          final to = Progression.t1Reset(rm);
          out.add(
            ProgressionEvent(
              exercise: ex.id,
              tier: ex.tier.id,
              kindId: ChangeKind.reset.id,
              fromWeight: from,
              toWeight: to.weight,
              fromStage: ex.scheme.label,
              toStage: Schemes.t1[0].label,
              sessionId: sessionId,
              fiveRm: rm,
            ),
          );
      }
    }
    return out;
  }

  /// Whether a set of [exercise] in [a] missed its reps and a later one was
  /// done at a lower weight; never for a hold, or an assisted move, where a
  /// lower weight is harder.
  static bool _wentLighter(
    AppState state,
    ActiveSession a,
    String exercise,
    String tier,
  ) {
    if (state.step(exercise) <= 0) return false;
    final sets = [
      for (final MapEntry(:key, value: s) in a.sets.entries)
        if (key.exercise == exercise && key.tier.id == tier) s.event,
    ];
    return sets.any(
      (m) =>
          m.count < m.targetReps &&
          sets.any((s) => s.setIndex > m.setIndex && s.weight < m.weight),
    );
  }

  static List<Event> end(AppState state, Stamp now, int? newFiveRm) {
    final a = state.active;
    if (a == null) return const [];
    if (a.sets.isEmpty) return [SessionDiscard(sessionId: a.id)];
    final duration = Stamp.secondsBetween(a.startedAt, now);
    return [
      ..._progressions(
        state,
        a.program,
        a.day,
        a.id,
        newFiveRm,
        (ex) => reps(state, ex),
        now.date,
      ).where(
        (e) =>
            e.kindId != ChangeKind.weightIncrease.id ||
            !_wentLighter(state, a, e.exercise, e.tier),
      ),
      SessionEnd(
        sessionId: a.id,
        program: a.program.id,
        day: a.day.id,
        startedAt: a.startedAt.format(),
        durationSec: duration < 0 ? 0 : duration,
      ),
    ];
  }

  static List<Event> startTop(AppState state, Stamp now, [ProgramDay? day]) =>
      state.active != null || state.cardioActive != null || !state.started
      ? const []
      : [
          SessionStart(
            sessionId: 's${now.epochSecond}',
            program: state.programId,
            day: (day ?? state.nextDay).id,
            mode: 'top',
          ),
        ];

  static SetLogged? lastTop(AppState state, String exerciseId) {
    for (final s in state.sessions.reversed) {
      for (final x in s.sets.reversed) {
        if (x.exercise == exerciseId && x.sets != null) return x;
      }
    }
    return null;
  }

  static int topDurationSec(Iterable<SetLogged> lines) {
    var sec = 0;
    for (final x in lines) {
      sec = i32(
        sec +
            i32(
              i32((x.sets ?? 1) * (topSetSec + Wave.restSec(x.count))) +
                  _topChangeoverSec,
            ),
      );
    }
    final rounded = _mathRound(sec / topDurationStepSec) * topDurationStepSec;
    return rounded < topDurationStepSec
        ? topDurationStepSec
        : rounded > sessionDurationSec.last
        ? sessionDurationSec.last
        : rounded;
  }

  static List<int?> _topReps(ActiveSession a, Exercise ex) {
    final top = a.swaps.containsKey(ex.key)
        ? null
        : a.sets[(exercise: ex.id, tier: ex.tier, setIndex: 1)]?.event;
    final count = top != null && top.weight >= (ex.weight ?? 0)
        ? top.count
        : null;
    return List.filled(ex.scheme.sets, count);
  }

  static List<Event> endTop(AppState state, Stamp now, int durationSec) {
    final a = state.active;
    if (a == null || a.clock) return const [];
    if (a.sets.isEmpty) return [SessionDiscard(sessionId: a.id)];
    final sec = _clamp(durationSec, sessionDurationSec);
    return [
      ..._progressions(
        state,
        a.program,
        a.day,
        a.id,
        null,
        (ex) => _topReps(a, ex),
        now.date,
      ),
      SessionEnd(
        sessionId: a.id,
        program: a.program.id,
        day: a.day.id,
        startedAt: now.plusSeconds(-sec).format(),
        durationSec: sec,
      ),
    ];
  }

  static int suggestWeight(AppState state, String exerciseId, int reps) {
    if (state.builtins.factor(exerciseId, state.exerciseMeta[exerciseId]) !=
        null) {
      for (final s in state.records.reversed) {
        for (final x in s.sets.reversed) {
          if (x.exercise == exerciseId) return x.weight;
        }
      }
      return 0;
    }
    final model = state.strengthModel();
    final direct = model.suggest(exerciseId, reps, 2.0);
    if (direct != null && direct > 0) return direct;
    final meta = state.exerciseMeta[exerciseId];
    final parent = meta?.parent;
    final ratio = meta?.parentRatio;
    if (parent != null && ratio != null) {
      final parentWeight = model.suggest(parent, reps, 2.0);
      if (parentWeight != null && parentWeight > 0) {
        return _atLeast0(round5Times(parentWeight, ratio));
      }
    }
    for (final s in state.records.reversed) {
      for (final x in s.sets.reversed) {
        if (x.exercise == exerciseId && x.weight > 0) return x.weight;
      }
    }
    return state.builtins.barbell(exerciseId) ? 45 : 20;
  }

  static List<Event> editSession(
    AppState state,
    String id,
    int durationSec, [
    Stamp? startedAt,
  ]) {
    SessionRecord? s;
    for (final r in state.sessions) {
      if (r.id == id) {
        s = r;
        break;
      }
    }
    if (s == null) return const [];
    final start =
        startedAt == null || startedAt.epochSecond == s.startedAt.epochSecond
        ? null
        : startedAt;
    if (!_within(durationSec, sessionDurationSec) ||
        (durationSec == s.durationSec && start == null)) {
      return const [];
    }
    return [
      SessionEdit(
        sessionId: id,
        durationSec: durationSec,
        startedAt: start?.format(),
      ),
    ];
  }

  static final _anyTime = Stamp(Day(-999999999, 1, 1), 0, 18 * 3600);

  static List<(ProgramDay, List<Exercise>)> upcoming(AppState state, int n) {
    var s = state;
    final program = state.active?.program ?? state.program;
    final days = state.rotation(
      program,
      state.active?.day.id ?? state.next[program.id],
    );
    final out = <(ProgramDay, List<Exercise>)>[];
    for (var i = 0; i < n; i++) {
      final day = days[i % days.length];
      out.add((day, s.exercises(program, day)));
      for (final e in _progressions(
        s,
        program,
        day,
        null,
        null,
        (ex) => List.filled(ex.scheme.sets, ex.scheme.reps),
        _anyTime.date,
      )) {
        s = s.apply(Entry(0, _anyTime, e));
      }
    }
    return out;
  }

  static String _clean(String name) =>
      trim(name).replaceAll(RegExp(r'[ \t\n\x0B\f\r]+'), ' ');

  static String _label(String name) => trim(_take(_clean(name), splitNameMax));

  static String _newId(
    String name,
    String fallback,
    bool Function(String) taken,
  ) {
    final slug = lowercase(name)
        .replaceAll(RegExp('[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? fallback : slug;
    var n = 1;
    while (taken(n == 1 ? base : '${base}_$n')) {
      n++;
    }
    return n == 1 ? base : '${base}_$n';
  }

  static Builtins _defined(AppState state, String id, List<Event> define) =>
      define.isEmpty ? state.builtins : state.builtins.define(id);

  static (String, List<Event>)? _findOrDefine(AppState state, String name) {
    final clean = _clean(name);
    if (clean.isEmpty) return null;
    for (final m in state.moves.values) {
      if (_equalsIgnoreCase(m.name, clean)) return (m.id, const []);
    }
    final id = _newId(clean, 'exercise', state.moves.containsKey);
    return (id, [ExerciseDefine(exercise: id, name: clean, lower: false)]);
  }

  static List<Event> addExercise(
    AppState state,
    Program program,
    ProgramDay day,
    String name,
  ) {
    final found = _findOrDefine(state, name);
    if (found == null) return const [];
    final (id, define) = found;
    final list = dayList(state, program, day);
    return list.contains(id)
        ? const []
        : [
            ...define,
            DayExercises(
              program: program.id,
              day: day.id,
              exercises: [...list, id],
            ),
          ];
  }

  /// Does [ex] as the exercise named [name] for this workout. As in Kotlin
  /// only before a set of [ex] is logged, unless [keepSets]: the Dart
  /// workout's Swap, which keeps the sets logged in the slot.
  static List<Event> swap(
    AppState state,
    Exercise ex,
    String name, {
    bool keepSets = false,
  }) {
    final a = state.active;
    if (a == null) return const [];
    if (!keepSets &&
        [
          for (var i = 1; i <= ex.scheme.sets; i++)
            (exercise: ex.id, tier: ex.tier, setIndex: i),
        ].any(a.sets.containsKey)) {
      return const [];
    }
    final original = ex.swappedFrom ?? ex.id;
    final found = _findOrDefine(state, name);
    if (found == null) return const [];
    final (id, define) = found;
    if (id == ex.id) return const [];
    if (id == original) {
      return [
        ExerciseSwap(sessionId: a.id, exercise: original, tier: ex.tier.id),
      ];
    }
    final taken = [
      ...state.exercises(a.program, a.day),
      ...state.sessionExercises(),
    ].any((e) => e.id == id && e.tier == ex.tier);
    final kept =
        !(a.held[(original, ex.tier)] ?? const []).contains(id) &&
        a.sets.keys.any((k) => k.exercise == id && k.tier == ex.tier);
    return taken || kept
        ? const []
        : [
            ...define,
            ExerciseSwap(
              sessionId: a.id,
              exercise: original,
              tier: ex.tier.id,
              substitute: id,
            ),
          ];
  }

  static List<Event> removeExercise(
    AppState state,
    Program program,
    ProgramDay day,
    String id,
  ) {
    final list = dayList(state, program, day);
    return list.contains(id)
        ? [
            DayExercises(
              program: program.id,
              day: day.id,
              exercises: [...list]..remove(id),
            ),
          ]
        : const [];
  }

  static List<String> dayList(
    AppState state,
    Program program,
    ProgramDay day,
  ) => [
    for (final s in state.slots(program, day))
      if (!s.fixed) s.ex,
  ];

  static List<Event> copySplit(AppState state, String from, String name) {
    final src = state.programOf(from);
    if (src.id != from || src.days.any((d) => d.slots.any((s) => s.fixed))) {
      return const [];
    }
    final taken = {
      for (final p in Programs.all) p.id,
      ...state.customPrograms.keys,
      for (final s in state.sessions) s.program.id,
    };
    final days = [
      for (final d in src.days)
        ProgramDay(d.id, d.title, [
          for (final s in state.slots(src, d))
            Slot(s.ex, Tier.custom, s.wave ?? Wave.defaultWave),
        ]),
    ];
    final p = Program(
      _newId(_clean(name), 'split', taken.contains),
      _label(name),
      days,
      src.from ?? src.id,
    );
    return p.validSplit ? [PlanFile.define(p)] : const [];
  }

  /// [id] made from [name], unused by [taken].
  static String slugId(
    String name,
    String fallback,
    bool Function(String) taken,
  ) => _newId(_clean(name), fallback, taken);

  /// The fewest muscles a barbell lift works, first or helping, to start
  /// at 3 × 5 as a compound lift.
  static const compoundMuscles = 3;

  /// What a program built from scratch starts [id] at: compound barbell
  /// lifts 3 × 5, adding weight each workout; holds 3 × 30 s, gaining
  /// seconds up to 45; the rest 3 × 8 to 10.
  static Slot suggestedSlot(AppState state, String id) {
    final by = state.increments.step(state.moves[id]?.lower ?? false);
    final t = state.builtins.targets(id);
    final compound =
        t != null && {...t.primary, ...t.secondary}.length >= compoundMuscles;
    final (sets, reps, plan) = state.builtins.hold(id)
        ? (3, 30, const RepsPlan(45, 0) as Plan)
        : state.builtins.barbell(id) && compound
        ? (3, 5, WeightPlan(0, by))
        : (3, 8, RepsPlan(10, by));
    return Slot(id, Tier.custom, Wave(sets, [reps, reps, reps]), plan);
  }

  /// Saves [draft], a new program when [draft]'s id is not a custom one,
  /// and puts it in use when [use]. An exercise whose sets, reps or rule
  /// changed keeps the weight it had in the program before. Throws
  /// [PlanProblem] when the program is too long to save.
  static List<Event> saveProgram(
    AppState state,
    Program draft, {
    required bool use,
  }) {
    final old = state.customPrograms[draft.id];
    final taken = {
      for (final p in Programs.all) p.id,
      ...state.customPrograms.keys,
      for (final s in state.sessions) s.program.id,
    };
    final p = Program(
      old?.id ?? _newId(_clean(draft.name), 'split', taken.contains),
      _label(draft.name),
      draft.days,
      old?.from ?? draft.from ?? state.program.from ?? state.programId,
      draft.weekdays,
    );
    if (!p.validSplit) return const [];
    final carried = <(String, String)>{};
    final kept = [
      if (old != null)
        for (final d in p.days)
          for (final s in d.slots)
            if (s.stateKey case final key?
                when state.custom[(s.ex, key)] == null &&
                    carried.add((s.ex, key)))
              if (_weightIn(state, old, s.ex) case final w?)
                startingWeight(state, state.exercise(s), w),
    ];
    return [
      if (old == null || !_sameProgram(p, old)) PlanFile.define(p, old),
      if (use && state.programId != p.id) ProgramChosen(program: p.id),
      for (final k in kept) ...k,
    ];
  }

  static int? _weightIn(AppState state, Program p, String ex) {
    for (final d in p.days) {
      for (final s in d.slots) {
        if (s.ex == ex) {
          if (state.exercise(s).weight case final w?) return w;
        }
      }
    }
    return null;
  }

  /// Program [id] changed by [edit]. Throws [PlanProblem] when that makes it
  /// too long to save.
  static List<Event> _editSplit(
    AppState state,
    String id,
    Program Function(Program) edit,
  ) {
    final p = state.customPrograms[id];
    if (p == null) return const [];
    final to = edit(p);
    return _sameProgram(to, p) || !to.validSplit
        ? const []
        : [PlanFile.define(to, p)];
  }

  static List<Event> _editDay(
    AppState state,
    String id,
    String day,
    ProgramDay Function(ProgramDay) edit,
  ) => _editSplit(
    state,
    id,
    (p) => _withDays(p, [for (final d in p.days) d.id == day ? edit(d) : d]),
  );

  static List<T> _moved<T>(List<T> xs, int from, int to) {
    if (from < 0 || from >= xs.length || to < 0 || to >= xs.length) return xs;
    final out = [...xs];
    out.insert(to, out.removeAt(from));
    return out;
  }

  static Program _withDays(Program p, List<ProgramDay> days) =>
      Program(p.id, p.name, days, p.from, p.weekdays);

  static ProgramDay _withSlots(ProgramDay d, List<Slot> slots) =>
      ProgramDay(d.id, d.title, slots);

  static List<Event> deleteSplit(AppState state, String id) =>
      state.customPrograms.containsKey(id)
      ? [ProgramRemove(program: id)]
      : const [];

  static List<Event> renameSplit(AppState state, String id, String name) =>
      _editSplit(
        state,
        id,
        (p) => Program(p.id, _label(name), p.days, p.from, p.weekdays),
      );

  static List<Event> addDay(AppState state, String id, String title) =>
      _editSplit(state, id, (p) {
        final t = _label(title);
        return _withDays(p, [
          ...p.days,
          ProgramDay(_newId(t, 'day', (d) => p.day(d) != null), t, const []),
        ]);
      });

  static List<Event> renameDay(
    AppState state,
    String id,
    String day,
    String title,
  ) =>
      _editDay(state, id, day, (d) => ProgramDay(d.id, _label(title), d.slots));

  static List<Event> removeDay(AppState state, String id, String day) =>
      _editSplit(
        state,
        id,
        (p) => _withDays(p, [
          for (final d in p.days)
            if (d.id != day) d,
        ]),
      );

  static List<Event> moveDay(AppState state, String id, int from, int to) =>
      _editSplit(state, id, (p) => _withDays(p, _moved(p.days, from, to)));

  static List<Event> addSplitExercise(
    AppState state,
    String id,
    String day,
    String name,
  ) {
    final found = _findOrDefine(state, name);
    if (found == null) return const [];
    final (ex, define) = found;
    final edit = _editDay(
      state,
      id,
      day,
      (d) => _withSlots(d, [
        ...d.slots,
        Slot(
          ex,
          Tier.custom,
          _defined(state, ex, define).hold(ex) ? Wave.hold : Wave.defaultWave,
        ),
      ]),
    );
    return edit.isEmpty ? const [] : [...define, ...edit];
  }

  static List<Event> removeSplitExercise(
    AppState state,
    String id,
    String day,
    String ex,
  ) => _editDay(
    state,
    id,
    day,
    (d) => _withSlots(d, [
      for (final s in d.slots)
        if (s.ex != ex) s,
    ]),
  );

  static List<Event> moveSplitExercise(
    AppState state,
    String id,
    String day,
    int from,
    int to,
  ) =>
      _editDay(state, id, day, (d) => _withSlots(d, _moved(d.slots, from, to)));

  static List<Event> setWave(
    AppState state,
    String id,
    String day,
    String ex,
    Wave wave,
  ) => _editDay(
    state,
    id,
    day,
    (d) => _withSlots(d, [
      for (final s in d.slots) s.ex == ex ? Slot(s.ex, s.tier, wave) : s,
    ]),
  );

  static List<Event> setAll(AppState state, String id, Wave wave) => _editSplit(
    state,
    id,
    (p) => _withDays(p, [
      for (final d in p.days)
        _withSlots(d, [
          for (final s in d.slots)
            state.builtins.hold(s.ex) ? s : Slot(s.ex, s.tier, wave),
        ]),
    ]),
  );

  static int? estimate(AppState state, Exercise ex, Plates plates) {
    final daily = state.dailyBodyWeight();
    for (final s in state.records.reversed) {
      final bw = daily.inEffect(s.startedAt.toLocalDate());
      final b = best(
        s.startedAt,
        [
          for (final x in s.sets)
            if (x.exercise == ex.id) x,
        ],
        state.builtins,
        state.exerciseMeta,
        bw,
      );
      if (b == null) continue;
      final load = epleyLoad(b.e1rm, ex.scheme.reps);
      return state.builtins.barbell(ex.id)
          ? plates.round(roundToInt(load))
          : weightFieldFor(
              state.builtins,
              ex.id,
              load,
              bw,
              state.exerciseMeta[ex.id],
            );
    }
    return null;
  }

  /// The 5RM to offer for [ex]: from its latest workout with a set of 5
  /// reps or more, else the 5RM it last started from; never read off a set
  /// of fewer than 5 reps.
  static int fiveRmGuess(AppState state, Exercise ex) {
    final daily = state.dailyBodyWeight();
    for (final s in state.records.reversed) {
      final b = best(
        s.startedAt,
        [
          for (final x in s.sets)
            if (x.exercise == ex.id && x.actualReps >= 5) x,
        ],
        state.builtins,
        state.exerciseMeta,
        daily.inEffect(s.startedAt.toLocalDate()),
      );
      if (b != null && b.e1rm > 0) return round5(epleyLoad(b.e1rm, 5));
    }
    return state.fiveRm[ex.id] ?? 0;
  }

  static const splitNameMax = 40;

  static List<Event> newStretchRoutine(
    AppState state,
    String name, [
    List<StretchMove> moves = const [],
  ]) {
    final n = _label(name);
    if (n.isEmpty) return const [];
    final taken = {
      ...StretchRoutines.ids,
      ...state.customStretches.keys,
      for (final s in state.stretches.values) s.routine,
    };
    return [
      StretchRoutine(_newId(n, 'routine', taken.contains), n, '', '', [
        for (final m in moves)
          m.copyWith(
            holdSec: m.holdSec < StretchRoutines.holdSecMin
                ? StretchRoutines.holdSecMin
                : m.holdSec > StretchRoutines.holdSecMax
                ? StretchRoutines.holdSecMax
                : m.holdSec,
          ),
      ], custom: true).toDefine(),
    ];
  }

  static List<Event> _editStretchRoutine(
    AppState state,
    String id,
    StretchRoutine Function(StretchRoutine) edit,
  ) {
    final r = state.customStretches[id];
    if (r == null) return const [];
    final to = edit(r);
    return _sameRoutine(to, r) || to.name.isEmpty ? const [] : [to.toDefine()];
  }

  static StretchRoutine _withMoves(StretchRoutine r, List<StretchMove> moves) =>
      StretchRoutine(
        r.id,
        r.name,
        r.description,
        r.frequency,
        moves,
        note: r.note,
        custom: r.custom,
        goal: r.goal,
        pick: r.pick,
      );

  static List<Event> renameStretchRoutine(
    AppState state,
    String id,
    String name,
  ) => _editStretchRoutine(
    state,
    id,
    (r) => StretchRoutine(
      r.id,
      _label(name),
      r.description,
      r.frequency,
      r.moves,
      note: r.note,
      custom: r.custom,
      goal: r.goal,
      pick: r.pick,
    ),
  );

  static List<Event> addStretchMove(AppState state, String id, String move) {
    final m = StretchMoves.of(move);
    if (m == null) return const [];
    return _editStretchRoutine(
      state,
      id,
      (r) => _withMoves(r, [...r.moves, m]),
    );
  }

  static List<Event> removeStretchMove(AppState state, String id, int index) =>
      _editStretchRoutine(
        state,
        id,
        (r) => _withMoves(r, [
          for (final (i, m) in r.moves.indexed)
            if (i != index) m,
        ]),
      );

  static List<Event> moveStretchMove(
    AppState state,
    String id,
    int from,
    int to,
  ) => _editStretchRoutine(
    state,
    id,
    (r) => _withMoves(r, _moved(r.moves, from, to)),
  );

  static List<Event> setStretchHold(
    AppState state,
    String id,
    int index,
    int sec,
  ) => !StretchRoutines.holdInRange(sec)
      ? const []
      : _editStretchRoutine(
          state,
          id,
          (r) => _withMoves(r, [
            for (final (i, m) in r.moves.indexed)
              i == index ? m.copyWith(holdSec: sec) : m,
          ]),
        );

  static List<Event> deleteStretchRoutine(AppState state, String id) =>
      state.customStretches.containsKey(id)
      ? [StretchRoutineRemove(routine: id)]
      : const [];

  static List<Event> logBodyWeight(
    AppState state,
    String? id,
    Stamp at,
    double lb,
  ) {
    final w = _mathRound(lb * 10) / 10.0;
    if (w < bodyWeightMin || w > bodyWeightMax) return const [];
    var entryId = id;
    if (entryId == null) {
      var n = 0;
      while (state.bodyWeights.containsKey(
        _suffixed('w${at.epochSecond}', n),
      )) {
        n++;
      }
      entryId = _suffixed('w${at.epochSecond}', n);
    }
    final old = state.bodyWeights[entryId];
    return old != null && old.lb == w && old.at == at
        ? const []
        : [BodyWeightLogged(entryId: entryId, at: at.format(), weight: w)];
  }

  static String _suffixed(String base, int n) => n == 0 ? base : '${base}_$n';

  static List<Event> clearBodyWeight(AppState state, String id) =>
      state.bodyWeights.containsKey(id)
      ? [BodyWeightCleared(entryId: id)]
      : const [];

  static List<Event> undoBodyWeight(
    AppState state,
    String id,
    BodyWeight? before,
  ) => before == null
      ? clearBodyWeight(state, id)
      : logBodyWeight(state, id, before.at, before.lb);

  static const bodyWeightMin = 50.0;
  static const bodyWeightMax = 1000.0;

  static List<Event> startCardio(AppState state, Activity activity, Stamp now) {
    final name = _take(trim(activity.name), Activities.nameMax);
    if (state.active != null ||
        state.cardioActive != null ||
        isBlank(activity.id) ||
        name.isEmpty) {
      return const [];
    }
    return [
      CardioStart(
        entryId: _cardioId(state, now),
        activity: activity.id,
        name: name,
      ),
    ];
  }

  static List<Event> stopCardio(
    AppState state,
    Stamp now,
    int durationSec,
    int? distanceM,
    double? rpe,
    String? notes,
  ) {
    final run = state.cardioActive;
    if (run == null) return const [];
    final line = _cardioLine(
      run.id,
      Activity(run.activity, run.name),
      run.startedAt,
      durationSec,
      distanceM,
      rpe,
      notes,
      now,
    );
    return line == null ? const [] : [line];
  }

  static List<Event> logCardio(
    AppState state,
    String? id,
    Activity activity,
    Stamp startedAt,
    int durationSec,
    int? distanceM,
    double? rpe,
    String? notes,
    Stamp now,
  ) {
    if (id != null && !state.cardio.containsKey(id)) return const [];
    final line = _cardioLine(
      id ?? _cardioId(state, startedAt),
      activity,
      startedAt,
      durationSec,
      distanceM,
      rpe,
      notes,
      now,
    );
    if (line == null) return const [];
    final old = id == null ? null : state.cardio[id];
    return old != null && _sameCardio(line.toCardio(), old) ? const [] : [line];
  }

  static List<Event> clearCardio(AppState state, String id) =>
      state.cardio.containsKey(id) || state.cardioActive?.id == id
      ? [CardioCleared(entryId: id)]
      : const [];

  static List<Event> restoreCardio(AppState state, Cardio c) =>
      state.cardio.containsKey(c.id)
      ? const []
      : [
          CardioLogged(
            entryId: c.id,
            activity: c.activity,
            name: c.name,
            startedAt: c.startedAt.format(),
            durationSec: c.durationSec,
            distanceM: c.distanceM,
            rpe: c.rpe,
            notes: c.notes,
          ),
        ];

  static List<Activity> recentActivities(AppState state, int n) {
    final seen = <String>{};
    final out = <Activity>[];
    for (final c in sortedWith(
      state.cardio.values,
      (a, b) => b.startedAt.compareTo(a.startedAt),
    )) {
      if (out.length >= n) break;
      if (!seen.add(c.activity)) continue;
      out.add(Activities.of(c.activity) ?? Activity(c.activity, c.name));
    }
    return out;
  }

  static String _cardioId(AppState state, Stamp at) {
    var n = 0;
    String id() => _suffixed('c${at.epochSecond}', n);
    while (state.cardio.containsKey(id()) || state.cardioActive?.id == id()) {
      n++;
    }
    return id();
  }

  static CardioLogged? _cardioLine(
    String id,
    Activity activity,
    Stamp startedAt,
    int durationSec,
    int? distanceM,
    double? rpe,
    String? notes,
    Stamp now,
  ) {
    final name = _take(trim(activity.name), Activities.nameMax);
    if (!_within(durationSec, cardioDurationSec) ||
        startedAt.isAfter(now) ||
        isBlank(activity.id) ||
        name.isEmpty) {
      return null;
    }
    final note = notes == null
        ? null
        : trim(_take(trim(notes), cardioNotesMax));
    return CardioLogged(
      entryId: id,
      activity: activity.id,
      name: name,
      startedAt: startedAt.format(),
      durationSec: durationSec,
      distanceM: distanceM != null && _within(distanceM, cardioDistanceM)
          ? distanceM
          : null,
      rpe: _halfStep(rpe),
      notes: note == null || note.isEmpty ? null : note,
    );
  }

  static const Range cardioDurationSec = (first: 1, last: 86400);
  static const Range sessionDurationSec = (first: 60, last: 86400);
  static const Range topSets = (first: 1, last: 20);
  static const Range quickSets = (first: 1, last: 10);
  static const Range quickReps = (first: 1, last: 100);
  static const Range quickSeconds = (first: 1, last: 600);
  static const topSetSec = 40;
  static const _topChangeoverSec = 120;
  static const topDurationStepSec = 300;
  static const Range cardioDistanceM = (first: 1, last: 1000000);
  static const cardioNotesMax = 200;
}

extension AdaptStart on AppState {
  /// Weight edits the strength model asks for before [day] starts, as the start flow writes them.
  List<Event> adaptSessionStartEvents([ProgramDay? day]) {
    final model = strengthModel();
    return [
      for (final ex in exercisesOf(day ?? nextDay))
        if (strengthSuggestion(ex, model) case final suggested?
            when shouldSuggest(ex, suggested))
          ...Commands.editWeight(this, ex, suggested),
    ];
  }
}

int _atLeast0(int x) => x < 0 ? 0 : x;

String _take(String s, int n) => s.length <= n ? s : s.substring(0, n);

/// Java's `Math.round`: half up, NaN to 0, clamped to a long.
int _mathRound(double x) {
  if (x.isNaN) return 0;
  if (x >= 9223372036854775807.0) return 0x7fffffffffffffff;
  if (x <= -9223372036854775808.0) return -0x8000000000000000;
  final f = x.floorToDouble();
  return (x - f >= 0.5 ? f + 1 : f).toInt();
}

double? _halfStep(double? rpe) {
  if (rpe == null) return null;
  final r = _mathRound(rpe * 2) / 2.0;
  return r >= 1.0 && r <= 10.0 ? r : null;
}

bool _sameDouble(double? a, double? b) =>
    a == null || b == null ? a == b : a.compareTo(b) == 0;

bool _sameSet(SetLogged a, SetLogged b) {
  final x = a.fields;
  final y = b.fields;
  for (var i = 0; i < x.length; i++) {
    final (u, v) = (x[i].$2, y[i].$2);
    if (u is double || v is double) {
      if (!_sameDouble(u as double?, v as double?)) return false;
    } else if (u != v) {
      return false;
    }
  }
  return true;
}

bool _sameList<T>(List<T> a, List<T> b, bool Function(T, T) same) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!same(a[i], b[i])) return false;
  }
  return true;
}

bool _sameWave(Wave? a, Wave? b) =>
    a == null || b == null ? identical(a, b) : a == b;

bool _sameProgram(Program a, Program b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.from == b.from &&
    _sameList(
      a.weekdays ?? const [],
      b.weekdays ?? const [],
      (x, y) => x == y,
    ) &&
    (a.weekdays == null) == (b.weekdays == null) &&
    _sameList(
      a.days,
      b.days,
      (x, y) =>
          x.id == y.id &&
          x.title == y.title &&
          _sameList(
            x.slots,
            y.slots,
            (s, t) =>
                s.ex == t.ex &&
                s.tier == t.tier &&
                _sameWave(s.wave, t.wave) &&
                s.plan == t.plan,
          ),
    );

bool _sameMove(StretchMove a, StretchMove b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.targetArea == b.targetArea &&
    a.holdSec == b.holdSec &&
    a.cue == b.cue &&
    a.isUnilateral == b.isUnilateral &&
    a.isDynamic == b.isDynamic &&
    _samePacing(a.pacing, b.pacing);

bool _samePacing(Pacing? a, Pacing? b) => a == null || b == null
    ? identical(a, b)
    : a.stretch.compareTo(b.stretch) == 0 &&
          a.hold.compareTo(b.hold) == 0 &&
          a.release.compareTo(b.release) == 0;

bool _sameRoutine(StretchRoutine a, StretchRoutine b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.description == b.description &&
    a.frequency == b.frequency &&
    a.note == b.note &&
    a.custom == b.custom &&
    a.goal == b.goal &&
    a.pick == b.pick &&
    _sameList(a.moves, b.moves, _sameMove);

bool _sameCardio(Cardio a, Cardio b) =>
    a.id == b.id &&
    a.activity == b.activity &&
    a.name == b.name &&
    a.startedAt == b.startedAt &&
    a.durationSec == b.durationSec &&
    a.distanceM == b.distanceM &&
    _sameDouble(a.rpe, b.rpe) &&
    a.notes == b.notes;

int _upper(int c) {
  final u = String.fromCharCode(c).toUpperCase().runes;
  return u.length == 1 ? u.first : c;
}

int _lower(int c) {
  if (c == 0x130) return 0x69;
  final l = String.fromCharCode(c).toLowerCase().runes;
  return l.length == 1 ? l.first : c;
}

bool _high(int c) => c >= 0xd800 && c <= 0xdbff;

bool _low(int c) => c >= 0xdc00 && c <= 0xdfff;

bool _equalsIgnoreCase(String a, String b) {
  if (a.length != b.length) return false;
  var i = 0;
  while (i < a.length) {
    var c1 = a.codeUnitAt(i);
    var c2 = b.codeUnitAt(i);
    i++;
    if (c1 == c2) continue;
    if (_high(c1) &&
        _high(c2) &&
        i < a.length &&
        _low(a.codeUnitAt(i)) &&
        _low(b.codeUnitAt(i))) {
      c1 = 0x10000 + ((c1 - 0xd800) << 10) + (a.codeUnitAt(i) - 0xdc00);
      c2 = 0x10000 + ((c2 - 0xd800) << 10) + (b.codeUnitAt(i) - 0xdc00);
      i++;
    }
    final u1 = _upper(c1);
    final u2 = _upper(c2);
    if (u1 != u2 && _lower(u1) != _lower(u2)) return false;
  }
  return true;
}
