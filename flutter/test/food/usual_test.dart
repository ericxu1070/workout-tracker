import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/nutrition.dart';
import 'package:repsilon/food/usual.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = Day(2030, 3, 14);

Stamp _at(int daysAgo, int hour, int minute) =>
    Stamp(_today.minusDays(daysAgo), hour * 3600 + minute * 60, -7 * 3600);

FoodEstimate _photo(
  Stamp at,
  String label,
  int low,
  int high, {
  bool confirmed = true,
}) => FoodEstimate(
  meal: FoodLog.name(at),
  label: label,
  kcalLow: low,
  kcalHigh: high,
  confirmed: confirmed,
);

FoodEstimate _scan(Stamp at, String barcode, int kcal, double servings) =>
    FoodEstimate(
      meal: FoodLog.scanName(at),
      label: 'Greek yogurt',
      kcalLow: kcal,
      kcalHigh: kcal,
      confirmed: true,
      barcode: barcode,
      brand: 'Hillside Dairy',
      servings: servings,
    );

/// A week of breakfasts: oatmeal five times, eggs twice, one granola.
final _week = [
  for (var d = 1; d <= 5; d++) _photo(_at(d, 8, d), 'Oatmeal', 300, 420),
  _photo(_at(6, 7, 50), 'Eggs', 200, 300),
  _photo(_at(7, 9, 10), 'eggs ', 220, 320),
  _photo(_at(3, 10, 30), 'Granola', 350, 520),
  _photo(_at(2, 12, 30), 'Chicken salad', 450, 620),
];

