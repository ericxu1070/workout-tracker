import 'dart:math' as math;

import '../engine/norms.dart';
import 'app_state.dart';
import 'body_weight.dart';
import 'events.dart';
import 'kotlin.dart';
import 'time.dart';

abstract final class WaterLog {
  static const defaultGoalMl = 2500;
  static const defaultCupMl = 250;
  static const deficitThresholdMl = 500;
  static const minReminderIntervalMinutes = 90;
  static const activeHours = 14;
  static const defaultWakeSec = 7 * 3600;
  static const mlPerKg = 30;
  static const liftMlPerHour = 500;
  static const cardioMlPerHour = 1000;
  static const maxActivityMl = 2000;
  static const goalMinMl = 500;
  static const goalMaxMl = 8000;

  static int recommendedMl(double? weightLb, int liftSec, int cardioSec) {
    final base = weightLb != null
        ? weightLb * Norms.kgPerLb * mlPerKg
        : defaultGoalMl.toDouble();
    final activity =
        (liftSec * liftMlPerHour + cardioSec * cardioMlPerHour) / 3600.0;
    final ml = base + (activity > maxActivityMl ? maxActivityMl : activity);
    return i32(mathRound(ml / 100) * 100).clamp(goalMinMl, goalMaxMl);
  }

  static int recommendedMlOn(AppState state, Day day) => recommendedMl(
    state.averageBodyWeight().inEffect(day),
    state.sessions
        .where((s) => s.startedAt.toLocalDate() == day)
        .fold(0, (sum, s) => sum + s.durationSec),
    state.cardio.values
        .where((c) => c.startedAt.toLocalDate() == day)
        .fold(0, (sum, c) => sum + c.durationSec),
  );

  static int goalMl(AppState state, Day day, int? override) =>
      override ?? recommendedMlOn(state, day);

  static String formatVolume(int ml) => '${thousands(ml)} ml';

  static final _days = Expando<Map<Day, List<(WaterLogged, Stamp)>>>();

  static Map<Day, List<(WaterLogged, Stamp)>> _byDay(AppState state) =>
      _days[state] ??= () {
        final days = <Day, List<(WaterLogged, Stamp)>>{};
        for (final w in entriesForDay(state)) {
          if (Stamp.tryParse(w.at) case final at?) {
            (days[at.toLocalDate()] ??= []).add((w, at));
          }
        }
        return days;
      }();

  static List<WaterLogged> entriesForDay(AppState state, [Day? day]) =>
      day == null
      ? sortedBy(state.water.values, (w) => w.at)
      : [
          for (final (w, _)
              in _byDay(state)[day] ?? const <(WaterLogged, Stamp)>[])
            w,
        ];

  static int totalMlForDay(AppState state, Day day) =>
      entriesForDay(state, day).fold(0, (sum, w) => i32(sum + w.ml));

  static List<Event> logWater(AppState state, int ml, Stamp at, [String? id]) {
    if (ml <= 0) return const [];
    var entryId = id;
    for (var n = 0; entryId == null; n++) {
      final candidate = 'wt${at.epochSecond}${n == 0 ? '' : '_$n'}';
      if (!state.water.containsKey(candidate)) entryId = candidate;
    }
    return [WaterLogged(id: entryId, at: at.format(), ml: ml)];
  }

  static List<Event> clearWater(String id) => [WaterCleared(id: id)];

  static const cupMinMl = 100;
  static const cupMaxMl = 1000;
  static const cupStepMl = 50;
  static const usualCupDays = 30;
  static const usualCupAfter = 3;
  static const usualHoursDays = 14;
  static const usualHoursAfter = 3;
  static const minActiveHours = 2;

  /// The amount the user logs most over the [usualCupDays] days to [today],
  /// the newest on a tie, on the cup slider's stops; null with fewer than
  /// [usualCupAfter] entries.
  static int? usualCupMl(AppState state, Day today) {
    final from = today.minusDays(usualCupDays - 1);
    final recent = [
      for (final w in entriesForDay(state))
        if (Stamp.tryParse(w.at)?.toLocalDate() case final d?
            when !d.isBefore(from) && !today.isBefore(d))
          w.ml,
    ];
    if (recent.length < usualCupAfter) return null;
    final counts = <int, int>{};
    for (final ml in recent) {
      counts[ml] = (counts[ml] ?? 0) + 1;
    }
    var best = recent.last;
    for (final ml in recent.reversed) {
      if (counts[ml]! > counts[best]!) best = ml;
    }
    final stop = (best + cupStepMl ~/ 2) ~/ cupStepMl * cupStepMl;
    return stop.clamp(cupMinMl, cupMaxMl);
  }

  static int _middle(List<int> xs) {
    final s = [...xs]..sort();
    return (s[(s.length - 1) ~/ 2] + s[s.length ~/ 2]) ~/ 2;
  }

