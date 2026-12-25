import 'app_state.dart';
import 'exact.dart';
import 'kotlin.dart';
import 'stats.dart';
import 'time.dart';

final class BodyWeight {
  const BodyWeight(this.id, this.at, this.lb);

  final String id;
  final Stamp at;
  final double lb;
}

final class Ratio {
  const Ratio(this.at, this.e1rm, this.bodyWeight, this.ratio);

  final Stamp at;
  final int e1rm;
  final double bodyWeight;
  final double ratio;
}

/// [to]'s ratio less [from]'s, worked out exactly from each one's e1rm and
/// body weight.
double ratioChange(Ratio from, Ratio to) =>
    [from.bodyWeight, to.bodyWeight].every((w) => w > 0 && w.isFinite)
    ? (Exact.int(to.e1rm) / Exact.of(to.bodyWeight) -
              Exact.int(from.e1rm) / Exact.of(from.bodyWeight))
          .toDouble()
    : to.ratio - from.ratio;

final class DayValues {
  DayValues(Map<Day, double> values)
    : _days = values.keys.toList()..sort(),
      _values = values;

  final List<Day> _days;
  final Map<Day, double> _values;

  List<Day> get keys => _days;
  List<double> get values => [for (final d in _days) _values[d]!];
  bool get isEmpty => _days.isEmpty;
  double? operator [](Day day) => _values[day];

  double? inEffect(Day day) {
    var lo = 0;
    var hi = _days.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_days[mid].compareTo(day) <= 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo == 0 ? null : _values[_days[lo - 1]];
  }

  List<double> between(Day from, Day to) => [
    for (final d in _days)
      if (d.compareTo(from) >= 0 && d.compareTo(to) <= 0) _values[d]!,
  ];
}

final _averages = Expando<DayValues>();

extension BodyWeights on AppState {
  List<BodyWeight> weighIns() =>
      sortedWith(bodyWeights.values, (a, b) => a.at.compareTo(b.at));

  DayValues dailyBodyWeight() {
    final daily = <Day, double>{};
    for (final w in weighIns()) {
      daily.putIfAbsent(w.at.toLocalDate(), () => w.lb);
    }
    return DayValues(daily);
  }

  /// The body weight every number made from one uses.
  DayValues averageBodyWeight() =>
      _averages[this] ??= sevenDayAverage(dailyBodyWeight());

  bool hasWeighIn(Day day) =>
      bodyWeights.values.any((w) => w.at.toLocalDate() == day);
}

DayValues sevenDayAverage(DayValues daily) => DayValues({
  for (final d in daily.keys) d: exactMean(daily.between(d.minusDays(6), d)),
});

List<Ratio> ratios(List<SessionBest> bests, DayValues daily) => [
  for (final b in bests)
    if (daily.inEffect(b.at.toLocalDate()) case final bw?)
      Ratio(b.at, b.e1rm, bw, b.e1rm / bw),
];