void main() {
  group('usualFoods', () {
    test('no meals, none usual', () {
      expect(usualFoods(const [], MealGroup.breakfast), isEmpty);
    });

    test('one meal is not yet usual', () {
      expect(
        usualFoods([
          _photo(_at(1, 8, 0), 'Oatmeal', 300, 420),
        ], MealGroup.breakfast),
        isEmpty,
      );
    });

    test('a week ranks by count, the label case and spaces aside, in the '
        "meal's part of the day only", () {
      final usual = usualFoods(_week, MealGroup.breakfast);
      expect(
        [for (final u in usual) (u.last.label, u.times)],
        [('Oatmeal', 5), ('Eggs', 2)],
      );
      expect(usual.last.last.kcalLow, 200);
      expect(usualFoods(_week, MealGroup.lunch), isEmpty);
    });

    test('a tie goes to the newest, a blank name and unconfirmed guesses '
        'never count', () {
      final usual = usualFoods([
        _photo(_at(9, 19, 0), 'Salmon', 600, 800),
        _photo(_at(8, 19, 0), 'Salmon', 600, 800),
        _photo(_at(3, 18, 0), 'Pasta', 700, 900),
        _photo(_at(2, 18, 30), 'Pasta', 650, 850),
        for (var d = 1; d <= 4; d++) _photo(_at(d, 20, 0), 'Meal', 500, 700),
        for (var d = 1; d <= 4; d++)
          _photo(_at(d, 21, 0), 'Pizza', 800, 1000, confirmed: false),
      ], MealGroup.dinner);
      expect([for (final u in usual) u.last.label], ['Pasta', 'Salmon']);
      expect(usual.first.last.kcalLow, 650);
    });

    test('a scanned food counts at its own time, and again() names the '
        'photo with last time\'s calories', () {
      final usual = usualFoods([
        _scan(_at(1, 10, 15), '0001', 225, 1.5),
        _scan(_at(2, 10, 20), '0001', 225, 1.5),
      ], MealGroup.breakfast);
      expect(usual.single.times, 2);
      final e = again(usual.single, 'x.jpg');
      expect(
        (e.meal, e.label, e.kcalLow, e.kcalHigh, e.confirmed),
        ('x.jpg', 'Greek yogurt', 225, 225, true),
      );
      expect(e.barcode, isNull);
    });
  });

  group('usualKcal', () {
    test('no meals, or four, keep the fixed start', () {
      expect(usualKcal(const [], MealGroup.lunch), isNull);
      expect(
        usualKcal([
          for (var d = 1; d <= 4; d++) _photo(_at(d, 12, 0), 'Soup', 300, 400),
        ], MealGroup.lunch),
        isNull,
      );
    });

    test('five meals start at their middle low and high', () {
      expect(
        usualKcal([
          for (final (d, low, high) in [
            (1, 300, 400),
            (2, 500, 700),
            (3, 450, 600),
            (4, 900, 1200),
            (5, 400, 650),
          ])
            _photo(_at(d, 12, 0), 'Lunch $d', low, high),
          _photo(_at(1, 8, 0), 'Toast', 100, 200),
          _scan(_at(1, 13, 0), '0001', 2000, 10),
        ], MealGroup.lunch),
        KcalRange(450, 650),
      );
    });

    test('an even count takes the mean of the two middles, and the range '
        'stays a range', () {
      expect(
        usualKcal([
          for (final (d, low, high) in [
            (1, 0, 1),
            (2, 0, 1),
            (3, 0, 1),
            (4, 1, 2),
            (5, 1, 2),
            (6, 1, 2),
          ])
            _photo(_at(d, 19, 0), 'Snack', low, high),
        ], MealGroup.dinner),
        KcalRange(0, 1),
      );
    });
  });

  group('barcode memory', () {
    test('scansOf lists the product\'s scans oldest first, others aside', () {
      final all = [
        _scan(_at(1, 10, 0), '0001', 300, 2),
        _scan(_at(3, 10, 0), '0001', 150, 1),
        _scan(_at(2, 10, 0), '0002', 90, 1),
      ];
      expect([for (final e in scansOf(all, '0001')) e.servings], [1, 2]);
      expect(scansOf(all, '9999'), isEmpty);
    });

    test('productOf gives back last time\'s calories at last time\'s '
        'servings, for every serving count and calorie up to 1000', () {
      for (var kcal = 0; kcal <= 1000; kcal++) {
        for (var half = 1; half <= 40; half++) {
          final servings = half / 2;
          final logged = (kcal * servings).round();
          final p = productOf(_scan(_at(1, 10, 0), '0001', logged, servings));
          expect(
            (p.kcal * servings).round(),
            logged,
            reason: '$kcal kcal x $servings',
          );
        }
      }
    });
  });

  group('usualMealMinutes', () {
    test('no meals, or two, is no usual time', () {
      expect(usualMealMinutes(const [], MealGroup.lunch, _today), isNull);
      expect(
        usualMealMinutes(
          [_at(1, 12, 0), _at(2, 12, 30)],
          MealGroup.lunch,
          _today,
        ),
        isNull,
      );
    });

    test('irregular days take the middle time in the part of the day, '
        'over three weeks only', () {
      final meals = [
        _at(1, 12, 10),
        _at(2, 13, 40),
        _at(4, 11, 5),
        _at(9, 12, 30),
        _at(30, 11, 0),
        _at(31, 11, 0),
        _at(1, 8, 0),
      ];
      expect(usualMealMinutes(meals, MealGroup.lunch, _today), 12 * 60 + 20);
    });

    test('a dinner after midnight sits after 23:00, not before breakfast', () {
      final meals = [_at(1, 23, 0), _at(2, 23, 30), _at(3, 0, 30)];
      expect(usualMealMinutes(meals, MealGroup.dinner, _today), 23 * 60 + 30);
    });
  });

  test('mealTimes takes the photos and every confirmed food, each once', () {
    final photo = _at(1, 8, 0);
    final scan = _at(1, 10, 0);
    expect(
      mealTimes(
        [
          _photo(photo, 'Oatmeal', 300, 420),
          _photo(_at(1, 9, 0), 'Toast', 100, 200, confirmed: false),
          _scan(scan, '0001', 150, 1),
        ],
        [photo, _at(2, 12, 0)],
      ),
      [photo, _at(2, 12, 0), scan],
    );
  });
}
