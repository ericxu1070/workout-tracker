import 'dart:math' as math;

import '../log/exact.dart';
import '../log/kotlin.dart';
import 'cycle.dart';

enum Lift {
  squat('squat', 'Squat', false),
  bench('bench', 'Bench press', true),
  deadlift('deadlift', 'Deadlift', false),
  ohp('ohp', 'Overhead press', true);

  const Lift(this.id, this.label, this.upper);

  final String id;
  final String label;
  final bool upper;

  int get increment => upper ? 5 : 10;
  int get t2ResetBump => upper ? 15 : 20;

  static Lift? of(String id) => _firstOrNull(values, (l) => l.id == id);
}

enum Tier {
  t1('t1', 180, 'T1'),
  t2('t2', 120, 'T2'),
  t3('t3', 60, 'T3'),
  cycle('cycle', 90, 'Cycle'),
  custom('custom', 120, 'Custom');

  const Tier(this.id, this.defaultRestSec, this.label);

  final String id;
  final int defaultRestSec;
  final String label;

  bool get cyclic => this == cycle || this == custom;

  String get constant => name.toUpperCase();

  static Tier? of(String id) => _firstOrNull(values, (t) => t.id == id);
}

T? _firstOrNull<T>(Iterable<T> xs, bool Function(T) test) {
  for (final x in xs) {
    if (test(x)) return x;
  }
  return null;
}

final class Scheme {
  const Scheme(this.sets, this.reps, this.amrap);

  final int sets;
  final int reps;
  final bool amrap;

  String get label => '${sets}x$reps${amrap ? '+' : ''}';
  String get display => '$sets×$reps${amrap ? '+' : ''}';

  @override
  bool operator ==(Object other) =>
      other is Scheme &&
      other.sets == sets &&
      other.reps == reps &&
      other.amrap == amrap;

  @override
  int get hashCode => Object.hash(sets, reps, amrap);

  @override
  String toString() => 'Scheme(sets=$sets, reps=$reps, amrap=$amrap)';
}

abstract final class Schemes {
  static const t1 = [
    Scheme(5, 3, true),
    Scheme(6, 2, true),
    Scheme(10, 1, true),
  ];
  static const t2 = [
    Scheme(3, 10, false),
    Scheme(3, 8, false),
    Scheme(3, 6, false),
  ];
  static const t3 = [Scheme(3, 15, true)];
  static const t3BumpReps = 25;
  static const t3Increment = 5;

  static List<Scheme> of(Tier tier) => switch (tier) {
    Tier.t1 => t1,
    Tier.t2 => t2,
    Tier.t3 => t3,
    Tier.cycle || Tier.custom => Cycle.weeks,
  };

  static int stageIndex(Tier tier, String label) {
    final i = of(tier).indexWhere((s) => s.label == label);
    return i < 0 ? 0 : i;
  }
}

int round5(double lb) => i32(roundToInt(lb / 5.0) * 5);

/// [lb] to the nearest 5, a tie rounding up, worked out exactly.
int round5Of(Exact lb) => i32((lb / Exact.int(5)).round() * 5);

/// [weight] times [factor], worked out exactly, to the nearest 5.
int round5Times(int weight, double factor) => factor.isFinite
    ? round5Of(Exact.int(weight) * Exact.of(factor))
    : round5(weight * factor);

final class LiftState {
  const LiftState(this.weight, [this.stage = 0, int? cycleStart])
    : cycleStart = cycleStart ?? weight;

  final int weight;
  final int stage;
  final int cycleStart;

  LiftState copyWith({int? weight, int? stage, int? cycleStart}) => LiftState(
    weight ?? this.weight,
    stage ?? this.stage,
    cycleStart ?? this.cycleStart,
  );

  @override
  bool operator ==(Object other) =>
      other is LiftState &&
      other.weight == weight &&
      other.stage == stage &&
      other.cycleStart == cycleStart;

  @override
  int get hashCode => Object.hash(weight, stage, cycleStart);

  @override
  String toString() =>
      'LiftState(weight=$weight, stage=$stage, cycleStart=$cycleStart)';
}

enum ChangeKind {
  initial('initial'),
  weightIncrease('weight_increase'),
  stageChange('stage_change'),
  reset('reset'),
  manualEdit('manual_edit'),
  weekAdvance('week_advance'),
  cycleUp('cycle_up'),
  cycleRepeat('cycle_repeat');

  const ChangeKind(this.id);

  final String id;

  static ChangeKind? of(String id) => _firstOrNull(values, (k) => k.id == id);
}

sealed class Outcome {
  const Outcome();
}

final class Unchanged extends Outcome {
  const Unchanged();
}

final class Change extends Outcome {
  const Change(this.kind, this.to);

  final ChangeKind kind;
  final LiftState to;
}

