import '../engine/program.dart';
import 'json.dart';
import 'kotlin.dart';
import 'time.dart';

sealed class Event {
  const Event();

  String get type;

  String get kind;

  List<(String, Object?)> get fields;
}

final class ProgramStart extends Event {
  const ProgramStart({required this.fiveRm, required this.program});

  final Map<String, int> fiveRm;
  final String program;

  @override
  String get type => 'program_start';
  @override
  String get kind => 'ProgramStart';
  @override
  List<(String, Object?)> get fields => [
    ('five_rm', fiveRm),
    ('program', program),
  ];
}

final class ProgramChosen extends Event {
  const ProgramChosen({required this.program, this.perWeek});

  final String program;

  /// The workouts a week the user plans for [program]; null for its own.
  final int? perWeek;

  @override
  String get type => 'program';
  @override
  String get kind => 'ProgramChosen';
  @override
  List<(String, Object?)> get fields => [
    ('program', program),
    ('per_week', perWeek),
  ];
}

final class IncrementsSet extends Event {
  const IncrementsSet({
    required this.upperStep,
    required this.lowerStep,
    required this.cycleBump,
  });

  final int upperStep;
  final int lowerStep;
  final int cycleBump;

  @override
  String get type => 'increments';
  @override
  String get kind => 'IncrementsSet';
  @override
  List<(String, Object?)> get fields => [
    ('upper_step', upperStep),
    ('lower_step', lowerStep),
    ('cycle_bump', cycleBump),
  ];
}

final class ExerciseDefine extends Event {
  const ExerciseDefine({
    required this.exercise,
    required this.name,
    required this.lower,
  });

  final String exercise;
  final String name;
  final bool lower;

  @override
  String get type => 'exercise_define';
  @override
  String get kind => 'ExerciseDefine';
  @override
  List<(String, Object?)> get fields => [
    ('exercise', exercise),
    ('name', name),
    ('lower', lower),
  ];
}

final class DayExercises extends Event {
  const DayExercises({
    required this.program,
    required this.day,
    required this.exercises,
  });

  final String program;
  final String day;
  final List<String> exercises;

  @override
  String get type => 'day_exercises';
  @override
  String get kind => 'DayExercises';
  @override
  List<(String, Object?)> get fields => [
    ('program', program),
    ('day', day),
    ('exercises', exercises),
  ];
}

final class ProgramDefine extends Event {
  const ProgramDefine({
    required this.program,
    required this.name,
    required this.from,
    required this.days,
    this.weekdays,
  });

  final String program;
  final String name;
  final String from;
  final List<SplitDay> days;
  final List<int>? weekdays;

  @override
  String get type => 'program_define';
  @override
  String get kind => 'ProgramDefine';
  @override
  List<(String, Object?)> get fields => [
    ('program', program),
    ('name', name),
    ('from', from),
    ('days', [for (final d in days) d.fields]),
    ('weekdays', weekdays),
  ];
}

final class SplitDay {
  const SplitDay({
    required this.day,
    required this.title,
    required this.exercises,
  });

  final String day;
  final String title;
  final List<SplitSlot> exercises;

  List<(String, Object?)> get fields => [
    ('day', day),
    ('title', title),
    ('exercises', [for (final s in exercises) s.fields]),
  ];
}

final class SplitSlot {
  const SplitSlot({
    required this.exercise,
    required this.sets,
    required this.reps,
    this.plan,
  });

  final String exercise;
  final int sets;
  final List<int> reps;
  final Plan? plan;

  SplitSlot withExercise(String exercise) =>
      SplitSlot(exercise: exercise, sets: sets, reps: reps, plan: plan);

  List<(String, Object?)> get fields => [
    ('exercise', exercise),
    ('sets', sets),
    ('reps', reps),
    (
      'progression',
      switch (plan) {
        null => null,
        WeightPlan(:final weeks, :final lb) => [
          ('kind', 'weight'),
          ('weeks', weeks),
          ('lb', lb),
        ],
        RepsPlan(:final top, :final lb) => [
          ('kind', 'reps'),
          ('top', top),
          ('lb', lb),
        ],
        KeepPlan() => [('kind', 'none')],
        LinearPlan() || MaxPlan() => throw StateError('a preset rule'),
      },
    ),
  ];
}

final class ProgramRemove extends Event {
  const ProgramRemove({required this.program});

