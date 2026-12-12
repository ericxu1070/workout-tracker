import 'dart:math';

const _scheme = [(0.4, 5), (0.6, 5), (0.8, 3)];

/// Warm-up sets before a T1 lift, as (weight, reps) for a first working set
/// of [work] lb: rounded to 5, at least the [bar], lighter than [work], no
/// repeats. Shown only, never logged.
List<(int, int)> warmupSets(int work, {int bar = 45}) {
  final seen = <int>{};
  return [
    for (final (f, reps) in _scheme)
      if (max(_round5(work * f), bar) case final w when w < work && seen.add(w))
        (w, reps),
  ];
}

int _round5(double lb) => (lb / 5.0).round() * 5;