final class NeedsFiveRm extends Outcome {
  const NeedsFiveRm();
}

abstract final class Progression {
  /// Never under the empty bar: a T1 lift is always a barbell one.
  static int t1FromFiveRm(int fiveRm) =>
      math.max(Wendler.bar, round5(fiveRm * 0.85));
  static int t2FromFiveRm(int fiveRm) => round5(fiveRm * 0.65);

  static LiftState t1Reset(int fiveRm) => LiftState(t1FromFiveRm(fiveRm), 0);

  static Outcome progress(
    Tier tier,
    LiftState state,
    List<int?> reps,
    int increment,
    int t2ResetBump,
  ) {
    if (reps.every((r) => r == null)) return const Unchanged();
    final stages = Schemes.of(tier);
    final scheme = stages[state.stage];
    if (tier == Tier.t3) {
      final i = scheme.sets - 1;
      final last = i >= 0 && i < reps.length ? reps[i] : null;
      if (last == null) return const Unchanged();
      return last >= Schemes.t3BumpReps
          ? Change(
              ChangeKind.weightIncrease,
              state.copyWith(weight: i32(state.weight + Schemes.t3Increment)),
            )
          : const Unchanged();
    }
    final total = reps.take(scheme.sets).fold(0, (sum, r) => sum + (r ?? 0));
    final success = total >= scheme.sets * scheme.reps;
    if (success) {
      return Change(
        ChangeKind.weightIncrease,
        state.copyWith(weight: i32(state.weight + increment)),
      );
    }
    if (reps.take(scheme.sets).length < scheme.sets ||
        reps.take(scheme.sets).contains(null)) {
      return const Unchanged();
    }
    if (state.stage < stages.length - 1) {
      return Change(
        ChangeKind.stageChange,
        state.copyWith(stage: state.stage + 1),
      );
    }
    if (tier == Tier.t1) return const NeedsFiveRm();
    final w = i32(state.cycleStart + t2ResetBump);
    return Change(ChangeKind.reset, LiftState(w, 0, w));
  }

  static LiftState manualEdit(LiftState state, int weight) {
    final w = _atLeast0(round5(weight.toDouble()));
    final startMoves = state.stage == 0 && state.weight == state.cycleStart;
    return state.copyWith(
      weight: w,
      cycleStart: startMoves ? w : state.cycleStart,
    );
  }
}

int _atLeast0(int x) => x < 0 ? 0 : x;

/// How a custom program's exercise moves on, when it is not the 3-week wave.
sealed class Plan {
  const Plan();
}

/// Adds [lb] once every [weeks] weeks, or every workout at 0, after a workout
/// where every set reached its reps.
final class WeightPlan extends Plan {
  const WeightPlan(this.weeks, this.lb);

  final int weeks;
  final int lb;

  @override
  bool operator ==(Object other) =>
      other is WeightPlan && other.weeks == weeks && other.lb == lb;

  @override
  int get hashCode => Object.hash(weeks, lb);
}

/// Double progression: more reps each workout up to [top], then [lb] more
/// and back to the bottom of the range.
final class RepsPlan extends Plan {
  const RepsPlan(this.top, this.lb);

  final int top;
  final int lb;

  @override
  bool operator ==(Object other) =>
      other is RepsPlan && other.top == top && other.lb == lb;

  @override
  int get hashCode => Object.hash(top, lb);
}

/// The r/Fitness Basic Beginner Routine's rule: [lb] more after a workout
/// whose sets reached their reps in total, [more] when the last set passed
/// [Linear.manyReps], and 10% off when they fell short.
final class LinearPlan extends Plan {
  const LinearPlan(this.lb, this.more);

  final int lb;
  final int more;

  @override
  bool operator ==(Object other) =>
      other is LinearPlan && other.lb == lb && other.more == more;

  @override
  int get hashCode => Object.hash(lb, more);
}

/// 5/3/1: each week's work at [percents] of the lift's training max, one
/// per week of its wave; the [top] set moves the training max on.
final class MaxPlan extends Plan {
  const MaxPlan(this.percents, {this.top = false});

  final List<int> percents;
  final bool top;

  @override
  bool operator ==(Object other) =>
      other is MaxPlan &&
      other.top == top &&
      Object.hashAll(other.percents) == Object.hashAll(percents);

  @override
  int get hashCode => Object.hash(Object.hashAll(percents), top);
}

final class KeepPlan extends Plan {
  const KeepPlan();

  @override
  bool operator ==(Object other) => other is KeepPlan;

  @override
  int get hashCode => 0;
}