  final String program;

  @override
  String get type => 'program_remove';
  @override
  String get kind => 'ProgramRemove';
  @override
  List<(String, Object?)> get fields => [('program', program)];
}

final class ProgressionEvent extends Event {
  const ProgressionEvent({
    required this.exercise,
    required this.tier,
    required this.kindId,
    this.fromWeight,
    required this.toWeight,
    this.fromStage,
    required this.toStage,
    this.sessionId,
    this.fiveRm,
    this.cycleWeek,
    this.cycleBase,
    this.scheme,
  });

  final String exercise;
  final String tier;
  final String kindId;
  final int? fromWeight;
  final int toWeight;
  final String? fromStage;
  final String toStage;
  final String? sessionId;
  final int? fiveRm;
  final int? cycleWeek;
  final int? cycleBase;
  final String? scheme;

  ProgressionEvent withExercise(String exercise) => ProgressionEvent(
    exercise: exercise,
    tier: tier,
    kindId: kindId,
    fromWeight: fromWeight,
    toWeight: toWeight,
    fromStage: fromStage,
    toStage: toStage,
    sessionId: sessionId,
    fiveRm: fiveRm,
    cycleWeek: cycleWeek,
    cycleBase: cycleBase,
    scheme: scheme,
  );

  @override
  String get type => 'progression';
  @override
  String get kind => 'ProgressionEvent';
  @override
  List<(String, Object?)> get fields => [
    ('exercise', exercise),
    ('tier', tier),
    ('kind', kindId),
    ('from_weight', fromWeight),
    ('to_weight', toWeight),
    ('from_stage', fromStage),
    ('to_stage', toStage),
    ('session_id', sessionId),
    ('five_rm', fiveRm),
    ('cycle_week', cycleWeek),
    ('cycle_base', cycleBase),
    ('scheme', scheme),
  ];
}

final class SessionStart extends Event {
  const SessionStart({
    required this.sessionId,
    required this.program,
    required this.day,
    this.mode = 'program',
    this.counts = true,
  });

  final String sessionId;
  final String program;
  final String day;
  final String mode;
  final bool counts;

  @override
  String get type => 'session_start';
  @override
  String get kind => 'SessionStart';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('program', program),
    ('day', day),
    ('mode', mode),
    ('counts', counts),
  ];
}

final class SetLogged extends Event {
  const SetLogged({
    required this.sessionId,
    required this.exercise,
    required this.tier,
    required this.stage,
    required this.setIndex,
    required this.targetReps,
    required this.actualReps,
    required this.targetWeight,
    required this.weight,
    required this.amrap,
    this.restSec,
    this.restTargetSec,
    this.rpe,
    this.addedLb,
    this.bodyweightLb,
    this.sets,
    this.left,
    this.right,
    this.seconds,
    this.targetSeconds,
    this.maxAttempt = false,
  });

  final String sessionId;
  final String exercise;
  final String tier;
  final String stage;
  final int setIndex;
  final int targetReps;
  final int actualReps;
  final int targetWeight;
  final int weight;
  final bool amrap;
  final int? restSec;
  final int? restTargetSec;
  final double? rpe;
  final double? addedLb;
  final double? bodyweightLb;
  final int? sets;
  final int? left;
  final int? right;
  final int? seconds;
  final int? targetSeconds;
  final bool maxAttempt;

  /// A single that tests a max: lifted once with weight, at RPE 10 or marked
  /// as a max attempt.
  bool get testedSingle =>
      actualReps == 1 && weight > 0 && (rpe == 10 || maxAttempt);

  SetLogged copyWith({
    String? exercise,
    String? stage,
    int? targetReps,
    int? actualReps,
    int? weight,
    double? addedLb,
    double? bodyweightLb,
    int? left,
    int? right,
    int? seconds,
    int? targetSeconds,
  }) => SetLogged(
    sessionId: sessionId,
    exercise: exercise ?? this.exercise,
    tier: tier,
    stage: stage ?? this.stage,
    setIndex: setIndex,
    targetReps: targetReps ?? this.targetReps,
    actualReps: actualReps ?? this.actualReps,
    targetWeight: targetWeight,
    weight: weight ?? this.weight,
    amrap: amrap,
    restSec: restSec,
    restTargetSec: restTargetSec,
    rpe: rpe,
    addedLb: addedLb ?? this.addedLb,
    bodyweightLb: bodyweightLb ?? this.bodyweightLb,
    sets: sets,
    left: left ?? this.left,
    right: right ?? this.right,
    seconds: seconds ?? this.seconds,
    targetSeconds: targetSeconds ?? this.targetSeconds,
    maxAttempt: maxAttempt,
  );

