import '../engine/norms.dart';
import '../home/format.dart';
import '../log/app_state.dart';
import '../log/kotlin.dart';
import '../log/standing.dart';
import '../log/stats.dart';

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
    '${peer.female ? 'women' : 'men'} at ${roundToInt(peer.bodyKg / Norms.kgPerLb)} lb, '
    '${peer.age == null ? 'ages${space}24${space}to${space}34' : 'age$space${roundToInt(peer.age!)}'}';

String normsSource() =>
    'Compared with the first raw, drug-tested meet of ${thousands(Norms.lifters)} lifters, ${Norms.fromYear} to ${Norms.toYear}, from OpenPowerlifting. '
    'Yours is your heaviest single of the last $standingDays days, or your best estimated 1RM from more reps if that is higher; '
    'theirs are single lifts judged in competition.';

/// What a standing ranks: [lb], from the heaviest recent single when
/// [tested], else the best estimated 1RM.
final class Rated {
  const Rated(this.lb, {required this.tested});

  final int lb;
  final bool tested;

  String get what => '${tested ? 'Tested' : 'Estimated'} 1RM $lb lb';
}

/// The number [log]'s standing ranks, from its last [standingDays] days, as
/// `rated` in `ui/Exercises.kt`.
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
      xs.isEmpty ? null : xs.reduce((a, b) => a > b ? a : b);
  final single = most([
    for (final x in done)
      if (x.actualReps == 1 && x.weight > 0) x.weight,
  ]);
  final estimate = most([
    for (final x in done)
      if (x.actualReps > 1) epleyInt(x.weight, x.actualReps),
  ]);
  if (single != null && single >= (estimate ?? 0)) {
    return Rated(single, tested: true);
  }
  return estimate == null ? null : Rated(estimate, tested: false);
}

/// Each competition lift's [rated] number; a lift never logged is left out.
Map<NormLift, Rated> ratedLifts(AppState state) {
  final logs = {for (final l in state.exerciseLogs()) l.id: l};
  return {
    for (final l in NormLift.lifts)
      if (logs[l.id] case final log?) l: ?rated(log),
  };
}

/// [v] as Java's `"%.Nf"` prints it: the shortest decimal of [v] rounded
/// half up to [places].
String javaFixed(double v, int places) {
  final s = doubleToString(v.abs());
  if (s.contains('E')) return v.toStringAsFixed(places);
  final [whole, frac] = s.split('.');
  final digits = BigInt.parse(
    whole + frac.padRight(places + 1, '0').substring(0, places),
  );
  final up = frac.length > places && frac.codeUnitAt(places) >= 0x35;
  final n = (digits + (up ? BigInt.one : BigInt.zero)).toString().padLeft(
    places + 1,
    '0',
  );
  final text = places == 0
      ? n
      : '${n.substring(0, n.length - places)}.${n.substring(n.length - places)}';
  return v < 0 && n.runes.any((c) => c != 0x30) ? '-$text' : text;
}

/// "1.45×".
String ratioText(double r) => '${javaFixed(r, 2)}×';
