import '../engine/program.dart';
import 'app_state.dart';
import 'events.dart';
import 'stats.dart';

/// A set's likely weight and reps, shown gray in its fields until logged.
typedef Guess = ({int? weight, int reps});

/// The answers given in the open workout, by exercise, tier and set: the
/// weight of the sets after that one until another is logged.
typedef Efforts = Map<(String, Tier, int), int>;

/// How set [setIndex] of [ex] in the open workout will most likely be
/// logged: at [predictWeight], and at an
/// earlier set's reps this workout when that set fell short at this weight
/// and was not a single, else at the target. The AMRAP set guesses the target.
Guess predictSet(
  AppState state,
  Exercise ex,
  int setIndex, {
  int? fallback,
  Efforts efforts = const {},
}) {
  final w = predictWeight(
    state,
    ex,
    setIndex,
    fallback: fallback,
    efforts: efforts,
  );
  final target = ex.scheme.reps;
  final amrap = ex.scheme.amrap && setIndex == ex.scheme.sets;
  return switch (_before(state, ex, setIndex)) {
    final b? when !amrap && b.weight == w && b.count > 1 && b.count < target =>
      (weight: w, reps: b.count),
    _ => (weight: w, reps: target),
  };
}

/// Set [setIndex] of [ex]'s likely weight, the one the workout bar and its
/// notification show for the next set too: the one [efforts] gives after the
/// set it rated, else an earlier set's this workout, else the weight done at this set last workout when the program set the
/// same weight and another was done, else the program's, else [fallback].
int? predictWeight(
  AppState state,
  Exercise ex,
  int setIndex, {
  int? fallback,
  Efforts efforts = const {},
}) {
  final before = _before(state, ex, setIndex);
  return efforts[(ex.id, ex.tier, before?.setIndex ?? 0)] ??
      before?.weight ??
      _usual(state, ex, setIndex) ??
      ex.weight ??
      fallback;
}

/// The last logged set of [ex] this workout, when it fell short of its target,
/// only sets after it are left, and they still start at its weight.
SetLogged? missedSet(AppState state, Exercise ex, Efforts efforts) {
  final last = _before(state, ex, ex.scheme.sets + 1);
  return last != null &&
          last.count < ex.scheme.reps &&
          last.setIndex < ex.scheme.sets &&
          [for (var i = 1; i < last.setIndex; i++) state.active?.at(ex, i)]
              .every((s) => s != null) &&
          predictWeight(state, ex, last.setIndex + 1, efforts: efforts) ==
              last.weight
      ? last
      : null;
}

SetLogged? _before(AppState state, Exercise ex, int setIndex) {
  final today = state.active?.sets ?? const {};
  for (var i = setIndex - 1; i >= 1; i--) {
    if (today[(exercise: ex.id, tier: ex.tier, setIndex: i)] case final s?) {
      return s.event;
    }
  }
  return null;
}

int? _usual(AppState state, Exercise ex, int setIndex) {
  if (ex.weight == null) return null;
  for (final r in state.records.reversed) {
    if (!r.clock) continue;
    for (final s in r.sets) {
      if (s.exercise == ex.id &&
          s.tier == ex.tier.id &&
          s.setIndex == setIndex &&
          s.done) {
        return s.targetWeight == ex.weight && s.weight != s.targetWeight
            ? s.weight
            : null;
      }
    }
  }
  return null;
}