  @override
  String get type => 'set';
  @override
  String get kind => 'SetLogged';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('exercise', exercise),
    ('tier', tier),
    ('stage', stage),
    ('set_index', setIndex),
    ('target_reps', targetReps),
    ('actual_reps', actualReps),
    ('target_weight', targetWeight),
    ('weight', weight),
    ('amrap', amrap),
    ('rest_sec', restSec),
    ('rest_target_sec', restTargetSec),
    ('rpe', rpe),
    ('added_lb', addedLb),
    ('bodyweight_lb', bodyweightLb),
    ('sets', sets),
    ('left', left),
    ('right', right),
    ('seconds', seconds),
    ('target_seconds', targetSeconds),
    ('max_attempt', maxAttempt ? true : null),
  ];
}

final class ExerciseSwap extends Event {
  const ExerciseSwap({
    required this.sessionId,
    required this.exercise,
    required this.tier,
    this.substitute,
  });

  final String sessionId;
  final String exercise;
  final String tier;
  final String? substitute;

  @override
  String get type => 'exercise_swap';
  @override
  String get kind => 'ExerciseSwap';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('exercise', exercise),
    ('tier', tier),
    ('substitute', substitute),
  ];
}

final class ExerciseRemap extends Event {
  const ExerciseRemap({
    required this.from,
    required this.to,
    this.bodyweight = false,
  });

  final String from;
  final String to;
  final bool bodyweight;

  @override
  String get type => 'exercise_remap';
  @override
  String get kind => 'ExerciseRemap';
  @override
  List<(String, Object?)> get fields => [
    ('from', from),
    ('to', to),
    ('bodyweight', bodyweight),
  ];
}

final class SetCleared extends Event {
  const SetCleared({
    required this.sessionId,
    required this.exercise,
    required this.tier,
    required this.setIndex,
  });

  final String sessionId;
  final String exercise;
  final String tier;
  final int setIndex;

  @override
  String get type => 'set_clear';
  @override
  String get kind => 'SetCleared';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('exercise', exercise),
    ('tier', tier),
    ('set_index', setIndex),
  ];
}

final class SessionEnd extends Event {
  const SessionEnd({
    required this.sessionId,
    required this.program,
    required this.day,
    required this.startedAt,
    required this.durationSec,
    this.counts,
  });

  final String sessionId;
  final String program;
  final String day;
  final String startedAt;
  final int durationSec;
  final bool? counts;

  @override
  String get type => 'session_end';
  @override
  String get kind => 'SessionEnd';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('program', program),
    ('day', day),
    ('started_at', startedAt),
    ('duration_sec', durationSec),
    ('counts', counts),
  ];
}

final class SessionDiscard extends Event {
  const SessionDiscard({required this.sessionId});

  final String sessionId;

  @override
  String get type => 'session_discard';
  @override
  String get kind => 'SessionDiscard';
  @override
  List<(String, Object?)> get fields => [('session_id', sessionId)];
}

final class OneOff extends Event {
  const OneOff({
    required this.id,
    required this.exercise,
    required this.setIndex,
    required this.actualReps,
    required this.weight,
    this.addedLb,
    this.bodyweightLb,
    this.left,
    this.right,
    this.seconds,
    this.maxAttempt = false,
  });

  final String id;
  final String exercise;
  final int setIndex;
  final int actualReps;
  final int weight;
  final double? addedLb;
  final double? bodyweightLb;
  final int? left;
  final int? right;
  final int? seconds;
  final bool maxAttempt;

  @override
  String get type => 'one_off';
  @override
  String get kind => 'OneOff';
  @override
  List<(String, Object?)> get fields => [
    ('id', id),
    ('exercise', exercise),
    ('set_index', setIndex),
    ('actual_reps', actualReps),
    ('weight', weight),
    ('added_lb', addedLb),
    ('bodyweight_lb', bodyweightLb),
    ('left', left),
    ('right', right),
    ('seconds', seconds),
    ('max_attempt', maxAttempt ? true : null),
  ];
}

