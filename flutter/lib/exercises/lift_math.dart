import '../engine/cycle.dart';
import '../engine/norms.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../log/standing.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../log/builtins.dart';
import '../log/events.dart';
import '../workout/format.dart';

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

/// What a standing ranks: [lb], from the heaviest recent single when
/// tested, else the best estimated 1RM, which the set [from] gives.
final class Rated {
  const Rated(this.lb, {this.from});

  final int lb;
  final SetLogged? from;

  /// "Tested 1RM 315 lb" or "Estimated 1RM 271 lb from 240 lb × 4".
  String get what => switch (from) {
    null => 'Tested 1RM $lb lb',
    final s =>
      'Estimated 1RM $lb lb from ${loadTimes(s.weight, '${s.actualReps}')}',
  };
}

/// The number [log]'s standing ranks, from its last [standingDays] days: the
/// higher of its heaviest tested single and the best estimated 1RM of sets
/// of two or more.
Rated? rated(ExerciseLog log) {
  if (log.bests.isEmpty) return null;
  final from = log.bests.last.at.minusDays(standingDays);
  final done = [
    for (final (s, sets) in log.sessions)
      if (!s.startedAt.isBefore(from))
        for (final x in sets)
          if (x.actualReps > 0) x,
  ];
  int? most(Iterable<int> xs) =>
      xs.fold<int?>(null, (a, b) => a == null || b > a ? b : a);
  final single = most([
    for (final x in done)
      if (x.testedSingle) x.weight,
  ]);
  Rated? estimate;
  for (final x in done) {
    if (x.actualReps < 2) continue;
    final e = epleyInt(x.weight, x.actualReps);
    if (estimate == null || e > estimate.lb) estimate = Rated(e, from: x);
  }
  return single != null && single >= (estimate?.lb ?? 0)
      ? Rated(single)
      : estimate;
}

/// Each competition lift's [rated] number; a lift never logged is left out.
Map<NormLift, Rated> ratedLifts(AppState state) {
  final logs = {for (final l in state.exerciseLogs()) l.id: l};
  return {
    for (final l in NormLift.lifts)
      if (logs[l.id] case final log?) l: ?rated(log),
  };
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

/// 1st, 2nd, 3rd, 11th, 62nd.
String ordinal(int n) =>
    '$n${n % 100 >= 11 && n % 100 <= 13 ? 'th' : switch (n % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}';

/// "men at 181 lb, age 34", or "ages 24 to 34" with no birth year; [space]
/// keeps the age from breaking across lines.
String describePeer(Peer peer, [String space = ' ']) {
  final age = peer.age;
  return '${peer.female ? 'women' : 'men'} at '
      '${roundToInt(peer.bodyLb)} lb, '
      '${age == null ? 'ages${space}24${space}to${space}34' : 'age$space${roundToInt(age)}'}';
}

/// Whose lifts the curve is drawn from, and what the lifter's own number is.
String normsSource() =>
    'Compared with the first raw, drug-tested meet of '
    '${thousands(Norms.lifters)} lifters, ${Norms.fromYear} to '
    '${Norms.toYear}, from OpenPowerlifting. Yours is your heaviest single '
    'at RPE 10 or marked Max attempt in the last $standingDays days, or your '
    'best estimated 1RM from more reps if that is higher; theirs are single '
    'lifts judged in competition.';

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
