import '../engine/program.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'day_mix.dart';
import 'events.dart';
import 'exact.dart';
import 'kotlin.dart';
import 'stats.dart';
import 'time.dart';

Day mondayOf(Day day) => day.monday;

final class ActivityTotal {
  const ActivityTotal(
    this.activity,
    this.name,
    this.sessions,
    this.sec,
    this.distanceM,
  );

  final String activity;
  final String name;
  final int sessions;
  final int sec;
  final int? distanceM;
}

final class LiftChange {
  const LiftChange(
    this.exercise,
    this.tier,
    this.stage,
    this.now,
    this.prev,
    this.first,
  );

  final String exercise;
  final Tier tier;
  final String stage;
  final SessionBest now;
  final SessionBest? prev;
  final bool first;
}

final class WeekSummary {
  const WeekSummary({
    required this.monday,
    required this.gymSec,
    required this.prevGymSec,
    required this.workouts,
    required this.cardioSec,
    required this.prevCardioSec,
    required this.cardioSessions,
    required this.stretchSec,
    required this.prevStretchSec,
    required this.stretches,
    required this.byActivity,
    required this.days,
    required this.lifts,
    required this.bodyWeight,
    required this.prevBodyWeight,
  });

  final Day monday;
  final int gymSec;
  final int prevGymSec;
  final int workouts;
  final int cardioSec;
  final int prevCardioSec;
  final int cardioSessions;
  final int stretchSec;
  final int prevStretchSec;
  final int stretches;
  final List<ActivityTotal> byActivity;
  final Map<Day, List<Segment>> days;
  final List<LiftChange> lifts;
  final double? bodyWeight;
  final double? prevBodyWeight;
}

typedef _Slot = (String, String, String);

extension Weeks on AppState {
  Day? firstDay() {
    Day? first;
    for (final d in [
      for (final b in bouts()) b.day,
      for (final w in bodyWeights.values) w.at.toLocalDate(),
    ]) {
      if (first == null || d.compareTo(first) < 0) first = d;
    }
    return first;
  }

  /// The week from [monday], against the first [daysBefore] days of the
  /// week before.
  WeekSummary week(Day monday, {int daysBefore = 7}) {
    int days(Day m) => m == monday ? 7 : daysBefore;
    bool inWeek(Day d, Day m) =>
        d.compareTo(m) >= 0 && d.compareTo(m.plusDays(days(m))) < 0;
    final prevMonday = monday.minusDays(7);
    final lifted = records;
    List<SessionRecord> gym(Day m) => [
      for (final s in sessions)
        if (inWeek(s.startedAt.toLocalDate(), m)) s,
    ];
    List<Cardio> runs(Day m) => sortedWith([
      for (final c in cardio.values)
        if (inWeek(c.startedAt.toLocalDate(), m)) c,
    ], (a, b) => a.startedAt.compareTo(b.startedAt));
    final gymNow = gym(monday);
    final runsNow = runs(monday);
    final allBouts = bouts();
    List<Bout> stretched(Day m) => [
      for (final b in allBouts)
        if (b.kind == Kind.stretch && inWeek(b.day, m)) b,
    ];
    final stretchedNow = stretched(monday);
    final daily = dailyBodyWeight();
    double? mean(Day m) {
      final vs = daily.between(m, m.plusDays(days(m) - 1));
      return vs.isEmpty ? null : exactMean(vs);
    }

    _Slot slot(SetLogged s) =>
        (s.exercise, s.tier, Tier.of(s.tier)?.cyclic == true ? s.stage : '');
    final keys = <_Slot>{
      for (final s in lifted)
        if (inWeek(s.startedAt.toLocalDate(), monday))
          for (final x in s.sets) slot(x),
    };
    final lifts = <LiftChange>[];
    for (final key in keys) {
      final history = <(SessionRecord, SessionBest)>[];
      for (final s in lifted) {
        final sets = [
          for (final x in s.sets)
            if (slot(x) == key) x,
        ];
        final b = builtins.hold(key.$1)
            ? holdBest(s.startedAt, sets)
            : best(
                s.startedAt,
                sets,
                builtins,
                exerciseMeta,
                daily.inEffect(s.startedAt.toLocalDate()),
              );
        if (b != null) history.add((s, b));
      }
      final i = history.lastIndexWhere(
        (h) => inWeek(h.$1.startedAt.toLocalDate(), monday),
      );
      if (i < 0) continue;
      final (session, now) = history[i];
      final stage = session.sets.firstWhere((x) => slot(x) == key).stage;
      final prev = i - 1 >= 0 ? history[i - 1].$2 : null;
      final first =
          prev == null &&
          !lifted.any(
            (s) =>
                s.startedAt.isBefore(session.startedAt) &&
                s.sets.any((x) => x.exercise == key.$1),
          );
      final tier = Tier.of(key.$2);
      if (tier == null) continue;
      lifts.add(LiftChange(key.$1, tier, stage, now, prev, first));
    }

    int sumSec(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);
    final byActivity = <String, List<Cardio>>{};
    for (final c in runsNow) {
      (byActivity[c.activity] ??= []).add(c);
    }

    return WeekSummary(
      monday: monday,
      gymSec: sumSec(gymNow.map((s) => s.durationSec)),
      prevGymSec: sumSec(gym(prevMonday).map((s) => s.durationSec)),
      workouts: gymNow.length,
      cardioSec: sumSec(runsNow.map((c) => c.durationSec)),
      prevCardioSec: sumSec(runs(prevMonday).map((c) => c.durationSec)),
      cardioSessions: runsNow.length,
      stretchSec: sumSec(stretchedNow.map((b) => b.sec)),
      prevStretchSec: sumSec(stretched(prevMonday).map((b) => b.sec)),
      stretches: stretchedNow.length,
      byActivity: sortedByDescending([
        for (final MapEntry(key: id, value: cs) in byActivity.entries)
          ActivityTotal(
            id,
            cs.last.name,
            cs.length,
            sumSec(cs.map((c) => c.durationSec)),
            _distance(cs),
          ),
      ], (a) => a.sec),
      days: dayMix([
        for (final b in allBouts)
          if (inWeek(b.day, monday)) b,
      ]),
      lifts: lifts,
      bodyWeight: mean(monday),
      prevBodyWeight: mean(prevMonday),
    );
  }
}

int? _distance(List<Cardio> cs) {
  final ds = [
    for (final c in cs)
      if (c.distanceM != null) c.distanceM!,
  ];
  return ds.isEmpty ? null : ds.fold<int>(0, (a, b) => i32(a + b));
}