final class OneOffCleared extends Event {
  const OneOffCleared({required this.id});

  final String id;

  @override
  String get type => 'one_off_clear';
  @override
  String get kind => 'OneOffCleared';
  @override
  List<(String, Object?)> get fields => [('id', id)];
}

final class ExerciseMeta extends Event {
  const ExerciseMeta({
    required this.exercise,
    this.bodyweightFactor,
    this.parent,
    this.parentRatio,
  });

  final String exercise;
  final double? bodyweightFactor;
  final String? parent;
  final double? parentRatio;

  @override
  String get type => 'exercise_meta';
  @override
  String get kind => 'ExerciseMeta';
  @override
  List<(String, Object?)> get fields => [
    ('exercise', exercise),
    ('bodyweight_factor', bodyweightFactor),
    ('parent', parent),
    ('parent_ratio', parentRatio),
  ];
}

final class StretchLogged extends Event {
  const StretchLogged({
    required this.id,
    required this.at,
    required this.routine,
    required this.durationSec,
    this.moves = const [],
  });

  final String id;
  final String at;
  final String routine;
  final int durationSec;
  final List<String> moves;

  @override
  String get type => 'stretch';
  @override
  String get kind => 'StretchLogged';
  @override
  List<(String, Object?)> get fields => [
    ('id', id),
    ('at', at),
    ('routine', routine),
    ('duration_sec', durationSec),
    ('moves', moves),
  ];
}

final class StretchCleared extends Event {
  const StretchCleared({required this.id});

  final String id;

  @override
  String get type => 'stretch_clear';
  @override
  String get kind => 'StretchCleared';
  @override
  List<(String, Object?)> get fields => [('id', id)];
}

final class StretchRoutineDefine extends Event {
  const StretchRoutineDefine({
    required this.routine,
    required this.name,
    required this.moves,
  });

  final String routine;
  final String name;
  final List<StretchRoutineMove> moves;

  @override
  String get type => 'stretch_routine_define';
  @override
  String get kind => 'StretchRoutineDefine';
  @override
  List<(String, Object?)> get fields => [
    ('routine', routine),
    ('name', name),
    ('moves', [for (final m in moves) m.fields]),
  ];
}

final class StretchRoutineMove {
  const StretchRoutineMove({required this.move, required this.holdSec});

  final String move;
  final int holdSec;

  List<(String, Object?)> get fields => [('move', move), ('hold_sec', holdSec)];
}

final class StretchRoutineRemove extends Event {
  const StretchRoutineRemove({required this.routine});

  final String routine;

  @override
  String get type => 'stretch_routine_remove';
  @override
  String get kind => 'StretchRoutineRemove';
  @override
  List<(String, Object?)> get fields => [('routine', routine)];
}

final class WaterLogged extends Event {
  const WaterLogged({required this.id, required this.at, required this.ml});

  final String id;
  final String at;
  final int ml;

  @override
  String get type => 'water';
  @override
  String get kind => 'WaterLogged';
  @override
  List<(String, Object?)> get fields => [('id', id), ('at', at), ('ml', ml)];
}

final class WaterCleared extends Event {
  const WaterCleared({required this.id});

  final String id;

  @override
  String get type => 'water_clear';
  @override
  String get kind => 'WaterCleared';
  @override
  List<(String, Object?)> get fields => [('id', id)];
}

final class FoodEstimate extends Event {
  const FoodEstimate({
    required this.meal,
    required this.label,
    required this.kcalLow,
    required this.kcalHigh,
    this.confirmed = false,
    this.barcode,
    this.brand,
    this.servings,
  });

  final String meal;
  final String label;
  final int kcalLow;
  final int kcalHigh;
  final bool confirmed;
  final String? barcode;
  final String? brand;
  final double? servings;

  FoodEstimate copyWith({String? meal, bool? confirmed}) => FoodEstimate(
    meal: meal ?? this.meal,
    label: label,
    kcalLow: kcalLow,
    kcalHigh: kcalHigh,
    confirmed: confirmed ?? this.confirmed,
    barcode: barcode,
    brand: brand,
    servings: servings,
  );

