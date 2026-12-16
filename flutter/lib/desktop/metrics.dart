import 'dart:math' as math;

import '../log/exact.dart';
import '../log/time.dart';
import 'log.dart';

/// A chart point: [t] in milliseconds on the log's own clock (a day at its
/// noon), so every chart reads the same on any machine's time zone.
typedef Point = ({int t, double v});

typedef AvgPoint = ({int t, double v, double avg});

typedef Lift = ({
  String id,
  String name,
  List<Point> points,
  double latest,
  double ratio,
});

typedef Strength = ({List<Lift> lifts, bool gzclp, bool cycle, bool custom});

typedef VolumeRow = ({
  int week,
  String lift,
  String tier,
  int reps,
  double tonnage,
});

typedef Mark = ({
  int t,
  String kind,
  String tier,
  String fromStage,
  String toStage,
  int fromWeight,
  int toWeight,
});

typedef TimelineRow = ({String id, String name, List<Mark> events});

typedef Timeline = ({List<TimelineRow> rows, int start, int end});

typedef RestRow = ({String tier, int n, double actual, double target});

typedef Totals = ({
  String id,
  String name,
  int sessions,
  double minutes,
  int distanceM,
});

/// Everything the four tabs draw, computed as `docs/log-format.md`'s
/// "Computing the desktop metrics" says.
typedef Dashboard = ({
  int workouts,
  List<Day> weeks,
  Strength strength,
  List<VolumeRow> volume,
  List<Point> sessions,
  List<int> perWeek,
  Timeline timeline,
  List<RestRow> rest,
  List<AvgPoint> bodyWeight,
  List<double> cardioMinutes,
  List<Totals> activities,
  List<AvgPoint> water,
  List<int> stretchesPerWeek,
  int stretchesTotal,
  List<Totals> routines,
});

const mainLifts = ['squat', 'bench', 'deadlift', 'ohp'];
const tiers = ['t1', 't2', 't3', 'cycle', 'custom'];

const _builtInRoutines = {
  'after_workout': 'After workout',
  'flexibility': 'Flexibility',
  'dance': 'Dance mobility',
  'athletics': 'Athletics static',
  'athletics_dynamic': 'Athletics dynamic',
  'desk-reset': 'Desk reset',
  'runners-cooldown': "Runner's cooldown",
  'morning-flow': 'Morning flow',
  'bedtime-wind-down': 'Bedtime wind-down',
  'low-back-relief': 'Low back relief',
  'hip-flexor-reset': 'Hip flexor reset',
  'front-splits': 'Front splits',
  'overhead-mobility': 'Overhead mobility',
  'deep-squat-prep': 'Deep squat prep',
  'calves-and-ankles': 'Calves and ankles',
  'cyclists-cooldown': "Cyclist's cooldown",
  'throwers-shoulder': "Thrower's shoulder",
  'golf-warm-up': 'Golf warm-up',
  'starting-to-stretch': 'Starting to Stretch',
  'sun-salutation-a': 'Sun salutation A',
  'simple-6': 'Simple 6',
  'limber-11': 'Limber 11',
};

int wallMs(Stamp s) => (s.date.epochDay * 86400 + s.secondOfDay) * 1000;

int dayMs(Day d) => (d.epochDay * 86400 + 43200) * 1000;

double epley(double load, int reps) {
  if (reps <= 0 || load <= 0) return 0;
  if (reps == 1) return load;
  final r = math.min(reps, 12);
  return load.isFinite
      ? (Exact.of(load) * Exact.int(30 + r) / Exact.int(30)).toDouble()
      : load * (1 + r / 30);
}

double _factor(String exercise, DeskLog log, [bool own = true]) {
  final m = own ? log.meta[exercise] : null;
  if (m != null && m.factor >= 0) return m.factor;
  if (m != null && m.parent.isNotEmpty) {
    final parent = _factor(m.parent, log, false);
    if (parent >= 0) return parent;
  }
  return log.builtins.baseFactor(exercise) ?? -1;
}

String routineName(DeskLog log, String id) =>
    log.routineNames[id] ?? _builtInRoutines[id] ?? log.name(id);

