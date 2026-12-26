import '../log/app_state.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../remind/habit.dart' show dayStartHour;
import 'food_log.dart';
import 'nutrition.dart';
import 'open_food_facts.dart';

/// A confirmed food and when it was eaten: a meal photo's estimate or a
/// scan.
typedef Eaten = ({Stamp at, FoodEstimate est});

/// A food the user logs again and again, with its newest estimate.
typedef Usual = ({FoodEstimate last, int times});

/// How many confirmed meal photos a part of the day needs before its own
/// calories start an unknown food's estimate.
const usualKcalAfter = 5;

/// How many times a food is logged in a part of the day before it is usual
/// there.
const usualAfter = 2;

/// Every confirmed food in [all], oldest first.
List<Eaten> eaten(Iterable<FoodEstimate> all) => sortedWith([
  for (final e in all)
    if (e.confirmed)
      if (mealTime(e.meal) ?? scanTime(e.meal) case final at?) (at: at, est: e),
], (a, b) => a.at.compareTo(b.at));

String _key(String label) => label.trim().toLowerCase();

/// The foods logged [usualAfter] times or more in [group], most first, then
/// the newest; at most [top]. A photo saved without a name is not a food.
List<Usual> usualFoods(
  Iterable<FoodEstimate> all,
  MealGroup group, {
  int top = 3,
}) {
  final byLabel = <String, ({Eaten last, int times})>{};
  for (final e in eaten(all)) {
    if (MealGroup.of(e.at) != group || _key(e.est.label) == 'meal') continue;
    final was = byLabel[_key(e.est.label)];
    byLabel[_key(e.est.label)] = (last: e, times: (was?.times ?? 0) + 1);
  }
  final ranked = byLabel.values.where((u) => u.times >= usualAfter).toList()
    ..sort(
      (a, b) => a.times != b.times
          ? b.times.compareTo(a.times)
          : b.last.at.compareTo(a.last.at),
    );
  return [for (final u in ranked.take(top)) (last: u.last.est, times: u.times)];
}

/// [usual] confirmed again for the photo named [photo], as last time.
FoodEstimate again(Usual usual, String photo) => FoodEstimate(
  meal: photo,
  label: usual.last.label,
  kcalLow: usual.last.kcalLow,
  kcalHigh: usual.last.kcalHigh,
  confirmed: true,
);

/// The scan name for a food eaten at [at] with no photo: a second later while
/// another food holds that second, removed ones included, so none ever
/// replaces another.
String freeScanName(AppState state, Stamp at) {
  var t = Stamp(at.date, at.secondOfDay, at.offset);
  while (state.foodEstimates.containsKey(FoodLog.scanName(t))) {
    t = t.plusSeconds(1);
  }
  return FoodLog.scanName(t);
}

/// [usual] eaten again at [at] with no photo, as last time.
FoodEstimate againAt(AppState state, Usual usual, Stamp at) => FoodEstimate(
  meal: freeScanName(state, at),
  label: usual.last.label,
  kcalLow: usual.last.kcalLow,
  kcalHigh: usual.last.kcalHigh,
  confirmed: true,
  barcode: usual.last.barcode,
  brand: usual.last.brand,
  servings: usual.last.servings,
);

/// The usual foods at [now]'s time of day, and whether each was eaten since
/// it began. Today's do not change which they are, so the list holds still
/// as they are logged.
List<({Usual usual, bool eaten})> usualNow(
  Iterable<FoodEstimate> all,
  Stamp now,
) {
  final group = MealGroup.of(now);
  final today = foodDay(now);
  final before = <FoodEstimate>[];
  final had = <String>{};
  for (final (:at, :est) in eaten(all)) {
    if (foodDay(at).isBefore(today)) {
      before.add(est);
    } else if (foodDay(at) == today && MealGroup.of(at) == group) {
      had.add(_key(est.label));
    }
  }
  return [
    for (final u in usualFoods(before, group))
      (usual: u, eaten: had.contains(_key(u.last.label))),
  ];
}

int _middle(List<int> xs) {
  final s = [...xs]..sort();
  return (s[(s.length - 1) ~/ 2] + s[s.length ~/ 2]) ~/ 2;
}

/// The middle of the confirmed meal photos' calories in [group], once there
/// are [usualKcalAfter] of them; null before.
KcalRange? usualKcal(Iterable<FoodEstimate> all, MealGroup group) {
  final ests = [
    for (final e in all)
      if (e.confirmed)
        if (mealTime(e.meal) case final at? when MealGroup.of(at) == group) e,
  ];
  if (ests.length < usualKcalAfter) return null;
  final low = _middle([for (final e in ests) e.kcalLow]);
  final high = _middle([for (final e in ests) e.kcalHigh]);
  return KcalRange(low < 0 ? 0 : low, high > low ? high : low + 1);
}

/// The scans of [barcode], oldest first.
List<FoodEstimate> scansOf(Iterable<FoodEstimate> all, String barcode) => [
  for (final (_, e) in scans(all))
    if (e.barcode == barcode) e,
];

/// The product [last] logged, whose calories per serving give back its own
/// calories at its own servings.
Product productOf(FoodEstimate last) {
  final servings = last.servings ?? 1;
  return Product(
    last.barcode ?? '',
    last.label,
    last.brand,
    mathRound(last.kcalLow / servings),
    '1 serving',
  );
}

/// When meals were eaten: [photos]' times and every confirmed food's in
/// [all], each second once.
List<Stamp> mealTimes(Iterable<FoodEstimate> all, Iterable<Stamp> photos) {
  final seen = <int>{};
  return [
    for (final at in [...photos, for (final e in eaten(all)) e.at])
      if (seen.add(at.epochSecond)) at,
  ];
}

/// How many meals in a part of the day, over the [usualMealDays] days to
/// today, make its time usual.
const usualMealAfter = 3;
const usualMealDays = 21;

/// The middle time, in minutes after midnight, of the meals in [group] over
/// the [usualMealDays] days to [today]; null with fewer than
/// [usualMealAfter].
int? usualMealMinutes(Iterable<Stamp> meals, MealGroup group, Day today) {
  final from = today.minusDays(usualMealDays);
  final minutes = [
    for (final at in meals)
      if (MealGroup.of(at) == group &&
          !foodDay(at).isBefore(from) &&
          !today.isBefore(foodDay(at)))
        (at.secondOfDay ~/ 60 - dayStartHour * 60) % (24 * 60),
  ];
  if (minutes.length < usualMealAfter) return null;
  return (_middle(minutes) + dayStartHour * 60) % (24 * 60);
}