  @override
  String get type => 'food_estimate';
  @override
  String get kind => 'FoodEstimate';
  @override
  List<(String, Object?)> get fields => [
    ('meal', meal),
    ('label', label),
    ('kcal_low', kcalLow),
    ('kcal_high', kcalHigh),
    ('confirmed', confirmed),
    ('barcode', barcode),
    ('brand', brand),
    ('servings', servings),
  ];
}

final class SessionEdit extends Event {
  const SessionEdit({
    required this.sessionId,
    required this.durationSec,
    this.startedAt,
  });

  final String sessionId;
  final int durationSec;
  final String? startedAt;

  @override
  String get type => 'session_edit';
  @override
  String get kind => 'SessionEdit';
  @override
  List<(String, Object?)> get fields => [
    ('session_id', sessionId),
    ('duration_sec', durationSec),
    ('started_at', startedAt),
  ];
}

final class BodyWeightLogged extends Event {
  const BodyWeightLogged({
    required this.entryId,
    required this.at,
    required this.weight,
  });

  final String entryId;
  final String at;
  final double weight;

  @override
  String get type => 'body_weight';
  @override
  String get kind => 'BodyWeightLogged';
  @override
  List<(String, Object?)> get fields => [
    ('entry_id', entryId),
    ('at', at),
    ('weight', weight),
  ];
}

final class BodyWeightCleared extends Event {
  const BodyWeightCleared({required this.entryId});

  final String entryId;

  @override
  String get type => 'body_weight_clear';
  @override
  String get kind => 'BodyWeightCleared';
  @override
  List<(String, Object?)> get fields => [('entry_id', entryId)];
}

final class CardioStart extends Event {
  const CardioStart({
    required this.entryId,
    required this.activity,
    required this.name,
  });

  final String entryId;
  final String activity;
  final String name;

  @override
  String get type => 'cardio_start';
  @override
  String get kind => 'CardioStart';
  @override
  List<(String, Object?)> get fields => [
    ('entry_id', entryId),
    ('activity', activity),
    ('name', name),
  ];
}

final class CardioLogged extends Event {
  const CardioLogged({
    required this.entryId,
    required this.activity,
    required this.name,
    required this.startedAt,
    required this.durationSec,
    this.distanceM,
    this.rpe,
    this.notes,
  });

  final String entryId;
  final String activity;
  final String name;
  final String startedAt;
  final int durationSec;
  final int? distanceM;
  final double? rpe;
  final String? notes;

  @override
  String get type => 'cardio';
  @override
  String get kind => 'CardioLogged';
  @override
  List<(String, Object?)> get fields => [
    ('entry_id', entryId),
    ('activity', activity),
    ('name', name),
    ('started_at', startedAt),
    ('duration_sec', durationSec),
    ('distance_m', distanceM),
    ('rpe', rpe),
    ('notes', notes),
  ];
}

final class CardioCleared extends Event {
  const CardioCleared({required this.entryId});

  final String entryId;

  @override
  String get type => 'cardio_clear';
  @override
  String get kind => 'CardioCleared';
  @override
  List<(String, Object?)> get fields => [('entry_id', entryId)];
}

final class Entry {
  const Entry(this.seq, this.ts, this.event);

  final int seq;
  final Stamp ts;
  final Event event;

  Entry withEvent(Event event) => Entry(seq, ts, event);
}

/// Writes [events] to the log; an empty result means the write was dropped.
typedef Apply = Future<List<Entry>> Function(List<Event> events, {Stamp? at});

final class _Fields {
  _Fields(this.json);

  final Map<String, Json> json;

  Json? _get(String k) => json[k];

  static JsonPrimitive _primitive(Json v) =>
      v is JsonPrimitive ? v : throw const JsonReject('Not a primitive');

  static String _string(Json v) => switch (v) {
    JsonLiteral(isString: true, :final content) => content,
    _ => throw const JsonReject('Not a string'),
  };

  static int _int(Json v) => parseInt(_primitive(v).content);

  static int _long(Json v) => parseLong(_primitive(v).content);

  static double _double(Json v) => parseDoubleContent(_primitive(v).content);

  static bool _bool(Json v) =>
      parseBoolean(_primitive(v).content) ??
      (throw const JsonReject('Not a boolean'));

  T _required<T>(String k, T Function(Json) read) {
    final v = _get(k);
    if (v == null) throw JsonReject('Missing $k');
    return read(v);
  }

