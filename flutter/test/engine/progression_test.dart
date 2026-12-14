import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/ladders.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/strength.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/strength_state.dart';

import 'cases.dart';

Object? _throws(Object? Function() run) {
  try {
    return run();
  } on ArgumentError {
    return 'throws';
  }
}

Map<String, Object?> _lift(LiftState s) => {
  'weight': s.weight,
  'stage': s.stage,
  'cycleStart': s.cycleStart,
};

LiftState _state(Object? j) {
  final m = j as Input;
  return LiftState(
    m['weight'] as int,
    m['stage'] as int,
    m['cycleStart'] as int,
  );
}

List<int?> _reps(Object? j) => (j as List<Object?>).cast<int?>();

Tier _tier(Object? j) => Tier.of(j as String)!;

ExerciseMeta? _meta(String id, Object? j) => switch (j) {
  final Input m => ExerciseMeta(
    exercise: id,
    bodyweightFactor: numOrNull(m['factor']),
    parent: m['parent'] as String?,
  ),
  _ => null,
};

Object _outcome(Outcome o) => switch (o) {
  Change(:final kind, :final to) => {'kind': kind.id, 'to': _lift(to)},
  Unchanged() => 'unchanged',
  NeedsFiveRm() => 'needsFiveRm',
};

Object? _progression(Input i) => switch (i['fn']) {
  'progress' => _throws(
    () => _outcome(
      Progression.progress(
        _tier(i['tier']),
        _state(i['state']),
        _reps(i['reps']),
        i['increment'] as int,
        i['bump'] as int,
      ),
    ),
  ),
  'manualEdit' => _lift(
    Progression.manualEdit(_state(i['state']), i['weight'] as int),
  ),
  'fiveRm' => {
    't1': Progression.t1FromFiveRm(i['fiveRm'] as int),
    't2': Progression.t2FromFiveRm(i['fiveRm'] as int),
    'cycleBase': Cycle.baseFromFiveRm(i['fiveRm'] as int),
    't1Reset': _lift(Progression.t1Reset(i['fiveRm'] as int)),
  },
  final fn => throw StateError('no case $fn'),
};

Object? _cycle(Input i) {
  final id = i['id'] as String;
  final [upper, lower, bump] = (i['increments'] as List<Object?>).cast<int>();
  final meta = _meta(id, i['meta']);
  final state = AppState(
    increments: Increments(upper, lower, bump),
    exerciseMeta: {id: ?meta},
  );
  final step = state.step(id);
  final base = i['base'] as int;
  final s = CycleState(base, i['week'] as int);
  final key = i['wave'] as String?;
  final weeks = (key == null ? null : Wave.of(key))?.weeks ?? Cycle.weeks;
  final advance = Cycle.advance(s, _reps(i['reps']), state.bump(id), weeks);
  final edit = Cycle.manualEdit(s, i['edit'] as int, step);
  return {
    'step': step,
    'bump': state.bump(id),
    'weights': [
      for (var w = -1; w <= 3; w++) Cycle.weight(CycleState(base, w), step),
    ],
    'advance': advance == null
        ? null
        : {
            'kind': advance.$1.id,
            'base': advance.$2.base,
            'week': advance.$2.week,
          },
    'edit': {'base': edit.base, 'week': edit.week},
  };
}

Object? _schemes(Input i) => switch (i['fn']) {
  'of' => {
    'schemes': [
      for (final s in Schemes.of(_tier(i['tier'])))
        [s.sets, s.reps, s.amrap, s.label, s.display],
    ],
    'targetRir': targetRir(_tier(i['tier'])),
    'rest': _tier(i['tier']).defaultRestSec,
    'label': _tier(i['tier']).label,
  },
  'stageIndex' => Schemes.stageIndex(_tier(i['tier']), i['label'] as String),
  'wave' => switch (Wave.of(i['key'] as String)) {
    final w? => {
      'sets': w.sets,
      'reps': w.reps,
      'key': w.key,
      'display': w.display,
      'valid': w.valid,
      'weeks': [for (final s in w.weeks) s.label],
    },
    null => null,
  },
  'restSec' => Wave.restSec(i['reps'] as int),
  final fn => throw StateError('no case $fn'),
};

Object? _strength(Input i) => _throws(
  () => switch (i['fn']) {
    'e1rm' =>
      i['rir'] == null
          ? e1rm(num_(i['load']), i['reps'] as int)
          : e1rm(num_(i['load']), i['reps'] as int, num_(i['rir'])),
    'epley' => epley(num_(i['load']), i['reps'] as int),
    'epleyInt' => epleyInt(i['weight'] as int, i['reps'] as int),
    'epleyLoad' => epleyLoad(i['e1rm'] as int, i['reps'] as int),
    'suggestLoad' => suggestLoad(
      num_(i['e1rm']),
      i['reps'] as int,
      num_(i['rir']),
    ),
    'updateEma' =>
      i['up'] == null
          ? updateEma(numOrNull(i['current']), num_(i['observation']))
          : updateEma(
              numOrNull(i['current']),
              num_(i['observation']),
              num_(i['up']),
              num_(i['down']),
            ),
    'rirForSet' => rirForSet(
      numOrNull(i['rpe']),
      i['amrap'] as bool,
      i['missed'] as bool,
    ),
    'prescribedReps' => StrengthState.parsePrescribedReps(
      i['stage'] as String,
      i['tier'] as String?,
    ),
    final fn => throw StateError('no case $fn'),
  },
);

Object? _load(Input i) {
  final id = i['id'] as String;
  final meta = _meta(id, i['meta']);
  switch (i['fn']) {
    case 'id':
      final t = const Builtins().targets(id);
      return {
        'step': Ladders.step(id),
        'ladder': Ladders.of(id),
        'next': Ladders.next(id),
        'factor': const Builtins().baseFactor(id),
        'calisthenics': const Builtins().calisthenics(id),
        'equipment': const Builtins().gear(id).label,
        'harder': harderVariation(id),
        'assisted': isAssisted(id),
        'muscles': t == null
            ? null
            : {
                'primary': [for (final m in t.primary) m.constant],
                'secondary': [for (final m in t.secondary) m.constant],
              },
      };
    case 'calisthenics':
      final sets = [
        for (final (n, reps)
            in (i['reps'] as List<Object?>).cast<int>().indexed)
          SetLogged(
            sessionId: 's',
            exercise: id,
            tier: 'custom',
            stage: '',
            setIndex: n,
            targetReps: reps,
            actualReps: reps,
            targetWeight: 0,
            weight: 0,
            amrap: false,
          ),
      ];
      return calisthenicsProgression(id, sets, meta).suggestion;
    case 'load':
      final w = num_(i['weight']);
      final bw = numOrNull(i['bodyweight']);
      return {
        'effective': effectiveLoad(
          const Builtins(),
          id,
          w,
          numOrNull(i['added']),
          bw,
          meta,
        ),
        'field': _throws(
          () => weightFieldFor(const Builtins(), id, w, bw, meta),
        ),
        'factor': const Builtins().factor(id, meta),
        'signed': signedAdded(id, w, meta),
        'assisted': isAssisted(id, meta),
      };
  }
  throw StateError('no case ${i['fn']}');
}

void main() {
  replay('progression', 0, _progression);
  replay('cycle', 0, _cycle);
  replay('schemes', 0, _schemes);
  replay('round5', 0, (i) => _throws(() => round5(num_(i['lb']))));
  replay('strength', 0, _strength);
  replay('load', 0, _load);
}
