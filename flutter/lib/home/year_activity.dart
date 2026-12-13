import '../log/app_state.dart';
import '../log/recovery.dart';
import '../log/stats.dart';
import '../log/time.dart';

/// The year chart's columns: a week each, Monday to Sunday, oldest first and
/// the current week last.
const yearWeeks = 53;

/// The fewest columns from one month label to the next, so two never touch.
const labelGap = 3;

const monthAbbr = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

extension DailySets on AppState {
  /// Done sets by the day their workout started, as the week strip counts
  /// days: every workout, the open one and one-off sets.
  Map<Day, int> dailySets() {
    final out = <Day, int>{};
    for (final t in timedSets()) {
      if (t.set.done) out[t.day] = (out[t.day] ?? 0) + (t.set.sets ?? 1);
    }
    return out;
  }
}

/// The Monday of the chart's first column.
Day yearStart(Day today) => today.monday.minusDays(7 * (yearWeeks - 1));

/// The day in [column] and [row] (0 Monday to 6 Sunday).
Day yearDay(Day today, int column, int row) =>
    yearStart(today).plusDays(7 * column + row);

/// How strongly a day with [sets] fills: 0 for none, then 1 to 4.
int yearStep(int sets) => switch (sets) {
  <= 0 => 0,
  < 6 => 1,
  < 12 => 2,
  < 18 => 3,
  _ => 4,
};

/// Each month label as its column and month (1 to 12), over the first
/// column whose Monday falls in that month. The first column's month,
/// begun before the chart, is labelled only when the next label is at least
/// [labelGap] columns on.
List<(int, int)> monthLabels(Day today) {
  final out = <(int, int)>[];
  for (var c = 0; c < yearWeeks; c++) {
    final m = yearDay(today, c, 0).month;
    if (c == 0 || m != yearDay(today, c - 1, 0).month) out.add((c, m));
  }
  return out.length > 1 && out[1].$1 < labelGap ? out.sublist(1) : out;
}
