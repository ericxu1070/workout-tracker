import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import 'fixtures.dart';

/// Today's lunch photo, not yet named.
final usualLunch = at(today, 12, 35);

/// Two weeks of synthetic eating and drinking before today: oatmeal most
/// mornings near 8:00, a chicken salad most lunches near 12:30, salmon on
/// some evenings, the yogurt scanned at 1.5 servings, and 500 ml cups from
/// 7:30 to 21:30.
final usualSeed = usualHistory(today);

/// [usualSeed] for a [today] of the caller's.
List<Event> usualHistory(Day today) => [
  for (var d = 1; d <= 14; d++) ...[
    FoodEstimate(
      meal: FoodLog.name(at(today.minusDays(d), 8, d % 4 * 5)),
      label: 'Oatmeal',
      kcalLow: 300,
      kcalHigh: 420,
      confirmed: true,
    ),
    if (d % 7 != 0)
      FoodEstimate(
        meal: FoodLog.name(at(today.minusDays(d), 12, 25 + d % 3 * 5)),
        label: 'Chicken salad',
        kcalLow: 450,
        kcalHigh: 620,
        confirmed: true,
      ),
    if (d.isEven)
      FoodEstimate(
        meal: FoodLog.name(at(today.minusDays(d), 19, 10)),
        label: 'Salmon and rice',
        kcalLow: 600,
        kcalHigh: 800,
        confirmed: true,
      ),
    if (d % 3 == 0)
      FoodEstimate(
        meal: FoodLog.scanName(at(today.minusDays(d), 10, 15)),
        label: yogurt.name,
        kcalLow: 225,
        kcalHigh: 225,
        confirmed: true,
        barcode: yogurt.barcode,
        brand: yogurt.brand,
        servings: 1.5,
      ),
    for (final (i, (h, m)) in [
      (7, 30),
      (10, 0),
      (13, 0),
      (16, 0),
      (19, 30),
      (21, 30),
    ].indexed)
      WaterLogged(
        id: 'u$d-$i',
        at: at(today.minusDays(d), h, m).format(),
        ml: i == 2 ? 330 : 500,
      ),
  ],
  WaterLogged(id: 'u0', at: at(today, 7, 40).format(), ml: 500),
  WaterLogged(id: 'u1', at: at(today, 10, 5).format(), ml: 500),
  FoodEstimate(
    meal: FoodLog.name(at(today, 8, 5)),
    label: 'Oatmeal',
    kcalLow: 300,
    kcalHigh: 420,
    confirmed: true,
  ),
];

/// A kit with today's oatmeal photo and an unnamed lunch photo.
Kit usualKit() => Kit()
  ..meal(at(today, 8, 5), 0xc9b79c)
  ..meal(usualLunch, 0x6aa84f);
