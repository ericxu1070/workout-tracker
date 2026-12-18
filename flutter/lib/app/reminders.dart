import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/rhythm.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../remind/habit.dart';
import '../settings/prefs.dart';

/// The time the user usually starts a workout, once 3 workouts teach it.
LocalTime? usualWorkoutTime(AppState state, OffsetOf offsetOf) {
  final ema = rebuildHabits(state, const [], offsetOf).workout;
  return ema.allN < 3 ? null : minutesFrom4amToTime(ema.allMean);
}

/// How many days ahead the reminder times reach (ADR 38).
const reminderDays = 14;

const _mealDelayMin = 20;
const _mealWindowMin = 90;
const _waterCheckMin = 30;

DateTime _wall(Day d, int hour, int minute) =>
    DateTime.utc(d.year, d.month, d.day, hour, minute);

Day _day(DateTime d) => Day(d.year, d.month, d.day);

/// Each reminder's local date-times over the next [reminderDays] days, the
/// times `HabitAlarm.kt` picks one at a time, each left out when the check
/// the Kotlin app makes as it fires would hold it back if nothing more were
/// logged: today's weigh-in or stretch is in, a meal was eaten near it,
/// water is on pace, anything was trained that day ([trainedOn]). Workouts
/// fall on [likelyDays], at the time set by hand, else the usual start time
/// on that weekday once 3 workouts teach it. A kind that is off gets none.
Map<HabitKind, List<DateTime>> reminderTimes(
  AppState state,
  List<Stamp> meals,
  Prefs prefs,
  Stamp now,
  OffsetOf offsetOf,
) {
  final habits = rebuildHabits(state, meals, offsetOf);
  final wallNow = _wall(now.date, 0, 0).add(Duration(seconds: now.secondOfDay));
  final today = _day(logicalDateOf(wallNow));

  Stamp stamp(DateTime t) {
    final local = t.millisecondsSinceEpoch ~/ 1000;
    final offset = offsetOf(local - offsetOf(local));
    return Stamp.ofEpochSecond(local - offset, offset);
  }

  List<DateTime> ahead(Iterable<DateTime> times, bool Function(Stamp) posts) =>
      [
        for (final t in times)
          if (t.isAfter(wallNow) && posts(stamp(t))) t,
      ]..sort();

  Iterable<DateTime> daily(
    List<LocalTime> Function(Day day) times, [
    int delayMin = 0,
  ]) sync* {
    for (var i = 0; i < reminderDays; i++) {
      final d = today.plusDays(i);
      for (final t in times(d)) {
        yield _wall(
          t.hour < dayStartHour ? d.plusDays(1) : d,
          t.hour,
          t.minute + delayMin,
        );
      }
    }
  }

  List<LocalTime> Function(Day) learned(HabitKind kind, int minutes) {
    final fixed = [(hour: minutes ~/ 60, minute: minutes % 60)];
    return (d) => habits.count(kind) < 3
        ? fixed
        : switch (habits.predict(kind, _wall(d, 0, 0))) {
            [] => fixed,
            final p => p,
          };
  }

  final eaten = [
    ...meals,
    for (final (at, _) in scans(state.foodEstimates.values)) at,
  ];

  Iterable<DateTime> waterChecks() sync* {
    for (var i = 0; i < reminderDays; i++) {
      final d = now.date.plusDays(i);
      final wake = habits.predictedWakeTime(d);
      for (
        var m = _waterCheckMin;
        m < WaterLog.activeHours * 60;
        m += _waterCheckMin
      ) {
        yield _wall(d, wake.hour, wake.minute + m);
      }
    }
  }

  bool behindOnWater(Stamp at) {
    final wake = habits.predictedWakeTime(at.date);
    return WaterLog.shouldRemindAt(
      state,
      at,
      wakeSec: wake.hour * 3600 + wake.minute * 60,
      goalMl: WaterLog.goalMl(state, at.date, prefs.waterGoalOverrideMl),
    );
  }

  List<DateTime> workoutTimes() {
    final last = today.plusDays(reminderDays);
    final days = {
      for (final d in likelyDays(state, today, reminderDays + 1))
        if (!d.isAfter(last)) d,
    };
    final minutes = prefs.workoutReminderMinutes;
    final at = prefs.workoutReminderSetByHand
        ? (Day _) => [(hour: minutes ~/ 60, minute: minutes % 60)]
        : learned(HabitKind.workout, minutes);
    return ahead(
      daily((d) => days.contains(d) ? at(d) : const []),
      (at) => !trainedOn(state, at.date),
    );
  }

  return {
    HabitKind.weighIn: prefs.weighInReminder
        ? ahead(
            daily(learned(HabitKind.weighIn, prefs.weighInMinutes)),
            (at) => !state.hasWeighIn(at.date),
          )
        : [],
    HabitKind.meal: prefs.mealReminder
        ? ahead(
            daily(
              (d) => habits.predict(HabitKind.meal, _wall(d, 0, 0)),
              _mealDelayMin,
            ),
            (at) {
              final slot = at.epochSecond - _mealDelayMin * 60;
              return !eaten.any(
                (e) => (e.epochSecond - slot).abs() ~/ 60 <= _mealWindowMin,
              );
            },
          )
        : [],
    HabitKind.stretch: prefs.stretchReminder
        ? ahead(
            daily(learned(HabitKind.stretch, prefs.stretchReminderMinutes)),
            (at) => !state.hasStretch(at.date, offsetOf),
          )
        : [],
    HabitKind.water: prefs.waterReminder
        ? ahead(waterChecks(), behindOnWater)
        : [],
    HabitKind.workout: prefs.workoutReminder ? workoutTimes() : [],
  };
}
