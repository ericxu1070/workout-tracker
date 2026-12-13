import 'app_state.dart';
import 'events.dart';
import 'kotlin.dart';
import 'time.dart';

final class DayNeeds {
  const DayNeeds(this.day, this.meal, this.water, this.weighIn, this.workout);

  final Day day;
  final bool meal;
  final bool water;
  final bool weighIn;
  final bool workout;

  bool get done => meal && water && weighIn;

  List<String> get missing => [
    if (!meal) 'meal',
    if (!water) 'water',
    if (!weighIn) 'weigh-in',
  ];
}

final class Streak {
  const Streak(this.days, this.today, this.ended);

  final int days;
  final DayNeeds today;
  final int? ended;

  Day get through => today.done ? today.day : today.day.minusDays(1);
}

Stamp? mealTime(String name) {
  if (!name.endsWith('.jpg') || _photoIndex(name) == 0) return null;
  return parseMealStamp(substringBefore(removeSuffix(name, '.jpg'), '_'));
}

Stamp? scanTime(String name) =>
    name.endsWith('.scan') ? parseMealStamp(removeSuffix(name, '.scan')) : null;

List<(Stamp, FoodEstimate)> scans(Iterable<FoodEstimate> estimates) =>
    sortedWith([
      for (final e in estimates)
        if (e.confirmed)
          if (scanTime(e.meal) case final at?) (at, e),
    ], (a, b) => a.$1.compareTo(b.$1));

int _photoIndex(String name) {
  final base = removeSuffix(name, '.jpg');
  if (!base.contains('_')) return 1;
  final suffix = substringAfter(base, '_');
  final i = toIntOrNull(suffix);
  return i != null && i >= 2 && suffix == '$i' ? i : 0;
}

Streak streak(
  AppState state,
  List<Stamp> meals,
  Day today, [
  Set<Day> missedWorkouts = const {},
]) {
  final mealDays = {for (final m in meals) m.toLocalDate()};
  for (final name in state.foodEstimates.keys) {
    final at = mealTime(name);
    if (at != null) mealDays.add(at.toLocalDate());
  }
  for (final (at, _) in scans(state.foodEstimates.values)) {
    mealDays.add(at.toLocalDate());
  }
  final waterDays = {
    for (final w in state.water.values)
      if (Stamp.tryParse(w.at) case final at?) at.toLocalDate(),
  };
  final weighDays = {
    for (final w in state.bodyWeights.values) w.at.toLocalDate(),
  };
  final workoutDays = {
    for (final s in state.sessions)
      if (!s.quick) s.startedAt.toLocalDate(),
    for (final o in state.oneOffs.values) o.startedAt.toLocalDate(),
  };
  final active = state.active;
  if (active != null && active.sets.isNotEmpty) {
    workoutDays.add(active.startedAt.toLocalDate());
  }
  DayNeeds needs(Day d) => DayNeeds(
    d,
    mealDays.contains(d),
    waterDays.contains(d),
    weighDays.contains(d),
    workoutDays.contains(d),
  );
  bool counts(Day d) => needs(d).done && !missedWorkouts.contains(d);
  Day? first;
  for (final d in weighDays) {
    if (first == null || d.compareTo(first) < 0) first = d;
  }
  int runEnding(Day d) {
    var n = 0;
    var day = d;
    while (first != null && !day.isBefore(first) && counts(day)) {
      n++;
      day = day.minusDays(1);
    }
    return n;
  }

  final now = needs(today);
  final yesterday = today.minusDays(1);
  final before = runEnding(yesterday);
  final days = i32(before + (counts(today) ? 1 : 0));
  int? ended;
  if (days == 0) {
    final r = runEnding(yesterday.minusDays(1));
    ended = r > 0 ? r : null;
  }
  return Streak(days, now, ended);
}

int? milestoneStep(int days) {
  var m = 7;
  var step = 0;
  while (m < days) {
    m *= 2;
    step++;
  }
  return m == days ? step : null;
}