  /// When the user drinks: the middle of the first and of the last water
  /// on each of the [usualHoursDays] days before [day] with two or more, as
  /// the pace's start and its hours, rounded up; null with fewer than
  /// [usualHoursAfter] such days or under [minActiveHours] between them.
  static ({int wakeSec, int hours})? usualHours(AppState state, Day day) {
    final byDay = _byDay(state);
    final days = [
      for (var i = 1; i <= usualHoursDays; i++)
        if (byDay[day.minusDays(i)] case final drunk? when drunk.length >= 2)
          [for (final (_, at) in drunk) at.secondOfDay]..sort(),
    ];
    if (days.length < usualHoursAfter) return null;
    final first = _middle([for (final s in days) s.first]);
    final last = _middle([for (final s in days) s.last]);
    if (last - first < minActiveHours * 3600) return null;
    return (wakeSec: first, hours: (last - first + 3599) ~/ 3600);
  }

  /// The pace's start and hours on [day]: the times set by hand
  /// ([fromMin], [untilMin], minutes after midnight), else the learned
  /// ones, else [activeHours] from [wakeSec].
  static ({int wakeSec, int hours}) paceHours(
    AppState state,
    Day day, {
    required int wakeSec,
    int? fromMin,
    int? untilMin,
  }) {
    final learned = usualHours(state, day);
    final from = fromMin != null ? fromMin * 60 : learned?.wakeSec ?? wakeSec;
    final until = switch ((untilMin, learned)) {
      (final m?, _) => m * 60,
      (null, final l?) => l.wakeSec + l.hours * 3600,
      _ => from + activeHours * 3600,
    };
    final span = (until - from) % (24 * 3600);
    return (
      wakeSec: from,
      hours: math.max((span + 3599) ~/ 3600, minActiveHours),
    );
  }

  static int _minutesFromWake(int nowSec, int wakeSec) {
    final m = (nowSec - wakeSec) ~/ 60;
    return m < 0 ? m + 24 * 60 : m;
  }

  /// Times of day are seconds since midnight.
  static int expectedIntakeMl(
    int nowSec, {
    int goalMl = defaultGoalMl,
    int wakeSec = defaultWakeSec,
    int activeHours = activeHours,
  }) {
    final total = activeHours * 60;
    final minutes = _minutesFromWake(nowSec, wakeSec);
    if (minutes > total) return nowSec < wakeSec ? 0 : goalMl;
    if (total <= 0) return 0;
    final twice = 2 * minutes * goalMl + total;
    return (twice - twice % (2 * total)) ~/ (2 * total);
  }

  static int intakeDeficitMl(
    int currentIntakeMl,
    int nowSec, {
    int goalMl = defaultGoalMl,
    int wakeSec = defaultWakeSec,
    int activeHours = activeHours,
  }) => i32(
    expectedIntakeMl(
          nowSec,
          goalMl: goalMl,
          wakeSec: wakeSec,
          activeHours: activeHours,
        ) -
        currentIntakeMl,
  );

  static bool shouldRemind(
    int currentIntakeMl,
    int nowSec, {
    int goalMl = defaultGoalMl,
    int wakeSec = defaultWakeSec,
    int? lastReminderSec,
    int activeHours = activeHours,
    int deficitThresholdMl = deficitThresholdMl,
    int minIntervalMinutes = minReminderIntervalMinutes,
  }) {
    if (_minutesFromWake(nowSec, wakeSec) > activeHours * 60 ||
        nowSec < wakeSec) {
      return false;
    }
    final deficit = intakeDeficitMl(
      currentIntakeMl,
      nowSec,
      goalMl: goalMl,
      wakeSec: wakeSec,
      activeHours: activeHours,
    );
    if (deficit <= deficitThresholdMl) return false;
    if (lastReminderSec != null) {
      final since = (nowSec - lastReminderSec) ~/ 60;
      if (since >= 0 && since < minIntervalMinutes) return false;
    }
    return true;
  }

  /// [wakeSec] and [activeHours] are the pace's on [now]'s day
  /// ([paceHours]).
  static bool shouldRemindAt(
    AppState state,
    Stamp now, {
    required int wakeSec,
    int activeHours = activeHours,
    int? goalMl,
    Stamp? lastRemindedAt,
  }) {
    final day = now.toLocalDate();
    final last = lastRemindedAt?.toLocalDate() == day ? lastRemindedAt : null;
    return shouldRemind(
      totalMlForDay(state, day),
      now.secondOfDay,
      goalMl: goalMl ?? recommendedMlOn(state, day),
      wakeSec: wakeSec,
      lastReminderSec: last?.secondOfDay,
      activeHours: activeHours,
    );
  }
}