  T _optional<T>(String k, T Function(Json) read, T fallback) {
    final v = _get(k);
    return v == null ? fallback : read(v);
  }

  T? _nullable<T>(String k, T Function(Json) read) {
    final v = _get(k);
    return v == null || v is JsonNull ? null : read(v);
  }

  String str(String k) => _required(k, _string);
  String? strOrNull(String k) => _nullable(k, _string);
  int int32(String k) => _required(k, _int);
  int? int32OrNull(String k) => _nullable(k, _int);
  int long(String k) => _required(k, _long);
  double dbl(String k) => _required(k, _double);
  double? dblOrNull(String k) => _nullable(k, _double);
  bool boolean(String k) => _required(k, _bool);
  bool? boolOrNull(String k) => _nullable(k, _bool);
  bool booleanOr(String k, bool fallback) => _optional(k, _bool, fallback);
  String strOr(String k, String fallback) => _optional(k, _string, fallback);

  static List<T> _list<T>(Json v, T Function(Json) item) => v is JsonArray
      ? [for (final x in v.items) item(x)]
      : throw const JsonReject('Not an array');

  static _Fields _object(Json v) => v is JsonObject
      ? _Fields(v.fields)
      : throw const JsonReject('Not an object');

  List<T> list<T>(String k, T Function(Json) item) =>
      _required(k, (v) => _list(v, item));

  List<T> listOr<T>(String k, T Function(Json) item, List<T> fallback) =>
      _optional(k, (v) => _list(v, item), fallback);

  List<String> strings(String k) => list(k, _string);

  Plan? plan(String k) {
    final v = _get(k);
    if (v is! JsonObject) return null;
    final f = _Fields(v.fields);
    int? n(String k) => f.intLoose(k);
    return switch ((f.strOrNullLoose('kind'), n('weeks'), n('top'), n('lb'))) {
      ('weight', final weeks?, _, final lb?) => WeightPlan(weeks, lb),
      ('reps', _, final top?, final lb?) => RepsPlan(top, lb),
      ('none', _, _, _) => const KeepPlan(),
      _ => null,
    };
  }

  int? intLoose(String k) => switch (_get(k)) {
    JsonLiteral(isString: false, :final content) => toIntOrNull(content),
    _ => null,
  };

  List<int>? intsLoose(String k) => switch (_get(k)) {
    JsonArray(:final items) => switch ([
      for (final x in items)
        if (x case JsonLiteral(isString: false, :final content))
          toIntOrNull(content),
    ]) {
      final xs when xs.length == items.length && !xs.contains(null) => [
        for (final x in xs) x!,
      ],
      _ => null,
    },
    _ => null,
  };

  String? strOrNullLoose(String k) => switch (_get(k)) {
    JsonLiteral(isString: true, :final content) => content,
    _ => null,
  };

  Map<String, int> intMap(String k) => _required(k, (v) {
    final o = _object(v);
    return {for (final e in o.json.entries) e.key: _int(e.value)};
  });

  static T objectOf<T>(Json v, T Function(_Fields) read) => read(_object(v));
}