/// [plan] in a few words: "+5 lb every 2 weeks", "Reps to 10, then +5 lb".
String planText(Plan plan, {bool hold = false}) => switch (plan) {
  WeightPlan(weeks: 0, :final lb) => '+$lb lb each workout',
  WeightPlan(weeks: 1, :final lb) => '+$lb lb each week',
  WeightPlan(:final weeks, :final lb) => '+$lb lb every $weeks weeks',
  RepsPlan(:final top, lb: 0) => '${hold ? 'Seconds' : 'Reps'} up to $top',
  RepsPlan(:final top, :final lb) =>
    '${hold ? 'Seconds' : 'Reps'} to $top, then +$lb lb',
  KeepPlan() => 'Same weight',
  LinearPlan(:final lb) => '+$lb lb each workout',
  MaxPlan(top: true) => 'Training max',
  MaxPlan(:final percents) => '${percents.first}% of training max',
};

/// An exercise under a [Plan]: its weight, the reps it aims for, and the
/// week its weight last changed.
typedef PlanState = ({int weight, int reps, int week});

abstract final class Plans {
  static const weeksMax = 4;
  static const lbMax = 50;
  static const holdStep = 5;

  static bool valid(Plan plan, int bottom, int repsMax) => switch (plan) {
    WeightPlan(:final weeks, :final lb) =>
      weeks >= 0 && weeks <= weeksMax && lb >= 0 && lb <= lbMax,
    RepsPlan(:final top, :final lb) =>
      top >= bottom && top <= repsMax && lb >= 0 && lb <= lbMax,
    KeepPlan() => true,
    LinearPlan() || MaxPlan() => false,
  };

  /// Monday-based week number of [epochDay], counted from 1970-01-05.
  static int weekOf(int epochDay) {
    final d = epochDay + 3;
    return (d - d % 7) ~/ 7;
  }

  static (ChangeKind, PlanState)? advance(
    Plan plan,
    PlanState s,
    List<int?> reps, {
    required int sets,
    required int bottom,
    required int week,
    required int delta,
    required int repStep,
  }) {
    if (reps.every((r) => r == null)) return null;
    bool hit(int target) =>
        reps.length >= sets &&
        reps.take(sets).every((r) => r != null && r >= target);
    PlanState up(int r) =>
        (weight: _atLeast0(i32(s.weight + delta)), reps: r, week: week);
    return switch (plan) {
      WeightPlan(:final weeks)
          when hit(s.reps) && (weeks == 0 || week - s.week >= weeks) =>
        (ChangeKind.weightIncrease, up(s.reps)),
      RepsPlan(:final top) when hit(top) && delta != 0 => (
        ChangeKind.weightIncrease,
        up(bottom),
      ),
      RepsPlan(:final top) when s.reps < top && hit(s.reps) => (
        ChangeKind.stageChange,
        (
          weight: s.weight,
          reps: s.reps + repStep > top ? top : s.reps + repStep,
          week: s.week,
        ),
      ),
      _ => null,
    };
  }
}

/// The r/Fitness Basic Beginner Routine's progression.
abstract final class Linear {
  static const manyReps = 10;
  static const cut = 0.9;

  /// The weight after a workout of [weight] with [reps] logged on [sets]
  /// sets of [target]: up [lb] once the sets reach their reps in total, up
  /// [more] when the last passed [manyReps], 10% off once every set is
  /// logged short; null while unfinished.
  static (ChangeKind, int)? advance(
    int weight,
    List<int?> reps, {
    required int sets,
    required int target,
    required int lb,
    required int more,
  }) {
    if (reps.every((r) => r == null)) return null;
    final done = reps.take(sets).toList();
    final total = done.fold(0, (sum, r) => sum + (r ?? 0));
    if (total >= sets * target) {
      final last = done.length == sets ? done.last ?? 0 : 0;
      return (
        ChangeKind.weightIncrease,
        _atLeast0(i32(weight + (last > manyReps ? more : lb))),
      );
    }
    if (done.length < sets || done.contains(null)) return null;
    return (ChangeKind.reset, _atLeast0(round5Times(weight, cut)));
  }
}

/// 5/3/1's training max.
abstract final class Wendler {
  /// The key a lift's training max is kept under, one no [Slot.stateKey] of
  /// a wave can be.
  static const key = 'tm';

  /// 90% of the one-rep max a [fiveRm] estimates (Epley).
  static int fromFiveRm(int fiveRm) =>
      round5Of(Exact.int(fiveRm) * Exact.int(21) / Exact.int(20));

  /// The empty bar, the least a 5/3/1 lift's barbell can hold.
  static const bar = 45;

  /// The weight [percent]% of [max] comes to, never under the [bar].
  static int share(int max, int percent) => math.max(
    bar,
    round5Of(Exact.int(max) * Exact.int(percent) / Exact.int(100)),
  );

  /// The training max whose [percent]% comes nearest [weight].
  static int fromShare(int weight, int percent) =>
      round5Of(Exact.int(weight) * Exact.int(100) / Exact.int(percent));
}
