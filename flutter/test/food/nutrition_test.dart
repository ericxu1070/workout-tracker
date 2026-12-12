import 'dart:io';

import 'package:repsilon/food/nutrition.dart';
import 'package:test/test.dart';

import '../engine/cases.dart';

void main() {
  final table = kcalTable(
    File('../app/src/main/assets/food/calories.json').readAsStringSync(),
  );

  replay('nutrition_range', 0, (i) {
    final k = kcalRange(i['label'] as String, table);
    return {'low': k.low, 'high': k.high, 'formatted': k.formatted};
  });

  replay('kcal_range', 0, (i) {
    try {
      return KcalRange(i['low'] as int, i['high'] as int).formatted;
    } on ArgumentError {
      return 'throws';
    }
  });

  test('a table that does not parse is empty, as Kotlin falls back', () {
    expect(kcalTable('{"Tea": [0, 10], "Pie": [500, 250]}'), isEmpty);
    expect(kcalTable('{"Tea": [0.0, 10]}'), isEmpty);
    expect(kcalTable('[]'), isEmpty);
    expect(kcalTable('{"Tea": ["0", 10, 99]}'), {'Tea': KcalRange(0, 10)});
  });
}
