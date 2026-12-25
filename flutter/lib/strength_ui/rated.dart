import '../engine/norms.dart';
import '../log/app_state.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/standing.dart';
import '../log/stats.dart';
import '../workout/format.dart';

/// 1st, 2nd, 3rd, 11th, 62nd.
String ordinal(int n) =>
    '$n${n % 100 >= 11 && n % 100 <= 13 ? 'th' : switch (n % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}';

/// "men at 181 lb, age 34", or "ages 24 to 34" with no birth year; [space]
/// keeps the age from breaking across lines on screen.
String describe(Peer peer, [String space = ' ']) =>
    '${peer.female ? 'women' : 'men'} at ${roundToInt(peer.bodyLb)} lb, '
    '${peer.age == null ? 'ages${space}24${space}to${space}34' : 'age$space${roundToInt(peer.age!)}'}';

String normsSource() =>
    'Compared with the first raw, drug-tested meet of ${thousands(Norms.lifters)} lifters, ${Norms.fromYear} to ${Norms.toYear}, from OpenPowerlifting. '
    'Yours is your heaviest single at RPE 10 or marked Max attempt in the last $standingDays days, or your best estimated 1RM from more reps if that is higher; '
    'theirs are single lifts judged in competition.';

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

/// The number [log]'s standing ranks, from its last [standingDays] days, as
/// `rated` in `ui/Exercises.kt`.
Rated? rated(ExerciseLog log) {
  final done = _recent(log);
  int? most(Iterable<int> xs) =>
      xs.isEmpty ? null : xs.reduce((a, b) => a > b ? a : b);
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

List<SetLogged> _recent(ExerciseLog log) {
  if (log.bests.isEmpty) return const [];
  final from = log.bests.last.at.minusDays(standingDays);
  return [
    for (final (s, sets) in log.sessions)
      if (!s.startedAt.isBefore(from))
        for (final x in sets)
          if (x.actualReps > 0) x,
  ];
}

/// Each competition lift's [rated] number; a lift never logged is left out.
Map<NormLift, Rated> ratedLifts(AppState state) {
  final logs = {for (final l in state.exerciseLogs()) l.id: l};
  return {
    for (final l in NormLift.lifts)
      if (logs[l.id] case final log?) l: ?rated(log),
  };
}

Set<NormLift> untestedLifts(AppState state, Map<NormLift, Rated> rated) {
  final logs = {for (final l in state.exerciseLogs()) l.id: l};
  return {
    for (final l in NormLift.lifts)
      if (!rated.containsKey(l))
        if (logs[l.id] case final log?)
          if (_recent(log).any((x) => x.actualReps == 1 && x.weight > 0)) l,
  };
}
