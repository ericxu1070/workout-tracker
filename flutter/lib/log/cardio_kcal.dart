import '../engine/mets.dart';

/// A cardio session as the kcal estimate reads it: [bodyLb] is the body weight
/// in effect on its day, null before the first weigh-in.
typedef CardioKcalInput = ({
  String activity,
  int? distanceM,
  int durationSec,
  double? bodyLb,
});

/// Estimated kcal for [session]; null with no MET for it or no weigh-in by
/// then.
double? cardioKcal(CardioKcalInput session) {
  final met = Mets.of(session.activity, session.distanceM, session.durationSec);
  final lb = session.bodyLb;
  return met == null || lb == null
      ? null
      : Mets.kcal(met.value, lb, session.durationSec);
}

/// The estimate [sessions] show, never stored and never set against food: each
/// one's kcal rounded to 10, then summed ("about 390 kcal"), a note when none
/// can be estimated yet for want of a weigh-in, or null when none has a MET.
String? kcalText(List<CardioKcalInput> sessions) {
  final rated = sessions.where(
    (s) => Mets.of(s.activity, s.distanceM, s.durationSec) != null,
  );
  if (rated.isEmpty) return null;
  final known = rated.map(cardioKcal).nonNulls;
  if (known.isEmpty) return 'kcal needs a weigh-in';
  final sum = known.fold(0, (sum, k) => sum + _roundHalfUp(k / 10) * 10);
  return 'about ${_grouped(sum)} kcal';
}

int _roundHalfUp(double x) {
  if (x.isNaN) return 0;
  if (x >= 9223372036854775807.0) return 9223372036854775807;
  if (x <= -9223372036854775808.0) return -9223372036854775808;
  final f = x.floor();
  return x - f >= 0.5 ? f + 1 : f;
}

String _grouped(int n) {
  final digits = n.abs().toString();
  final groups = [
    for (var end = digits.length; end > 0; end -= 3)
      digits.substring(end < 3 ? 0 : end - 3, end),
  ].reversed.join(',');
  return n < 0 ? '-$groups' : groups;
}
