import '../food/food_log.dart';
import '../food/usual.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/rhythm.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../remind/habit.dart';
import '../settings/prefs.dart';

/// When the user usually starts a workout, weighs in and stretches, each
/// once 3 of them teach it.
UsualTimes usualTimes(AppState state, OffsetOf offsetOf) {
  final habits = rebuildHabits(state, const [], offsetOf);
  LocalTime? usual(WeekdayEma ema) =>
      ema.allN < 3 ? null : minutesFrom4amToTime(ema.allMean);
  return (
    workout: usual(habits.workout),
    weighIn: usual(habits.weighIn),
    stretch: usual(habits.stretch),
  );
}

typedef UsualTimes = ({
  LocalTime? workout,
  LocalTime? weighIn,
  LocalTime? stretch,
});

/// How many days ahead the reminder times reach.
const reminderDays = 14;

const _mealDelayMin = 20;
const _mealWindowMin = 90;
const _waterCheckMin = 30;

DateTime _wall(Day d, int hour, int minute) =>
    DateTime.utc(d.year, d.month, d.day, hour, minute);

Day _day(DateTime d) => Day(d.year, d.month, d.day);

/// The meal times reminders keep to before any meal is logged.
const fixedMealMinutes = {
  MealGroup.breakfast: 8 * 60,
  MealGroup.lunch: 12 * 60 + 30,
  MealGroup.dinner: 18 * 60 + 30,
};

/// The meal times on [day] reminders follow: a part of the day's time set
/// by hand, else its fixed time before any meal is logged, else the
/// weekday's learned times in it.
List<LocalTime> mealReminderTimes(HabitModel habits, Day day, Prefs prefs) {
  final learned = habits.count(HabitKind.meal) == 0
      ? null
      : habits.predict(HabitKind.meal, _wall(day, 0, 0));
  LocalTime time(int m) => (hour: m ~/ 60, minute: m % 60);
  return [
    for (final g in MealGroup.values)
      if (prefs.mealMinutes(g.name) case final m?)
        time(m)
      else if (learned == null)
        time(fixedMealMinutes[g]!)
      else
        for (final t in learned)
          if (MealGroup.ofHour(t.hour) == g) t,
  ];
}

/// Each reminder's local date-times over the next [reminderDays] days, the
/// times `HabitAlarm.kt` picks one at a time, each left out when the check
/// the Kotlin app makes as it fires would hold it back if nothing more were
/// logged: today's weigh-in or stretch is in, a meal was eaten near it,
/// water is on pace, anything was trained that day ([trainedOn]). Workouts
/// fall on [likelyDays]. A workout, weigh-in or stretch reminder keeps the
/// time set by hand, else the usual one on that weekday once 3 teach it. A
/// kind that is off gets none.
Map<HabitKind, List<DateTime>> reminderTimes(
  AppState state,
  List<Stamp> meals,
  Prefs prefs,
  Stamp now,
  OffsetOf offsetOf,
) {
  final eaten = mealTimes(state.foodEstimates.values, meals);
  final habits = rebuildHabits(state, eaten, offsetOf);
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

  List<LocalTime> Function(Day) timesOf(
    HabitKind kind,
    int minutes, {
    required bool byHand,
  }) {
    final fixed = [(hour: minutes ~/ 60, minute: minutes % 60)];
    return (d) => byHand || habits.count(kind) < 3
        ? fixed
        : switch (habits.predict(kind, _wall(d, 0, 0))) {
            [] => fixed,
            final p => p,
          };
  }

  final paces = <Day, ({int wakeSec, int hours})>{};
  ({int wakeSec, int hours}) pace(Day d) => paces[d] ??= () {
    final wake = habits.predictedWakeTime(d);
    return WaterLog.paceHours(
      state,
      d,
      wakeSec: wake.hour * 3600 + wake.minute * 60,
      fromMin: prefs.waterFromMinutes,
      untilMin: prefs.waterUntilMinutes,
    );
  }();

  final goals = <Day, int>{};
  int goalMl(Day d) =>
      goals[d] ??= WaterLog.goalMl(state, d, prefs.waterGoalOverrideMl);

  Iterable<DateTime> waterChecks() sync* {
    for (var i = 0; i < reminderDays; i++) {
      final d = now.date.plusDays(i);
      final (:wakeSec, :hours) = pace(d);
      for (var m = _waterCheckMin; m < hours * 60; m += _waterCheckMin) {
        yield _wall(d, 0, 0).add(Duration(seconds: wakeSec, minutes: m));
      }
    }
  }

  bool behindOnWater(Stamp at) {
    final (:wakeSec, :hours) = pace(at.date);
    return WaterLog.shouldRemindAt(
      state,
      at,
      wakeSec: wakeSec,
      activeHours: hours,
      goalMl: goalMl(at.date),
    );
  }

  List<DateTime> workoutTimes() {
    final last = today.plusDays(reminderDays);
    final days = {
      for (final d in likelyDays(state, today, reminderDays + 1))
        if (!d.isAfter(last)) d,
    };
    final at = timesOf(
      HabitKind.workout,
      prefs.workoutReminderMinutes,
      byHand: prefs.workoutReminderSetByHand,
    );
    return ahead(
      daily((d) => days.contains(d) ? at(d) : const []),
      (at) => !trainedOn(state, at.date),
    );
  }

  return {
    HabitKind.weighIn: prefs.weighInReminder
        ? ahead(
            daily(
              timesOf(
                HabitKind.weighIn,
                prefs.weighInMinutes,
                byHand: prefs.weighInSetByHand,
              ),
            ),
            (at) => !state.hasWeighIn(at.date),
          )
        : [],
    HabitKind.meal: prefs.mealReminder
        ? ahead(
            daily((d) => mealReminderTimes(habits, d, prefs), _mealDelayMin),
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
            daily(
              timesOf(
                HabitKind.stretch,
                prefs.stretchReminderMinutes,
                byHand: prefs.stretchReminderSetByHand,
              ),
            ),
            (at) => !state.hasStretch(at.date, offsetOf),
          )
        : [],
    HabitKind.water: prefs.waterReminder
        ? ahead(waterChecks(), behindOnWater)
        : [],
    HabitKind.workout: prefs.workoutReminder ? workoutTimes() : [],
  };
}
