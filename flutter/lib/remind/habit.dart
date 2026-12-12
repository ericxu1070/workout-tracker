/// Reminder habits (ADR 14). A wall-clock time or date is a [DateTime] with
/// `isUtc` set, read as local time in whatever zone the caller converted to;
/// nothing here reads the machine's zone.
library;

enum HabitKind { weighIn, meal, stretch, water }

const dayStartHour = 4;
const minutesPerDay = 24 * 60;
const alphaWeekday = 0.3;
const alphaAll = 0.15;
const mealSlotWindowMin = 90;
const mealSlotExpiryDays = 21;
const maxMealSlots = 4;

typedef LocalTime = ({int hour, int minute});

/// An instant and the offset of the user's zone at that instant.
typedef Zoned = ({DateTime at, Duration offset});

DateTime localOf(Zoned z) => z.at.toUtc().add(z.offset);

int timeToMinutesFrom4am(LocalTime time) =>
    (time.hour * 60 + time.minute - dayStartHour * 60 + minutesPerDay) %
    minutesPerDay;

LocalTime minutesFrom4amToTime(double minutes) {
  final total =
      (_roundToInt(minutes) + dayStartHour * 60).toSigned(32) % minutesPerDay;
  return (hour: total ~/ 60, minute: total % 60);
}

/// Kotlin's `roundToInt`: ties go up, NaN throws, the rest clamps to 32 bits.
int _roundToInt(double x) {
  if (x.isNaN) throw ArgumentError('Cannot round NaN value.');
  if (x > 2147483647) return 2147483647;
  if (x < -2147483648) return -2147483648;
  final floor = x.floorToDouble();
  return (x - floor >= 0.5 ? floor + 1 : floor).toInt();
}

DateTime logicalDateOf(DateTime local) => DateTime.utc(
  local.year,
  local.month,
  local.day - (local.hour < dayStartHour ? 1 : 0),
);

LocalTime _timeOf(DateTime local) => (hour: local.hour, minute: local.minute);

int _daysBetween(DateTime from, DateTime to) => to.difference(from).inDays;

