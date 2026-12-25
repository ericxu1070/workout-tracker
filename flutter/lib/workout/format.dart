import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/time.dart';
import '../log/builtins.dart';

String lb(int w) => '$w lb';

/// The weight a lift is set to: "225 lb", or "Body weight" with none added.
String targetText(int w) => w == 0 ? 'Body weight' : lb(w);

/// A set's load and reps, "225 lb × 5"; the reps alone, "20" or "57 s",
/// when it held no weight.
String loadTimes(int weight, String reps) =>
    weight == 0 ? repsDrawn(reps) : '${lb(weight)} × ${repsDrawn(reps)}';

/// " at 225 lb" after a count of sets; nothing when they held no weight.
String atLoad(int weight) => weight == 0 ? '' : ' at ${lb(weight)}';

/// The heaviest weight a wheel turns to; more can be typed.
const maxLb = 1500;

String rpeText(double r) => r % 1 == 0 ? '${r.toInt()}' : '$r';

/// Reps or seconds as `repsText` prints them, each number kept with its
/// unit and side mark, so a drawn line breaks only after a comma.
String repsDrawn(String text) =>
    text.replaceAll(' ', ' ').replaceAll(', ', ', ');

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

/// "T1 · 5×3+", "Week 2 of 3 · 3×10" or "3×9 · Reps to 10, then +5 lb".
String detail(Exercise ex) => switch (ex.plan) {
  final plan? =>
    '${ex.scheme.display} · '
        '${planText(plan, hold: const Builtins().hold(ex.id))}',
  null when ex.tier.cyclic =>
    'Week ${(ex.week ?? 0) + 1} of ${ex.weeks.length} · ${ex.scheme.display}',
  null => '${ex.tier.label} · ${ex.scheme.display}',
};

/// Warm-ups go before a GZCLP T1 lift and before a split's barbell lift on a
/// week of 6 reps or fewer.
bool warmsUp(Exercise ex) =>
    ex.tier == Tier.t1 ||
    (ex.tier == Tier.custom &&
        const Builtins().barbell(ex.id) &&
        ex.scheme.reps <= 6);

extension Prescribe on Plates {
  /// A barbell lift's target rounded to the nearest weight the plates make;
  /// the log keeps the engine's weight.
  Exercise prescribe(Exercise ex) => switch (ex.weight) {
    final w? when const Builtins().barbell(ex.id) => Exercise(
      ex.id,
      ex.name,
      ex.tier,
      ex.scheme,
      round(w),
      week: ex.week,
      swappedFrom: ex.swappedFrom,
      wave: ex.wave,
      plan: ex.plan,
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
