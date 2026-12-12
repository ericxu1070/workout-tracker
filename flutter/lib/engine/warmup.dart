import 'dart:math';

const _scheme = [(0.4, 5), (0.6, 5), (0.8, 3)];

/// Warm-up (weight, reps) before a T1 set of [work] lb. Shown, never logged.
List<(int, int)> warmupSets(int work, {int bar = 45}) {
  final seen = <int>{};
  return [
    for (final (f, reps) in _scheme)
      if (max(_round5(work * f), bar) case final w when w < work && seen.add(w))
        (w, reps),
  ];
}

int _round5(double lb) => (lb / 5.0).round() * 5;
