import 'dart:math' as math;

import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/events.dart';
import '../log/exact.dart';
import '../log/load.dart';
import '../log/recovery.dart';
import '../log/stats.dart';
import '../log/time.dart';

/// This week's lifting, Monday through [WeekNumbers.today]: done sets, their
/// volume in lb, the sets that set a record as the workout screen marks
/// one, and the days with a workout.
final class WeekNumbers {
  const WeekNumbers(this.sets, this.volume, this.records, this.days);

  final int sets;
  final double volume;
  final int records;
  final Set<Day> days;
}

extension WeekNumbersOf on AppState {
  WeekNumbers weekNumbers(Day today) {
    final monday = today.monday;
    final daily = dailyBodyWeight();
    var sets = 0;
    var volume = 0.0;
    Exact? exact = Exact.int(0);
    var records = 0;
    final days = <Day>{};
    final past = <String, int>{};
    final now = <String, int>{};
    final held = <String, List<SetLogged>>{};
    String? workout;
    void keep(Map<String, int> m, String ex, int e) {
      if (m[ex] == null || e > m[ex]!) m[ex] = e;
    }

    for (final t in timedSets()) {
      final s = t.set;
      if (s.sessionId != workout) {
        workout = s.sessionId;
        now.forEach((ex, e) => keep(past, ex, e));
        now.clear();
      }
      if (!s.done) continue;
      final bw = daily.inEffect(t.day);
      final load = s.load(builtins, exerciseMeta, bw);
      final thisWeek = !t.day.isBefore(monday) && !t.day.isAfter(today);
      final record = builtins.hold(s.exercise)
          ? holdRecord(held[s.exercise] ?? const [], s.weight, s.count)
          : past[s.exercise] != null &&
                isRecord(
                  [past[s.exercise]!, ?now[s.exercise]].reduce(math.max),
                  load,
                  s.actualReps,
                );
      if (thisWeek) {
        final n = s.sets ?? 1;
        sets += n;
        final add = load ?? 0;
        volume += add * s.actualReps * n;
        if (exact != null) {
          exact = add.isFinite
              ? exact + Exact.of(add) * Exact.int(s.actualReps * n)
              : null;
        }
        if (record) records++;
        days.add(t.day);
      }
      (held[s.exercise] ??= []).add(s);
      final e = s.actualReps > 0
          ? s.estimate(builtins, exerciseMeta, bw)
          : null;
      if (e != null) keep(now, s.exercise, e);
    }
    return WeekNumbers(sets, exact?.toDouble() ?? volume, records, days);
  }

  /// The workouts started on [today] that have finished.
  List<SessionRecord> workoutsOn(Day today) => [
    for (final s in workouts)
      if (s.startedAt.toLocalDate() == today) s,
  ];
}
