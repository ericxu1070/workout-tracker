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

/// [lb] to the nearest 5, a tie rounding up, worked out exactly (ADR 77).
int round5Of(Exact lb) => i32((lb / Exact.int(5)).round() * 5);

/// [weight] times [factor], worked out exactly, to the nearest 5 (ADR 77).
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
  static int t1FromFiveRm(int fiveRm) => round5(fiveRm * 0.85);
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
