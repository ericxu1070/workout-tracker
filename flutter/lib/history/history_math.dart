import 'dart:math' as math;

import '../log/app_state.dart';
import '../log/day_mix.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../ui/format.dart';
import '../workout/format.dart';
import '../log/builtins.dart';

/// [v] with [places] decimals as Java's `%.Nf` prints it: its shortest
/// digits rounded half up, so 0.15 is 0.2 and 1.005 is 1.01.
String javaFixed(double v, int places) {
  final s = doubleToString(v.abs());
  final e = s.indexOf('E');
  final mantissa = e < 0 ? s : s.substring(0, e);
  final exp = e < 0 ? 0 : int.parse(s.substring(e + 1));
  final dot = mantissa.indexOf('.');
  final digits = mantissa.replaceAll('.', '');
  final point = dot + exp;
  final keep = point + places;
  final padded = digits.padRight(math.max(keep + 1, digits.length), '0');
  var whole = keep <= 0 ? BigInt.zero : BigInt.parse(padded.substring(0, keep));
  if (keep >= 0 && padded.codeUnitAt(keep) >= 0x35) whole += BigInt.one;
  final text = whole.toString().padLeft(places + 1, '0');
  final cut = text.length - places;
  final body = places == 0
      ? text
      : '${text.substring(0, cut)}.${text.substring(cut)}';
  return v < 0 || (v == 0 && v.isNegative) ? '-$body' : body;
}

/// Body weight's one decimal: 182.4, 181.0.
String tenths(double v) => javaFixed(v, 1);

/// 182.4 lb.
String lbTenths(double v) => '${tenths(v)} lb';

/// 1.45×.
String ratioText(double r) => '${javaFixed(r, 2)}×';

/// "3 workouts", "1 stretch": [n] and its noun, as the Kotlin screens count.
String counted(int n, String noun, [String? many]) =>
    '$n ${n == 1 ? noun : many ?? '${noun}s'}';

/// +25 min, −1 hr 6 min, 0 min: a week's time against the week before.
String signedMinutes(int sec) {
  final m = mathRound(sec / 60.0);
  return m > 0
      ? '+${Fmt.minutes(m * 60)}'
      : m < 0
      ? '−${Fmt.minutes(-m * 60)}'
      : '0 min';
}

/// A week's change as Week's rows say it, signed even at zero and named:
/// "+25 min vs week before", "±0 min vs week before", "−0.4 lb vs week before".
String vsWeekBefore(String signed) =>
    '${signed == '0 min' ? '±0 min' : signed} vs week before';

/// +5, −3, ±0.
String signedInt(int n) => n > 0
    ? '+$n'
    : n < 0
    ? '−${-n}'
    : '±0';

/// +0.4, −0.6, ±0.0 for body weight.
String signedTenths(double lb) {
  final t = tenths(lb.abs());
  return t == '0.0'
      ? '±0.0'
      : lb > 0
      ? '+$t'
      : '−$t';
}

/// This week, Last week, Nov 2–8, Oct 26–Nov 1.
String weekLabel(Day monday, Day thisWeek) {
  final sunday = monday.plusDays(6);
  if (monday == thisWeek) return 'This week';
  if (monday == thisWeek.minusDays(7)) return 'Last week';
  return '${Fmt.shortDate(monday)}–'
      '${sunday.month == monday.month ? '${sunday.day}' : Fmt.shortDate(sunday)}';
}

/// [s]'s exercises, and a quick log's or one-off's sets: "Push-up · 2 × 20".
String setsLine(AppState state, SessionRecord s) {
  final names = <String>[];
  for (final x in s.sets) {
    if (!names.contains(x.exercise)) names.add(x.exercise);
  }
  return names.map(state.name).join(', ') +
      (s.quick ? ' · ${s.sets.length} × ${repsDrawn(s.sets[0].reps)}' : '');
}

