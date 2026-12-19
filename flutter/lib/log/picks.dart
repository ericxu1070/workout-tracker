import 'dart:math';

import '../engine/activities.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../stretch/stretch_routine.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'events.dart';
import 'builtins.dart';
import 'kotlin.dart';
import 'load.dart';
import 'stats.dart';
import 'time.dart';

/// The workouts and quick logs an exercise is in before the app says the
/// user picks it often (ADR 100).
const oftenLogged = 3;

/// The finished workouts that ended with a slot swapped to one exercise
/// before the app says the user picks it often there.
const oftenSwapped = 2;

/// The sessions of a cardio activity, or the runs of a stretch routine,
/// before the app goes by them.
const usualAfter = 3;

/// How many workouts and quick logs each exercise was logged in.
Map<String, int> timesLogged(AppState state) {
  final n = <String, int>{};
  for (final r in state.records) {
    for (final id in {for (final s in r.sets) s.exercise}) {
      n[id] = (n[id] ?? 0) + 1;
    }
  }
  return n;
}

/// Exercises logged before, the most picked first: each workout or quick
/// log an exercise is in adds 0.9 to the power of the workouts and quick
/// logs since, so how often and how recently both count; a tie goes to the
/// newest.
List<String> pickedExercises(AppState state, [int limit = 8]) {
  final score = <String, double>{};
  for (final (i, r) in state.records.reversed.indexed) {
    for (final id in {for (final s in r.sets) s.exercise}) {
      score[id] = (score[id] ?? 0) + pow(0.9, i);
    }
  }
  final newest = {for (final (i, id) in score.keys.indexed) id: i};
  return (score.keys.toList()..sort(
        (a, b) => score[a] != score[b]
            ? score[b]!.compareTo(score[a]!)
            : newest[a]! - newest[b]!,
      ))
      .take(limit)
      .toList();
}

/// What the user picked for one slot before: how many finished workouts
/// ended with it swapped to each exercise, and how many workouts and quick
/// logs each exercise is in.
typedef SwapPicks = ({Map<String, int> swapped, Map<String, int> logged});

SwapPicks swapPicks(AppState state, (String, Tier) slot) {
  final swapped = <String, int>{};
  for (final r in state.sessions) {
    if (r.swaps[slot] case final id?) swapped[id] = (swapped[id] ?? 0) + 1;
  }
  return (swapped: swapped, logged: timesLogged(state));
}

/// Where [id] goes in a slot's swap list before its fit: 0 once the slot
/// was swapped to it, the most swaps first, else 1.
(int, int) swappedFirst(SwapPicks p, String id) => switch (p.swapped[id]) {
  final n? => (0, -n),
  null => (1, 0),
};

/// Where [id] goes among moves that fit a swap as well: 0 when it is in
/// [oftenLogged] workouts and quick logs or more, the most first, else 1.
(int, int) loggedFirst(SwapPicks p, String id) => switch (p.logged[id]) {
  final n? when n >= oftenLogged => (0, -n),
  _ => (1, 0),
};

/// Whether the user often picks [id]: swapped to it in this slot
/// [oftenSwapped] times, or logged it [oftenLogged] times.
bool oftenPicked(SwapPicks p, String id) =>
    (p.swapped[id] ?? 0) >= oftenSwapped || (p.logged[id] ?? 0) >= oftenLogged;

/// The exercise of the newest quick log, null with none.
String? lastQuickLog(AppState state) => state.records.reversed
    .where((r) => r.quick && r.sets.isNotEmpty)
    .firstOrNull
    ?.sets
    .first
    .exercise;

/// The sets of [exercise] in its newest quick log, empty with none.
List<SetLogged> lastQuickSets(AppState state, String exercise) {
  for (final r in state.records.reversed) {
    if (!r.quick) continue;
    final sets = [
      for (final s in r.sets)
        if (s.exercise == exercise) s,
    ];
    if (sets.isNotEmpty) return sets;
  }
  return const [];
}

bool _same<T>(List<T> a, List<T> b) =>
    a.toSet().length == b.toSet().length && a.toSet().containsAll(b);

/// Whether [a] and [b] are worked the same way: the same muscles, primary
/// and secondary, and the same equipment.
bool alike(Builtins b, String x, String y) {
  final (tx, ty) = (b.targets(x), b.targets(y));
  return tx != null &&
      ty != null &&
      b.gear(x) == b.gear(y) &&
      _same(tx.primary, ty.primary) &&
      _same(tx.secondary, ty.secondary);
}

