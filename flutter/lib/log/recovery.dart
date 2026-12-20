import 'dart:math' as math;

import '../engine/strength.dart';
import 'app_state.dart';
import 'events.dart';
import 'kotlin.dart';
import 'muscles.dart';
import 'stats.dart';
import 'time.dart';

/// One muscle's share of one logged set: [Muscles.credit] per set, a set
/// taken to failure counting [failureFactor] times.
typedef Hit = ({Stamp at, Muscle muscle, double load});

/// The fatigue at which a muscle reads 0% recovered.
const fullFatigue = 8.0;

/// The share recovered at which a muscle counts as back.
const recoveredAt = 0.9;

/// What one set taken to failure weighs against one stopped short of it:
/// Refalo 2023's velocity loss after sets to failure over sets left at 3
/// reps in reserve (ADR 60).
const failureFactor = 3.0;

const bigHours = 24.0;
const smallHours = 18.0;

const big = {
  Muscle.chest,
  Muscle.upperBack,
  Muscle.lowerBack,
  Muscle.glutes,
  Muscle.quads,
  Muscle.hamstrings,
};

/// The time constant, in hours, of [m]'s fatigue decay.
double hoursOf(Muscle m) => big.contains(m) ? bigHours : smallHours;

/// A logged set, the time it was logged (its workout's start when the log
/// holds no set time) and the day of its workout's start.
typedef TimedSet = ({Stamp at, Day day, SetLogged set});

extension MuscleHits on AppState {
  /// Every set of the finished workouts and the open one, oldest first.
  List<TimedSet> timedSets() => [
    for (final s in records)
      for (final (i, set) in s.sets.indexed)
        (
          at: i < s.setTimes.length ? s.setTimes[i] : s.startedAt,
          day: s.startedAt.toLocalDate(),
          set: set,
        ),
    if (active case final a?)
      for (final l in sortedWith(a.sets.values, (x, y) => x.ts.compareTo(y.ts)))
        (at: l.ts, day: a.startedAt.toLocalDate(), set: l.event),
  ];

  /// Every done set's hits.
  List<Hit> hits() => [
    for (final t in timedSets())
      if (t.set.done)
        if (builtins.targets(t.set.exercise) case final m?)
          for (final MapEntry(key: muscle, value: c) in Muscles.credit(
            m,
          ).entries)
            (at: t.at, muscle: muscle, load: c * setsWeighed(t.set)),
  ];
}

/// Whether [set] was taken to failure: the strength model reads it at 0
/// reps in reserve (an AMRAP or a missed set, or RPE 10).
bool toFailure(SetLogged set) =>
    rirForSet(set.rpe, set.amrap, set.actualReps < set.targetReps) == 0;

/// The sets [set]'s line stands for, its one set to failure, if any,
/// counted [failureFactor] times.
double setsWeighed(SetLogged set) =>
    (set.sets ?? 1) - 1 + (toFailure(set) ? failureFactor : 1.0);

/// Each muscle's fatigue at [now]: every hit decays exponentially with the
/// muscle's time constant from the moment it was logged. Hits after [now]
/// have not happened yet and count for nothing.
Map<Muscle, double> fatigue(Iterable<Hit> hits, Stamp now) {
  final out = <Muscle, double>{};
  for (final h in hits) {
    final sec = Stamp.secondsBetween(h.at, now);
    if (sec < 0) continue;
    final f = h.load * math.exp(-sec / 3600 / hoursOf(h.muscle));
    out[h.muscle] = (out[h.muscle] ?? 0) + f;
  }
  return out;
}

/// The share of a muscle recovered at [fatigue], 0 to 1.
double recovered(double fatigue) =>
    1 - math.min(math.max(fatigue, 0.0) / fullFatigue, 1.0);

/// Whole hours until [m], at [fatigue] now, is [recoveredAt] recovered with
/// no more sets; 0 when it already is.
int hoursUntilBack(Muscle m, double fatigue) {
  if (recovered(fatigue) >= recoveredAt) return 0;
  return (hoursOf(m) * math.log(fatigue / ((1 - recoveredAt) * fullFatigue)))
      .ceil();
}

/// The day each muscle was last trained, on or before [today].
Map<Muscle, Day> lastTrained(Iterable<Hit> hits, Day today) {
  final out = <Muscle, Day>{};
  for (final h in hits) {
    final d = h.at.toLocalDate();
    if (d.isAfter(today)) continue;
    final last = out[h.muscle];
    if (last == null || d.isAfter(last)) out[h.muscle] = d;
  }
  return out;
}

/// Days since each muscle was last trained, as of [today]; null for one
/// never trained.
Map<Muscle, int?> daysSince(Iterable<Hit> hits, Day today) {
  final last = lastTrained(hits, today);
  return {
    for (final m in Muscle.values)
      m: switch (last[m]) {
        final d? => today.epochDay - d.epochDay,
        null => null,
      },
  };
}