/// Each day's one-off sets as their History rows say them.
Map<Day, String> oneOffLines(AppState state) {
  final byDay = <Day, List<String>>{};
  for (final o in sortedWith(
    state.oneOffs.values,
    (a, b) => a.startedAt.compareTo(b.startedAt),
  )) {
    (byDay[o.startedAt.toLocalDate()] ??= []).add(setsLine(state, o));
  }
  return {
    for (final MapEntry(:key, :value) in byDay.entries) key: value.join(', '),
  };
}

/// "Lifting 52 min, cardio 30 min" for screen readers; lifting with no time
/// is the day's [oneOffs] sets.
String dayLabel(List<Segment> segments, [String? oneOffs]) {
  final said = segments
      .map(
        (g) => g.kind == Kind.lift && g.sec == 0 && oneOffs != null
            ? oneOffs
            : lowercase('${g.kind.label} ${Fmt.minutes(g.sec)}'),
      )
      .join(', ');
  return said.isEmpty ? said : said[0].toUpperCase() + said.substring(1);
}

/// Month's dot sizes by a kind's minutes that day: under 30, 30 to 59, and
/// 60 or more.
const dotSteps = [(0, 4.0), (30 * 60, 7.0), (60 * 60, 9.0)];

double dotSize(int sec) =>
    dotSteps.lastWhere((s) => sec >= s.$1, orElse: () => dotSteps.first).$2;

/// About three gridlines over [range], on a 1, 2, 2.5 or 5 step, in Kotlin's
/// 32-bit floats.
double niceStep(double range) {
  final raw = toFloat(range / 3);
  final mag = toFloat(
    math.pow(10, (math.log(raw) / math.ln10).floorToDouble()).toDouble(),
  );
  for (final k in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (toFloat(k * mag) >= toFloat(raw * toFloat(0.999))) {
      return toFloat(k * mag);
    }
  }
  return toFloat(10 * mag);
}

/// The decimals [step] needs, so an axis reads "0.8, 1.0, 1.2".
int decimals(double step) {
  for (var d = 0; d <= 2; d++) {
    final x = toFloat(step * toFloat(math.pow(10, d).toDouble()));
    if ((toFloat(x - x.round())).abs() < toFloat(0.01)) return d;
  }
  return 2;
}

/// A chart point: a value at a time, held as a 32-bit float.
final class Pt {
  Pt(this.t, double v) : v = toFloat(v);

  final Stamp t;
  final double v;
}

/// "Body weight, 140 points, Jun 1 to Nov 30. Day 176.8 to 186.4 lb, latest
/// 181.0 lb": a line chart in one breath.
String lineSummary(
  String title,
  List<(String, List<Pt>)> series,
  String Function(double) value,
) {
  final all = [for (final (_, pts) in series) ...pts];
  final n = {for (final p in all) p.t.epochSecond}.length;
  final first = all
      .map((p) => p.t)
      .reduce((a, b) => b.compareTo(a) < 0 ? b : a);
  final last = all.map((p) => p.t).reduce((a, b) => b.compareTo(a) > 0 ? b : a);
  final span = n == 1
      ? Fmt.shortDate(first.date)
      : '${Fmt.shortDate(first.date)} to ${Fmt.shortDate(last.date)}';
  final lines = [
    for (final (name, pts) in series)
      if (pts.isNotEmpty) _said(name, pts, value),
  ].join('; ');
  final head = [
    title,
    counted(n, 'point'),
  ].where((s) => s.isNotEmpty).join(', ');
  return '$head, $span. $lines';
}

String _said(String name, List<Pt> pts, String Function(double) value) {
  final lo = pts.map((p) => p.v).reduce(math.min);
  final hi = pts.map((p) => p.v).reduce(math.max);
  final said = pts.length == 1 || value(lo) == value(hi)
      ? value(pts.last.v)
      : '${value(lo)} to ${value(hi)}, latest ${value(pts.last.v)}';
  return [name, said].where((s) => s.isNotEmpty).join(' ');
}

/// "16 workouts, Aug 1 to Nov 30, 45 min to 1 hr 20 min, latest 52 min".
String barSummary(String what, Day first, Day last, List<int> secs) =>
    '$what, ${Fmt.shortDate(first)} to ${Fmt.shortDate(last)}, '
    '${Fmt.minutes(secs.reduce(math.min))} to '
    '${Fmt.minutes(secs.reduce(math.max))}, latest ${Fmt.minutes(secs.last)}';