/// A first weight for [ex], which has no weight, from the user's
/// lifts most like it ([alike]): each one's best e1RM in its latest workout
/// becomes a load for [ex]'s reps (`docs/formulas.md` section 19), no
/// heavier than the top weight lifted there. The lightest of them; null
/// when none was logged, or for a bodyweight move or a hold.
int? relatedWeight(AppState state, Exercise ex, Plates plates) {
  final b = state.builtins;
  if (b.factor(ex.id, state.exerciseMeta[ex.id]) != null ||
      b.hold(ex.id) ||
      state.records.any((r) => r.sets.any((s) => s.exercise == ex.id))) {
    return null;
  }
  final daily = state.dailyBodyWeight();
  final done = <String>{};
  int? lightest;
  for (final r in state.records.reversed) {
    final bw = daily.inEffect(r.startedAt.toLocalDate());
    for (final id in {for (final s in r.sets) s.exercise}) {
      if (id == ex.id ||
          done.contains(id) ||
          b.factor(id, state.exerciseMeta[id]) != null ||
          b.hold(id) ||
          !alike(b, id, ex.id)) {
        continue;
      }
      final top = best(
        r.startedAt,
        [
          for (final s in r.sets)
            if (s.exercise == id) s,
        ],
        b,
        state.exerciseMeta,
        bw,
      );
      if (top == null) continue;
      done.add(id);
      final load = epleyLoad(top.e1rm, ex.scheme.reps);
      final w = min(
        b.barbell(ex.id)
            ? plates.round(roundToInt(load))
            : weightFieldFor(b, ex.id, load, bw)!,
        top.topWeight,
      );
      if (lightest == null || w < lightest) lightest = w;
    }
  }
  return lightest;
}

/// Activities done before, the most sessions first, a tie to the newest.
List<Activity> usedActivities(AppState state, int n) {
  final count = <String, int>{};
  final last = <String, Cardio>{};
  for (final c in sortedWith(
    state.cardio.values,
    (a, b) => b.startedAt.compareTo(a.startedAt),
  )) {
    count[c.activity] = (count[c.activity] ?? 0) + 1;
    last.putIfAbsent(c.activity, () => c);
  }
  final order = last.keys.toList();
  final newest = {for (final (i, id) in order.indexed) id: i};
  order.sort(
    (a, b) =>
        count[a] != count[b] ? count[b]! - count[a]! : newest[a]! - newest[b]!,
  );
  return [
    for (final id in order.take(n))
      Activities.of(id) ?? Activity(id, last[id]!.name),
  ];
}

/// How long the user's [activity] sessions usually last: the median of
/// their durations, to the minute, once there are [usualAfter]; else null.
int? usualSec(AppState state, String activity) {
  final d = [
    for (final c in state.cardio.values)
      if (c.activity == activity) c.durationSec,
  ]..sort();
  if (d.length < usualAfter) return null;
  final m = d.length.isOdd
      ? d[d.length ~/ 2].toDouble()
      : (d[d.length ~/ 2 - 1] + d[d.length ~/ 2]) / 2;
  return max(60, roundToInt(m / 60) * 60);
}

/// The stretch routine the user runs most, once one has [usualAfter] runs:
/// its id, a tie to the newest run; null otherwise or when it is gone.
String? usualRoutine(AppState state) {
  final runs = <String, int>{};
  final newest = <String, Stamp>{};
  for (final s in state.stretches.values) {
    final at = Stamp.tryParse(s.at);
    if (at == null ||
        (!StretchRoutines.ids.contains(s.routine) &&
            !state.customStretches.containsKey(s.routine))) {
      continue;
    }
    runs[s.routine] = (runs[s.routine] ?? 0) + 1;
    if (newest[s.routine] case final n? when n.compareTo(at) >= 0) continue;
    newest[s.routine] = at;
  }
  final top = maxWithOrNull(
    runs.keys,
    (a, b) => runs[a] != runs[b]
        ? runs[a]! - runs[b]!
        : newest[a]!.compareTo(newest[b]!),
  );
  return top != null && runs[top]! >= usualAfter ? top : null;
}

/// The routine Stretching opens on: the one chosen in Settings, else the
/// one the user runs most ([usualRoutine]), else After workout.
String defaultRoutine(String? chosen, AppState? state) =>
    chosen ??
    (state == null ? null : usualRoutine(state)) ??
    StretchRoutines.idAfterWorkout;
