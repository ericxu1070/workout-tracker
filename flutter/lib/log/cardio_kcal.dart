import '../engine/mets.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'kotlin.dart';

/// [bodyLb] is the body weight in effect on the session's day.
typedef CardioKcalInput = ({
  String activity,
  int? distanceM,
  int durationSec,
  double? bodyLb,
});

double? cardioKcal(CardioKcalInput session) {
  final met = Mets.of(session.activity, session.distanceM, session.durationSec);
  final lb = session.bodyLb;
  return met == null || lb == null
      ? null
      : Mets.kcal(met.value, lb, session.durationSec);
}

extension CardioKcal on Cardio {
  /// At the body weight in effect on the session's own day.
  double? kcal(DayValues daily) => cardioKcal(_input(this, daily));
}

CardioKcalInput _input(Cardio c, DayValues daily) => (
  activity: c.activity,
  distanceM: c.distanceM,
  durationSec: c.durationSec,
  bodyLb: daily.inEffect(c.startedAt.toLocalDate()),
);

String? cardioKcalText(Iterable<Cardio> sessions, DayValues daily) =>
    kcalText([for (final c in sessions) _input(c, daily)]);

/// Each session's kcal rounded to 10, then summed, so a week's total is the
/// sum of the rows it lists.
String? kcalText(List<CardioKcalInput> sessions) {
  final rated = sessions.where(
    (s) => Mets.of(s.activity, s.distanceM, s.durationSec) != null,
  );
  if (rated.isEmpty) return null;
  final known = rated.map(cardioKcal).nonNulls;
  if (known.isEmpty) return 'kcal needs a weigh-in';
  final sum = known.fold(0, (sum, k) => sum + mathRound(k / 10) * 10);
  return 'about ${_grouped(sum)} kcal';
}

String _grouped(int n) {
  final digits = n.abs().toString();
  final groups = [
    for (var end = digits.length; end > 0; end -= 3)
      digits.substring(end < 3 ? 0 : end - 3, end),
  ].reversed.join(',');
  return n < 0 ? '-$groups' : groups;
}