/// The point nearest [x] among [count] points placed by [xAt], or null when
/// none is within [reach].
int? nearestPoint(
  double x,
  int count,
  double Function(int) xAt, {
  double reach = double.infinity,
}) {
  int? best;
  for (var i = 0; i < count; i++) {
    if (best == null || (xAt(i) - x).abs() < (xAt(best) - x).abs()) best = i;
  }
  return best != null && (xAt(best) - x).abs() <= reach ? best : null;
}

/// The pick one point on from [i] in direction [by], held at the ends; from
/// no pick, the first point forward or the last back.
int stepPick(int? i, int count, int by) => i == null || i >= count
    ? (by > 0 ? 0 : count - 1)
    : (i + by).clamp(0, count - 1);

/// Muscle groups for weekly volume, each with a target of 10 sets a week.
enum MuscleGroup {
  chest('Chest'),
  pull('Back'),
  shoulders('Shoulders'),
  legs('Legs'),
  arms('Arms'),
  core('Core');

  const MuscleGroup(this.label);

  final String label;
  int get targetSets => 10;

  static MuscleGroup of(String exerciseId) =>
      ofMuscle(const Builtins().targets(exerciseId)?.primary.firstOrNull);

  static MuscleGroup ofMuscle(Muscle? m) => switch (m) {
    Muscle.chest => chest,
    Muscle.shoulders => shoulders,
    Muscle.biceps || Muscle.triceps || Muscle.forearms => arms,
    Muscle.abs || Muscle.obliques => core,
    Muscle.quads ||
    Muscle.glutes ||
    Muscle.hamstrings ||
    Muscle.adductors ||
    Muscle.calves => legs,
    _ => pull,
  };
}

/// Completed sets by group in the Monday-to-Sunday week of [date]; a
/// top-sets line counts every set of its exercise. A set counts for a group
/// as its most for any one muscle of the group by [Muscles.credit]: a whole
/// set when it trains one of them first, else half a set.
Map<MuscleGroup, double> weeklyMuscleGroupSets(AppState state, Day date) {
  final monday = date.monday;
  final sunday = monday.plusDays(6);
  bool inWeek(Day d) => !d.isBefore(monday) && !d.isAfter(sunday);
  final counts = {for (final g in MuscleGroup.values) g: 0.0};
  void add(SetLogged set) {
    if (!set.done) return;
    final t = state.builtins.targets(set.exercise);
    if (t == null) return;
    final most = <MuscleGroup, double>{};
    for (final MapEntry(key: m, value: c) in Muscles.credit(t).entries) {
      final g = MuscleGroup.ofMuscle(m);
      most[g] = math.max(most[g] ?? 0, c);
    }
    for (final MapEntry(key: g, value: c) in most.entries) {
      counts[g] = counts[g]! + (set.sets ?? 1) * c;
    }
  }

  for (final s in state.records) {
    if (inWeek(s.startedAt.toLocalDate())) s.sets.forEach(add);
  }
  if (state.active case final a? when inWeek(a.startedAt.toLocalDate())) {
    for (final x in a.sets.values) {
      add(x.event);
    }
  }
  return counts;
}

/// Each group's bar and target tick as fractions of one scale, the largest
/// count or target.
Map<MuscleGroup, (double, double)> volumeBars(
  Map<MuscleGroup, double> counts, [
  Map<MuscleGroup, int> targets = const {},
]) {
  final most = counts.keys
      .map((g) => math.max(counts[g] ?? 0, (targets[g] ?? g.targetSets) * 1.0))
      .fold<double?>(null, (a, b) => a == null || b > a ? b : a);
  final scale = toFloat(most == null ? 1 : math.max(most, 1));
  double frac(num n) => toFloat(n / scale).clamp(0.0, 1.0);
  return {
    for (final MapEntry(key: g, value: n) in counts.entries)
      g: (frac(n), frac(targets[g] ?? g.targetSets)),
  };
}