int _compareTimes(LocalTime a, LocalTime b) =>
    (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

/// Means per weekday, index 0 for Monday, and over all days.
final class WeekdayEma {
  WeekdayEma({
    List<double>? mean,
    List<int>? n,
    this.allMean = 0.0,
    this.allN = 0,
  }) : mean = List.unmodifiable(mean ?? List.filled(7, 0.0)),
       n = List.unmodifiable(n ?? List.filled(7, 0));

  final List<double> mean;
  final List<int> n;
  final double allMean;
  final int allN;

  /// [weekday] as [DateTime.weekday], 1 for Monday.
  WeekdayEma update(int weekday, double minutesFrom4am) {
    final d = weekday - 1;
    final newMean = [...mean];
    final newN = [...n];
    if (newN[d] == 0) {
      newMean[d] = minutesFrom4am;
      newN[d] = 1;
    } else {
      newMean[d] =
          (1.0 - alphaWeekday) * newMean[d] + alphaWeekday * minutesFrom4am;
      newN[d] += 1;
    }
    return WeekdayEma(
      mean: newMean,
      n: newN,
      allMean: allN == 0
          ? minutesFrom4am
          : (1.0 - alphaAll) * allMean + alphaAll * minutesFrom4am,
      allN: allN + 1,
    );
  }

  /// Shrinks toward the all-days mean while a weekday is new:
  /// (n_d * mu_d + 2 * mu_all) / (n_d + 2).
  double? predictMinutes(int weekday) {
    if (allN == 0) return null;
    final nd = n[weekday - 1].toDouble();
    return (nd * mean[weekday - 1] + 2.0 * allMean) / (nd + 2.0);
  }

  LocalTime? predictTime(int weekday) => switch (predictMinutes(weekday)) {
    final m? => minutesFrom4amToTime(m),
    null => null,
  };
}

final class MealSlot {
  const MealSlot(this.mean, this.n, this.lastDate);

  final double mean;
  final int n;
  final DateTime lastDate;

  LocalTime time() => minutesFrom4amToTime(mean);
}

/// Up to [maxMealSlots] slots per weekday. A meal updates the nearest slot
/// within [mealSlotWindowMin], else makes one; a slot not hit in
/// [mealSlotExpiryDays] is dropped.
final class MealTracker {
  const MealTracker({this.slots = const {}, this.totalCount = 0});

  final Map<int, List<MealSlot>> slots;
  final int totalCount;

  MealTracker addMealAt(DateTime local) => addMeal(
    logicalDateOf(local),
    timeToMinutesFrom4am(_timeOf(local)).toDouble(),
  );

  MealTracker addMeal(DateTime logicalDate, double minutes) {
    final weekday = logicalDate.weekday;
    final active = [
      for (final s in slots[weekday] ?? const <MealSlot>[])
        if (_daysBetween(s.lastDate, logicalDate) <= mealSlotExpiryDays) s,
    ];
    var nearestIdx = -1;
    var nearestDist = double.maxFinite;
    for (final (i, s) in active.indexed) {
      final dist = (minutes - s.mean).abs();
      if (dist < nearestDist) {
        nearestDist = dist;
        nearestIdx = i;
      }
    }
    if (nearestIdx >= 0 && nearestDist <= mealSlotWindowMin) {
      final s = active[nearestIdx];
      active[nearestIdx] = MealSlot(
        (1.0 - alphaWeekday) * s.mean + alphaWeekday * minutes,
        s.n + 1,
        logicalDate,
      );
    } else {
      active.add(MealSlot(minutes, 1, logicalDate));
      if (active.length > maxMealSlots) {
        active.remove(
          active.reduce((a, b) => b.lastDate.isBefore(a.lastDate) ? b : a),
        );
      }
    }
    final sorted = active.indexed.toList()
      ..sort((a, b) {
        final byMean = a.$2.mean.compareTo(b.$2.mean);
        return byMean != 0 ? byMean : a.$1.compareTo(b.$1);
      });
    return MealTracker(
      slots: {
        ...slots,
        weekday: [for (final (_, s) in sorted) s],
      },
      totalCount: totalCount + 1,
    );
  }

  List<LocalTime> predict(DateTime date) => [
    for (final s in slots[date.weekday] ?? const <MealSlot>[])
      if (_daysBetween(s.lastDate, date) <= mealSlotExpiryDays) s.time(),
  ]..sort(_compareTimes);
}

/// Only each logical day's first event trains the EMA.
WeekdayEma firstPerDay(Iterable<DateTime> local) {
  final first = <DateTime, int>{};
  for (final t in local) {
    final m = timeToMinutesFrom4am(_timeOf(t));
    first.update(
      logicalDateOf(t),
      (was) => m < was ? m : was,
      ifAbsent: () => m,
    );
  }
  return (first.keys.toList()..sort()).fold(
    WeekdayEma(),
    (ema, day) => ema.update(day.weekday, first[day]!.toDouble()),
  );
}

final class HabitModel {
  HabitModel({
    WeekdayEma? weighIn,
    this.meals = const MealTracker(),
    WeekdayEma? stretch,
  }) : weighIn = weighIn ?? WeekdayEma(),
       stretch = stretch ?? WeekdayEma();

  /// The model the log's weigh-ins, stretches and meal photos teach.
  factory HabitModel.of({
    required Iterable<Zoned> weighIns,
    required Iterable<Zoned> stretches,
    required Iterable<Zoned> meals,
  }) => HabitModel(
    weighIn: firstPerDay(weighIns.map(localOf)),
    meals: (meals.toList()..sort((a, b) => a.at.compareTo(b.at))).fold(
      const MealTracker(),
      (t, m) => t.addMealAt(localOf(m)),
    ),
    stretch: firstPerDay(stretches.map(localOf)),
  );

  final WeekdayEma weighIn;
  final MealTracker meals;
  final WeekdayEma stretch;

  List<LocalTime> predict(HabitKind kind, DateTime date) => switch (kind) {
    HabitKind.weighIn => [?weighIn.predictTime(date.weekday)],
    HabitKind.meal => meals.predict(date),
    HabitKind.stretch => [?stretch.predictTime(date.weekday)],
    HabitKind.water => [],
  };

  int count(HabitKind kind) => switch (kind) {
    HabitKind.weighIn => weighIn.allN,
    HabitKind.meal => meals.totalCount,
    HabitKind.stretch => stretch.allN,
    HabitKind.water => 0,
  };
}
