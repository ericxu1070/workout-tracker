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

  static List<WaterLogged> entriesForDay(AppState state, [Day? day]) {
    final list = sortedBy(state.water.values, (w) => w.at);
    if (day == null) return list;
    return [
      for (final w in list)
        if (Stamp.tryParse(w.at)?.toLocalDate() == day) w,
    ];
  }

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

  /// [wakeSec] is the predicted weigh-in time on [now]'s day, or
  /// [defaultWakeSec].
  static bool shouldRemindAt(
    AppState state,
    Stamp now, {
    required int wakeSec,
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
    );
  }
}
