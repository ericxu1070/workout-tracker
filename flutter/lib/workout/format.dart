import '../engine/plates.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/time.dart';

String lb(int w) => '$w lb';

String rpeText(double r) => r % 1 == 0 ? '${r.toInt()}' : '$r';

/// Reps or seconds as `repsText` prints them, each number kept with its
/// unit and side mark, so a drawn line breaks only after a comma.
String repsDrawn(String text) =>
    text.replaceAll(' ', ' ').replaceAll(', ', ', ');

String minutesText(int totalSec) {
  final s = totalSec < 0 ? 0 : totalSec;
  final m = (s + 30) ~/ 60;
  if (m == 0 && s > 0) return '<1 min';
  if (m < 60) return '$m min';
  if (m % 60 == 0) return '${m ~/ 60} hr';
  return '${m ~/ 60} hr ${m % 60} min';
}

String _two(int n) => n.toString().padLeft(2, '0');

String clockText(int totalSec) {
  final s = totalSec < 0 ? 0 : totalSec;
  final h = s ~/ 3600;
  final m = s % 3600 ~/ 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s % 60)}' : '$m:${_two(s % 60)}';
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Today, Yesterday, Tomorrow, or Sun, Nov 8.
String dayText(Day d, Day today) {
  if (d == today) return 'Today';
  if (d == today.minusDays(1)) return 'Yesterday';
  if (d == today.plusDays(1)) return 'Tomorrow';
  return '${_days[d.dayOfWeek - 1]}, ${_months[d.month - 1]} ${d.day}';
}

/// 7:02 AM.
String timeText(Stamp t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Today, 7:02 AM; Sun, Nov 8, 7:02 AM.
String dayTimeText(Stamp t, Day today) =>
    '${dayText(t.toLocalDate(), today)}, ${timeText(t)}';

/// "T1 · 5×3+" or "Week 2 of 3 · 3×10".
String detail(Exercise ex) => ex.tier.cyclic
    ? 'Week ${(ex.week ?? 0) + 1} of ${ex.weeks.length} · ${ex.scheme.display}'
    : '${ex.tier.label} · ${ex.scheme.display}';

/// Warm-ups go before a GZCLP T1 lift and before a split's barbell lift on a
/// week of 6 reps or fewer.
bool warmsUp(Exercise ex) =>
    ex.tier == Tier.t1 ||
    (ex.tier == Tier.custom &&
        Catalog.barbell.contains(ex.id) &&
        ex.scheme.reps <= 6);

extension Prescribe on Plates {
  /// A barbell lift's target rounded to the nearest weight the plates make;
  /// the log keeps the engine's weight.
  Exercise prescribe(Exercise ex) => switch (ex.weight) {
    final w? when Catalog.barbell.contains(ex.id) => Exercise(
      ex.id,
      ex.name,
      ex.tier,
      ex.scheme,
      round(w),
      week: ex.week,
      swappedFrom: ex.swappedFrom,
      wave: ex.wave,
    ),
    _ => ex,
  };

  /// "45, 25, 2.5 a side", "Empty bar", or null when the plates cannot make
  /// [total].
  String? perSideLabel(int total) => switch (perSide(total)) {
    null => null,
    [] => 'Empty bar',
    final side => '${side.map(Plates.label).join(', ')} a side',
  };
}