double _median(List<int> v) {
  final s = [...v]..sort();
  final n = s.length;
  return n.isOdd ? s[n ~/ 2].toDouble() : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

double _bodyWeightOn(DeskLog log, Day day) {
  var weight = 0.0;
  for (final w in log.bodyWeight) {
    if (w.day.compareTo(day) <= 0) weight = w.weight;
  }
  return weight;
}

Strength _strength(DeskLog log) {
  final starts = {for (final s in log.sessions) s.id: s.start};
  final best = <String, Map<int, double>>{};
  final at = <int, Stamp>{};
  var gzclp = false, cycle = false, custom = false;
  for (final s in log.sets) {
    if (s.reps <= 0) continue;
    final start = starts[s.session]!;
    final factor = _factor(s.exercise, log);
    final double estimate;
    if (factor < 0) {
      if (!mainLifts.contains(s.exercise)) continue;
      gzclp |= s.tier == 't1' && s.amrap;
      cycle |= s.tier == 'cycle';
      custom |= s.tier == 'custom';
      estimate = epley(s.weight.toDouble(), s.reps);
    } else {
      final bw = s.bodyweightLb ?? _bodyWeightOn(log, start.date);
      if (bw <= 0) continue;
      final added = s.addedLb ?? s.weight.toDouble();
      final assisted =
          s.exercise.startsWith('assisted_') ||
          (log.meta[s.exercise]?.parent.startsWith('assisted_') ?? false);
      final extra = assisted ? -added.abs() : added;
      estimate = epley(
        [factor, bw, extra].every((v) => v.isFinite)
            ? (Exact.of(factor) * Exact.of(bw) + Exact.of(extra)).toDouble()
            : factor * bw + extra,
        s.reps,
      );
    }
    at[start.epochSecond] = start;
    final byStart = best.putIfAbsent(s.exercise, () => {});
    byStart[start.epochSecond] = math.max(
      byStart[start.epochSecond] ?? 0,
      estimate,
    );
  }
  final others = best.keys.where((k) => !mainLifts.contains(k)).toList()
    ..sort();
  return (
    lifts: [
      for (final id in [...mainLifts, ...others])
        if (best[id] case final byStart?)
          () {
            final keys = byStart.keys.toList()..sort();
            final latest = byStart[keys.last]!;
            final weight = _bodyWeightOn(log, at[keys.last]!.date);
            return (
              id: id,
              name: log.name(id),
              points: [
                for (final k in keys) (t: wallMs(at[k]!), v: byStart[k]!),
              ],
              latest: latest,
              ratio: weight > 0 && latest.isFinite && weight.isFinite
                  ? (Exact.of(latest) / Exact.of(weight)).toDouble()
                  : weight > 0
                  ? latest / weight
                  : 0.0,
            );
          }(),
    ],
    gzclp: gzclp,
    cycle: cycle,
    custom: custom,
  );
}

List<AvgPoint> _sevenDay(Map<Day, double> byDay) {
  final days = byDay.keys.toList()..sort();
  return [
    for (final d in days)
      () {
        final window = [
          for (final o in days)
            if (o.compareTo(d) <= 0 && o.isAfter(d.minusDays(7))) byDay[o]!,
        ];
        return (t: dayMs(d), v: byDay[d]!, avg: exactMean(window));
      }(),
  ];
}

List<Totals> _byShare(Map<String, Totals> totals, num Function(Totals) key) {
  final ids = totals.keys.toList()..sort();
  final out = [for (final id in ids) totals[id]!];
  final indexed = out.indexed.toList()
    ..sort((a, b) {
      final c = key(b.$2).compareTo(key(a.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, t) in indexed) t];
}

Dashboard dashboard(DeskLog log) {
  final workouts = [
    for (final s in log.sessions)
      if (s.sets > 0 && !s.quick) s,
  ];

  Day? first, last;
  void extend(Day d) {
    if (first == null || d.isBefore(first!)) first = d;
    if (last == null || d.isAfter(last!)) last = d;
  }

  for (final s in workouts) {
    extend(s.start.date);
  }
  for (final s in log.sets) {
    extend(s.ts.date);
  }
  for (final c in log.cardio) {
    extend(c.start.date);
  }
  for (final w in log.water) {
    extend(w.at.date);
  }
  for (final st in log.stretches) {
    extend(st.at.date);
  }
  final weeks = <Day>[];
  if (first != null) {
    for (var m = first!.monday; !m.isAfter(last!); m = m.plusDays(7)) {
      weeks.add(m);
    }
  }
  final weekIndex = {for (final (i, m) in weeks.indexed) m: i};
  int weekOf(Day d) => weekIndex[d.monday] ?? 0;

  final buckets = <(int, String, String), ({int reps, int tonnage})>{};
  for (final s in log.sets) {
    final k = (weekOf(s.ts.date), s.exercise, s.tier);
    final b = buckets[k] ?? (reps: 0, tonnage: 0);
    buckets[k] = (
      reps: b.reps + s.reps,
      tonnage: b.tonnage + s.weight * s.reps,
    );
  }
  final volumeKeys = buckets.keys.toList()
    ..sort((a, b) {
      final w = a.$1.compareTo(b.$1);
      if (w != 0) return w;
      final e = a.$2.compareTo(b.$2);
      return e != 0 ? e : a.$3.compareTo(b.$3);
    });

  final perWeek = List.filled(weeks.length, 0);
  for (final s in workouts) {
    perWeek[weekOf(s.start.date)]++;
  }

  final marks = <String, List<Mark>>{for (final l in mainLifts) l: []};
  var start = weeks.isEmpty ? 0 : dayMs(weeks.first);
  var end = start;
  for (final s in workouts) {
    end = math.max(end, wallMs(s.start));
  }
  for (final e in log.events) {
    if (!const {'stage_change', 'reset', 'cycle_repeat'}.contains(e.kind)) {
      continue;
    }
    final t = wallMs(e.ts);
    start = start == 0 ? t : math.min(start, t);
    end = math.max(end, t);
    marks.putIfAbsent(e.exercise, () => []).add((
      t: t,
      kind: e.kind,
      tier: e.tier,
      fromStage: e.fromStage,
      toStage: e.toStage,
      fromWeight: e.fromWeight,
      toWeight: e.toWeight,
    ));
  }
  final others = marks.keys.where((id) => !mainLifts.contains(id)).toList()
    ..sort((a, b) {
      final c = log.name(a).compareTo(log.name(b));
      return c != 0 ? c : a.compareTo(b);
    });

  final previousTier = <String, String>{};
  final rest = <String, (List<int>, List<int>)>{};
  for (final s in log.sets) {
    final previous = previousTier[s.session];
    if (s.rest >= 0 && s.restTarget > 0 && previous != null) {
      final r = rest.putIfAbsent(previous, () => ([], []));
      r.$1.add(s.rest);
      r.$2.add(s.restTarget);
    }
    previousTier[s.session] = s.tier;
  }

  final recent = weeks.length - 8;
  final minutes = List.filled(weeks.length, 0.0);
  final activities = <String, Totals>{};
  for (final c in log.cardio) {
    final week = weekOf(c.start.date);
    minutes[week] += c.durationSec / 60;
    if (week < recent) continue;
    final t = activities[c.activity];
    activities[c.activity] = (
      id: c.activity,
      name: c.name,
      sessions: (t?.sessions ?? 0) + 1,
      minutes: (t?.minutes ?? 0) + c.durationSec / 60,
      distanceM: (t?.distanceM ?? 0) + c.distanceM,
    );
  }

  final stretchCounts = List.filled(weeks.length, 0);
  final routines = <String, Totals>{};
  for (final st in log.stretches) {
    final week = weekOf(st.at.date);
    stretchCounts[week]++;
    if (week < recent) continue;
    final t = routines[st.routine];
    routines[st.routine] = (
      id: st.routine,
      name: routineName(log, st.routine),
      sessions: (t?.sessions ?? 0) + 1,
      minutes: (t?.minutes ?? 0) + st.durationSec / 60,
      distanceM: 0,
    );
  }

  final dailyWater = <Day, double>{};
  for (final w in log.water) {
    dailyWater[w.at.date] = (dailyWater[w.at.date] ?? 0) + w.ml;
  }

  return (
    workouts: workouts.length,
    weeks: weeks,
    strength: _strength(log),
    volume: [
      for (final k in volumeKeys)
        (
          week: k.$1,
          lift: mainLifts.contains(k.$2) ? k.$2 : 'other',
          tier: k.$3,
          reps: buckets[k]!.reps,
          tonnage: buckets[k]!.tonnage.toDouble(),
        ),
    ],
    sessions: [
      for (final s in workouts) (t: wallMs(s.start), v: s.durationSec / 60),
    ],
    perWeek: perWeek,
    timeline: (
      rows: [
        for (final id in [...mainLifts, ...others])
          (id: id, name: log.name(id), events: marks[id]!),
      ],
      start: start,
      end: end,
    ),
    rest: [
      for (final tier in tiers)
        if (rest[tier] case (final actual, final target))
          (
            tier: tier,
            n: actual.length,
            actual: _median(actual),
            target: _median(target),
          ),
    ],
    bodyWeight: _sevenDay({for (final w in log.bodyWeight) w.day: w.weight}),
    cardioMinutes: minutes,
    activities: _byShare(activities, (t) => t.minutes),
    water: _sevenDay(dailyWater),
    stretchesPerWeek: stretchCounts,
    stretchesTotal: log.stretches.length,
    routines: _byShare(routines, (t) => t.sessions),
  );
}