Event _decodeEvent(_Fields f, String type) => switch (type) {
  'program_start' => ProgramStart(
    fiveRm: f.intMap('five_rm'),
    program: f.str('program'),
  ),
  'program' => ProgramChosen(
    program: f.str('program'),
    perWeek: f.intLoose('per_week'),
  ),
  'increments' => IncrementsSet(
    upperStep: f.int32('upper_step'),
    lowerStep: f.int32('lower_step'),
    cycleBump: f.int32('cycle_bump'),
  ),
  'exercise_define' => ExerciseDefine(
    exercise: f.str('exercise'),
    name: f.str('name'),
    lower: f.boolean('lower'),
  ),
  'day_exercises' => DayExercises(
    program: f.str('program'),
    day: f.str('day'),
    exercises: f.strings('exercises'),
  ),
  'program_define' => ProgramDefine(
    program: f.str('program'),
    name: f.str('name'),
    from: f.str('from'),
    weekdays: f.intsLoose('weekdays'),
    days: f.list(
      'days',
      (d) => _Fields.objectOf(
        d,
        (d) => SplitDay(
          day: d.str('day'),
          title: d.str('title'),
          exercises: d.list(
            'exercises',
            (s) => _Fields.objectOf(
              s,
              (s) => SplitSlot(
                exercise: s.str('exercise'),
                sets: s.int32('sets'),
                reps: s.list('reps', _Fields._int),
                plan: s.plan('progression'),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
  'program_remove' => ProgramRemove(program: f.str('program')),
  'progression' => ProgressionEvent(
    exercise: f.str('exercise'),
    tier: f.str('tier'),
    kindId: f.str('kind'),
    fromWeight: f.int32OrNull('from_weight'),
    toWeight: f.int32('to_weight'),
    fromStage: f.strOrNull('from_stage'),
    toStage: f.str('to_stage'),
    sessionId: f.strOrNull('session_id'),
    fiveRm: f.int32OrNull('five_rm'),
    cycleWeek: f.int32OrNull('cycle_week'),
    cycleBase: f.int32OrNull('cycle_base'),
    scheme: f.strOrNull('scheme'),
  ),
  'session_start' => SessionStart(
    sessionId: f.str('session_id'),
    program: f.str('program'),
    day: f.str('day'),
    mode: f.strOr('mode', 'program'),
    counts: f.booleanOr('counts', true),
  ),
  'set' => SetLogged(
    sessionId: f.str('session_id'),
    exercise: f.str('exercise'),
    tier: f.str('tier'),
    stage: f.str('stage'),
    setIndex: f.int32('set_index'),
    targetReps: f.int32('target_reps'),
    actualReps: f.int32('actual_reps'),
    targetWeight: f.int32('target_weight'),
    weight: f.int32('weight'),
    amrap: f.boolean('amrap'),
    restSec: f.int32OrNull('rest_sec'),
    restTargetSec: f.int32OrNull('rest_target_sec'),
    rpe: f.dblOrNull('rpe'),
    addedLb: f.dblOrNull('added_lb'),
    bodyweightLb: f.dblOrNull('bodyweight_lb'),
    sets: f.int32OrNull('sets'),
    left: f.int32OrNull('left'),
    right: f.int32OrNull('right'),
    seconds: f.int32OrNull('seconds'),
    targetSeconds: f.int32OrNull('target_seconds'),
    maxAttempt: f.booleanOr('max_attempt', false),
  ),
  'exercise_swap' => ExerciseSwap(
    sessionId: f.str('session_id'),
    exercise: f.str('exercise'),
    tier: f.str('tier'),
    substitute: f.strOrNull('substitute'),
  ),
  'exercise_remap' => ExerciseRemap(
    from: f.str('from'),
    to: f.str('to'),
    bodyweight: f.booleanOr('bodyweight', false),
  ),
  'set_clear' => SetCleared(
    sessionId: f.str('session_id'),
    exercise: f.str('exercise'),
    tier: f.str('tier'),
    setIndex: f.int32('set_index'),
  ),
  'session_end' => SessionEnd(
    sessionId: f.str('session_id'),
    program: f.str('program'),
    day: f.str('day'),
    startedAt: f.str('started_at'),
    durationSec: f.long('duration_sec'),
    counts: f.boolOrNull('counts'),
  ),
  'session_discard' => SessionDiscard(sessionId: f.str('session_id')),
  'one_off' => OneOff(
    id: f.str('id'),
    exercise: f.str('exercise'),
    setIndex: f.int32('set_index'),
    actualReps: f.int32('actual_reps'),
    weight: f.int32('weight'),
    addedLb: f.dblOrNull('added_lb'),
    bodyweightLb: f.dblOrNull('bodyweight_lb'),
    left: f.int32OrNull('left'),
    right: f.int32OrNull('right'),
    seconds: f.int32OrNull('seconds'),
    maxAttempt: f.booleanOr('max_attempt', false),
  ),
  'one_off_clear' => OneOffCleared(id: f.str('id')),
  'exercise_meta' => ExerciseMeta(
    exercise: f.str('exercise'),
    bodyweightFactor: f.dblOrNull('bodyweight_factor'),
    parent: f.strOrNull('parent'),
    parentRatio: f.dblOrNull('parent_ratio'),
  ),
  'stretch' => StretchLogged(
    id: f.str('id'),
    at: f.str('at'),
    routine: f.str('routine'),
    durationSec: f.long('duration_sec'),
    moves: f.listOr('moves', _Fields._string, const []),
  ),
  'stretch_clear' => StretchCleared(id: f.str('id')),
  'stretch_routine_define' => StretchRoutineDefine(
    routine: f.str('routine'),
    name: f.str('name'),
    moves: f.list(
      'moves',
      (m) => _Fields.objectOf(
        m,
        (m) => StretchRoutineMove(
          move: m.str('move'),
          holdSec: m.int32('hold_sec'),
        ),
      ),
    ),
  ),
  'stretch_routine_remove' => StretchRoutineRemove(routine: f.str('routine')),
  'water' => WaterLogged(id: f.str('id'), at: f.str('at'), ml: f.int32('ml')),
  'water_clear' => WaterCleared(id: f.str('id')),
  'food_estimate' => FoodEstimate(
    meal: f.str('meal'),
    label: f.str('label'),
    kcalLow: f.int32('kcal_low'),
    kcalHigh: f.int32('kcal_high'),
    confirmed: f.booleanOr('confirmed', false),
    barcode: f.strOrNull('barcode'),
    brand: f.strOrNull('brand'),
    servings: f.dblOrNull('servings'),
  ),
  'session_edit' => SessionEdit(
    sessionId: f.str('session_id'),
    durationSec: f.long('duration_sec'),
    startedAt: f.strOrNull('started_at'),
  ),
  'body_weight' => BodyWeightLogged(
    entryId: f.str('entry_id'),
    at: f.str('at'),
    weight: f.dbl('weight'),
  ),
  'body_weight_clear' => BodyWeightCleared(entryId: f.str('entry_id')),
  'cardio_start' => CardioStart(
    entryId: f.str('entry_id'),
    activity: f.str('activity'),
    name: f.str('name'),
  ),
  'cardio' => CardioLogged(
    entryId: f.str('entry_id'),
    activity: f.str('activity'),
    name: f.str('name'),
    startedAt: f.str('started_at'),
    durationSec: f.long('duration_sec'),
    distanceM: f.int32OrNull('distance_m'),
    rpe: f.dblOrNull('rpe'),
    notes: f.strOrNull('notes'),
  ),
  'cardio_clear' => CardioCleared(entryId: f.str('entry_id')),
  _ => throw JsonReject('Unknown type $type'),
};

abstract final class LogCodec {
  static const version = 2;

  static Entry? decode(String line) {
    try {
      final obj = parseJson(line);
      if (obj is! JsonObject) return null;
      final v = obj.fields['v'];
      if (v == null || _Fields._int(v) != version) return null;
      final type = switch (obj.fields['type']) {
        JsonLiteral(:final content) => content,
        JsonNull() || null => throw const JsonReject('No type'),
        _ => throw const JsonReject('Type is not a primitive'),
      };
      final event = _decodeEvent(_Fields(obj.fields), type);
      final seq = obj.fields['seq'];
      final ts = obj.fields['ts'];
      if (seq == null || ts == null) return null;
      final stamp = Stamp.tryParse(_Fields._primitive(ts).content);
      if (stamp == null) return null;
      return Entry(_Fields._long(seq), stamp, event);
    } on JsonReject {
      return null;
    }
  }

  static int? seqOf(String line) {
    try {
      return switch (parseJson(line)) {
        JsonObject(fields: {'seq': final seq}) => _Fields._long(seq),
        _ => null,
      };
    } on JsonReject {
      return null;
    }
  }

  static String encode(Entry entry) {
    final out = StringBuffer('{"v":$version,"seq":${entry.seq},"ts":')
      ..write(quote(entry.ts.format()))
      ..write(',"type":')
      ..write(quote(entry.event.type));
    for (final (k, v) in entry.event.fields) {
      if (v == null) continue;
      out
        ..write(',')
        ..write(quote(k))
        ..write(':')
        ..write(_value(v));
    }
    out.write('}');
    return out.toString();
  }

  static String _value(Object v) => switch (v) {
    String() => quote(v),
    int() => '$v',
    double() => doubleToString(v),
    bool() => '$v',
    List<(String, Object?)>() =>
      '{${[for (final (k, x) in v)
        if (x != null) '${quote(k)}:${_value(x)}'].join(',')}}',
    Map<String, int>() =>
      '{${[for (final e in v.entries) '${quote(e.key)}:${e.value}'].join(',')}}',
    List() => '[${[for (final x in v) _value(x as Object)].join(',')}]',
    _ => throw ArgumentError('Cannot encode $v'),
  };
}
