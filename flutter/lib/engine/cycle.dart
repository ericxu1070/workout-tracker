import '../log/kotlin.dart';
import 'program.dart';

final class Increments {
  const Increments([
    this.upperStep = 5,
    this.lowerStep = 10,
    this.cycleBump = 5,
  ]);

  final int upperStep;
  final int lowerStep;
  final int cycleBump;

  int step(bool lower) => lower ? lowerStep : upperStep;

  @override
  String toString() =>
      'Increments(upperStep=$upperStep, lowerStep=$lowerStep, cycleBump=$cycleBump)';
}

final class Wave {
  const Wave(this.sets, this.reps);

  final int sets;
  final List<int> reps;

  static const defaultWave = Wave(3, [12, 10, 8]);
  static const hold = Wave(3, [30, 40, 50]);
  static const setsMin = 1;
  static const setsMax = 10;
  static const repsMin = 1;
  static const repsMax = 50;

  List<Scheme> get weeks => [for (final r in reps) Scheme(sets, r, false)];
  String get key => '${sets}x${reps.join(',')}';
  bool get valid =>
      sets >= setsMin &&
      sets <= setsMax &&
      reps.length == Cycle.weeks.length &&
      reps.every((r) => r >= repsMin && r <= repsMax);
  String get display => '$sets × ${reps.join('·')}';

  static Wave? of(String key) {
    final sets = toIntOrNull(substringBefore(key, 'x'));
    if (sets == null) return null;
    final reps = <int>[];
    for (final part in substringAfter(key, 'x', '').split(',')) {
      final r = toIntOrNull(part);
      if (r == null) return null;
      reps.add(r);
    }
    final wave = Wave(sets, reps);
    return wave.valid ? wave : null;
  }

  static int restSec(int reps) => reps <= 5
      ? 180
      : reps <= 10
      ? 120
      : 90;

  @override
  bool operator ==(Object other) =>
      other is Wave && other.sets == sets && _sameInts(other.reps, reps);

  @override
  int get hashCode => Object.hash(sets, Object.hashAll(reps));

  @override
  String toString() => 'Wave(sets=$sets, reps=[${reps.join(', ')}])';
}

bool _sameInts(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final class CycleState {
  const CycleState(this.base, [this.week = 0]);

  final int base;
  final int week;

  @override
  bool operator ==(Object other) =>
      other is CycleState && other.base == base && other.week == week;

  @override
  int get hashCode => Object.hash(base, week);

  @override
  String toString() => 'CycleState(base=$base, week=$week)';
}

abstract final class Cycle {
  static const weeks = [
    Scheme(3, 12, false),
    Scheme(3, 10, false),
    Scheme(3, 8, false),
  ];

  static int weight(CycleState s, int step) =>
      _atLeast0(i32(s.base + i32(s.week * step)));

  static int baseFromFiveRm(int fiveRm) => round5(fiveRm * 0.65);

  static (ChangeKind, CycleState)? advance(
    CycleState s,
    List<int?> reps,
    int bump, [
    List<Scheme> weeks = Cycle.weeks,
  ]) {
    if (reps.every((r) => r == null)) return null;
    if (s.week < weeks.length - 1) {
      return (ChangeKind.weekAdvance, CycleState(s.base, s.week + 1));
    }
    final heavy = weeks.last;
    final earned =
        reps.length >= heavy.sets &&
        reps.take(heavy.sets).every((r) => r != null && r >= heavy.reps);
    return earned
        ? (ChangeKind.cycleUp, CycleState(_atLeast0(i32(s.base + bump))))
        : (ChangeKind.cycleRepeat, CycleState(s.base));
  }

  static CycleState manualEdit(CycleState s, int weight, int step) =>
      CycleState(
        _atLeast0(i32(round5(weight.toDouble()) - i32(s.week * step))),
        s.week,
      );
}

int _atLeast0(int x) => x < 0 ? 0 : x;
