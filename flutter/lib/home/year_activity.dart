import 'dart:math' as math;

import '../log/app_state.dart';
import '../log/day_mix.dart';
import '../log/events.dart';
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

/// The minutes a lifting set counts for in a workout without a clock (top
/// sets, quick log, one-off sets): the set and its rest.
const minutesPerSet = 3;

/// The least minutes of each shade after the first: a day under the first
/// is the faintest, a day at the last or more the deepest.
const yearMinutes = [15, 30, 60, 90];

/// The year chart's views, each the minutes of [kinds] on a day: its
/// switch's [label] and what a screen reader hears of it ([said]), of a day
/// ([noun]) and of the year ([what]).
enum YearView {
  lifting('Lifting', 'Lifting workouts', 'lifting', 'a workout', [Kind.lift]),
  stretching('Stretch', 'Stretching', 'stretching', 'stretching', [
    Kind.stretch,
  ]),
  cardio('Cardio', 'Cardio', 'cardio', 'cardio', [Kind.cardio]),
  all('All', 'All activity', 'activity', 'activity', Kind.values);

  const YearView(this.label, this.said, this.noun, this.what, this.kinds);
  final String label;
  final String said;
  final String noun;
  final String what;
  final List<Kind> kinds;

  /// The day's minutes of this view's kinds, from its [seconds] by kind:
  /// whole minutes, and at least 1 for any time at all.
  int minutes(Map<Kind, int>? seconds) {
    final sec = kinds.fold(0, (n, k) => n + (seconds?[k] ?? 0));
    return sec <= 0 ? 0 : math.max(1, (sec / 60).round());
  }
}

extension DailySeconds on AppState {
  /// Seconds of lifting, stretching and cardio by the day each began, at
  /// [now]: a workout from its start to its end, or until [now] while it is
  /// open, or [minutesPerSet] for each done set without a clock; a
  /// stretching routine's and a cardio activity's own duration, the one
  /// under way until [now].
  Map<Day, Map<Kind, int>> dailySeconds(Stamp now) {
    final out = <Day, Map<Kind, int>>{};
    void add(Kind kind, Stamp start, int sec) {
      final day = out.putIfAbsent(start.toLocalDate(), () => {});
      day[kind] = (day[kind] ?? 0) + math.max(0, sec);
    }

    int bySets(Iterable<SetLogged> sets) => sets
        .where((s) => s.done)
        .fold(0, (n, s) => n + (s.sets ?? 1) * minutesPerSet * 60);
    for (final s in records) {
      add(Kind.lift, s.startedAt, s.clock ? s.durationSec : bySets(s.sets));
    }
    if (active case final a?) {
      add(
        Kind.lift,
        a.startedAt,
        a.clock
            ? Stamp.secondsBetween(a.startedAt, now)
            : bySets(a.sets.values.map((l) => l.event)),
      );
    }
    for (final s in stretches.values) {
      if (Stamp.tryParse(s.at) case final at?) {
        add(Kind.stretch, at.plusSeconds(-s.durationSec), s.durationSec);
      }
    }
    for (final c in cardio.values) {
      add(Kind.cardio, c.startedAt, c.durationSec);
    }
    if (cardioActive case final c?) {
      add(Kind.cardio, c.startedAt, Stamp.secondsBetween(c.startedAt, now));
    }
    return out;
  }
}

/// The Monday of the chart's first column.
Day yearStart(Day today) => today.monday.minusDays(7 * (yearWeeks - 1));

/// The day in [column] and [row] (0 Monday to 6 Sunday).
Day yearDay(Day today, int column, int row) =>
    yearStart(today).plusDays(7 * column + row);

/// How deep a day of [minutes] is shaded: 0 for none, then 1 to
/// `yearMinutes.length + 1`.
int yearStep(int minutes) =>
    minutes <= 0 ? 0 : 1 + yearMinutes.where((m) => minutes >= m).length;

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
