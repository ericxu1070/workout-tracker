import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../log/builtins.dart';

/// A single logged: [lb] lifted once in the workout at [at].
final class Single {
  const Single(this.at, this.lb);

  final Stamp at;
  final int lb;
}

/// Each workout's heaviest tested single of [log], oldest first; none for a
/// bodyweight move, whose set weight is not its load.
List<Single> singles(ExerciseLog log) => log.builtins.calisthenics(log.id)
    ? const []
    : [
        for (final (s, sets) in log.sessions)
          if (sets
                  .where((x) => x.testedSingle)
                  .map((x) => x.weight)
                  .fold<int?>(null, (a, b) => a == null || b > a ? b : a)
              case final lb?)
            Single(s.startedAt, lb),
      ];

/// The tested 1RM: the heaviest tested single, on the first day it was lifted.
Single? testedMax(ExerciseLog log) => singles(
  log,
).fold<Single?>(null, (best, s) => best == null || s.lb > best.lb ? s : best);

/// The tested 1RM at each of [times], from the first single on.
List<Single> testedMaxes(ExerciseLog log, List<Stamp> times) {
  final all = singles(log);
  return [
    for (final t in times)
      if (all
              .where((s) => !s.at.isAfter(t))
              .map((s) => s.lb)
              .fold<int?>(null, (a, b) => a == null || b > a ? b : a)
          case final lb?)
        Single(t, lb),
  ];
}

/// What [ex] does next in the program being run: GZCLP's tiers, a split's
/// waves, or the preset cycle.
List<(String, String)> nextTime(AppState state, String ex) {
  final program = state.program;
  if (program.gzclp) {
    return [
      for (final t in const [Tier.t1, Tier.t2, Tier.t3])
        if (state.gz[(ex, t)] case final s?)
          (
            'GZCLP ${t.label}',
            '${Schemes.of(t)[s.stage].display} at ${s.weight} lb',
          ),
    ];
  }
  if (program.custom) {
    final planned = {
      for (final d in program.days)
        for (final s in d.slots)
          if (s.ex == ex && s.plan != null) s.stateKey: s,
    };
    return [
      for (final MapEntry(key: k, value: c) in state.custom.entries)
        if (k.$1 == ex)
          if (Wave.of(k.$2) case final wave?)
            (
              wave.display,
              'Week ${c.week + 1} of ${wave.weeks.length}, '
                  '${wave.weeks[c.week].display} at '
                  '${Cycle.weight(c, state.step(ex))} lb',
            )
          else if (planned[k.$2] case final slot?)
            (
              '${slot.wave!.sets} × ${slot.wave!.reps.first}',
              '${state.exercise(slot).scheme.display} at ${c.base} lb, '
                  '${planText(slot.plan!, hold: state.builtins.hold(ex))}',
            ),
    ];
  }
  return [
    if (state.cycle[ex] case final c?)
      (
        'Cycle',
        'Week ${c.week + 1} of ${Cycle.weeks.length}, '
            '${Cycle.weeks[c.week].display} at '
            '${Cycle.weight(c, state.step(ex))} lb',
      ),
  ];
}

/// Every exercise [state] knows and has not logged, A to Z, less any merged
/// into another.
List<Move> libraryMoves(AppState state, Set<String> logged) => sortedWith([
  for (final m in state.moves.values)
    if (!logged.contains(m.id) && !state.remappedFrom.contains(m.id)) m,
], (a, b) => lowercase(a.name).compareTo(lowercase(b.name)));

/// Whether a move is held for time (isometric: a plank, a dead hang) or
/// done for reps (dynamic), as the catalog sorts them.
enum MoveType {
  hold('Isometric'),
  reps('Dynamic');

  const MoveType(this.label);

  final String label;

  static MoveType of(String id) => const Builtins().hold(id) ? hold : reps;
}

/// The library's three filters; null lets every exercise through.
final class LibraryFilter {
  const LibraryFilter({this.muscle, this.equipment, this.type});

  final Muscle? muscle;
  final Equipment? equipment;
  final MoveType? type;

  bool get any => muscle != null || equipment != null || type != null;

  bool keeps(String id) =>
      (muscle == null ||
          (const Builtins().targets(id)?.primary ?? const []).contains(
            muscle,
          )) &&
      (equipment == null || const Builtins().gear(id) == equipment) &&
      (type == null || MoveType.of(id) == type);

  LibraryFilter withMuscle(Muscle? m) =>
      LibraryFilter(muscle: m, equipment: equipment, type: type);

  LibraryFilter withEquipment(Equipment? e) =>
      LibraryFilter(muscle: muscle, equipment: e, type: type);

  LibraryFilter withType(MoveType? t) =>
      LibraryFilter(muscle: muscle, equipment: equipment, type: t);

  @override
  bool operator ==(Object other) =>
      other is LibraryFilter &&
      other.muscle == muscle &&
      other.equipment == equipment &&
      other.type == type;

  @override
  int get hashCode => Object.hash(muscle, equipment, type);
}

/// The muscles some move in [ids] trains most, and the equipment they use,
/// in their own order: the filters' choices.
(List<Muscle>, List<Equipment>) filterChoices(Iterable<String> ids) {
  final muscles = {
    for (final id in ids) ...?const Builtins().targets(id)?.primary,
  };
  final gear = {for (final id in ids) const Builtins().gear(id)};
  return (
    [
      for (final m in Muscle.values)
        if (muscles.contains(m)) m,
    ],
    [
      for (final e in Equipment.values)
        if (gear.contains(e)) e,
    ],
  );
}

/// The muscles [id] trains most, for its row: "Quads, glutes".
String? primaryMuscles(String id) => switch (const Builtins().targets(id)) {
  null => null,
  final t => [
    for (final (i, m) in t.primary.indexed)
      i == 0 ? m.label : lowercase(m.label),
  ].join(', '),
};
