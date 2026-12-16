import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/strength.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/engine/mets.dart';
import 'package:repsilon/strength_ui/rated.dart' show describe;
import 'package:repsilon/ui/theme.dart';

import 'vectors.dart';

final _v = leanVectors('rounding');

List<List<Object?>> _rows(String name) =>
    (_v[name]! as List).cast<List<Object?>>();

double _bits(Object? v) {
  final [m as int, e as int] = v! as List;
  return m * math.pow(2.0, e).toDouble();
}

String _exerciseWith(int hundredths) => defaultBodyweightFactors.entries
    .firstWhere((e) => (e.value * 100).round() == hundredths)
    .key;

double _bwLoad(int f, int b) =>
    effectiveLoad(const Builtins(), _exerciseWith(f), 0, null, b / 10)!;

int _kcal(String nutriments) {
  final body =
      '{"code":"1","status":1,"product":{"product_name":"X",$nutriments}}';
  return (OpenFoodFacts.parse(body, '1') as Found).product.kcal;
}

String _kj(int hundredths) =>
    '${hundredths ~/ 100}.${(hundredths % 100).toString().padLeft(2, '0')}';

const _w9r = {
  'epleyBodyweight': 3,
  'weightField': 4,
  'average': 1,
  'kjServing': 1,
  'kjGrams': 2,
  'peer': 1,
  'suggest': 3,
  'margin': 2,
  'parentRatio': 2,
  'peerTenths': 1,
};

void _exact(String name, Object? Function(List<Object?> row) dart, int exact) {
  test('$name: the code shows the exact result at every tie', () {
    for (final row in _rows(name)) {
      expect(dart(row), row[exact], reason: '$row');
    }
  }, skip: _w9r.containsKey(name) ? 'fixed by W9-R (ADR 77)' : false);
  if (_w9r[name] case final shown?) {
    test('$name: until W9-R, the code shows what Lean computes in doubles', () {
      for (final row in _rows(name)) {
        expect(dart(row), row[shown], reason: '$row');
      }
    });
  }
}

void main() {
  test('Lean rounds the factors the app uses', () {
    expect((_v['factors']! as List).toSet(), {
      for (final f in defaultBodyweightFactors.values) (f * 100).round(),
    });
  });

  test('every table holds cases', () {
    for (final name in _v.keys) {
      expect(_v[name]! as List, isNotEmpty, reason: name);
    }
  });

  _exact(
    'epleyWhole',
    (r) => epley((r[0]! as int).toDouble(), r[1]! as int),
    3,
  );
  _exact(
    'epleyBodyweight',
    (r) => epley(_bwLoad(r[0]! as int, r[1]! as int), r[2]! as int),
    4,
  );
  _exact('weightField', (r) {
    final [e as int, reps as int, f as int, b as int, ...] = r;
    return weightFieldFor(
      const Builtins(),
      _exerciseWith(f),
      epleyLoad(e, reps),
      b / 10,
    );
  }, 5);
  _exact('average', (r) {
    final bs = (r[0]! as List).cast<int>();
    return tenths(average([for (final b in bs) b / 10]));
  }, 2);
  _exact(
    'kjServing',
    (r) => _kcal('"nutriments":{"energy-kj_serving":${_kj(r[0]! as int)}}'),
    2,
  );
  _exact(
    'kjGrams',
    (r) => _kcal(
      '"serving_quantity":${(r[1]! as int) / 10},'
      '"nutriments":{"energy-kj_100g":${_kj(r[0]! as int)}}',
    ),
    3,
  );
  _exact('peer', (r) {
    final text = describe((
      female: false,
      bodyKg: _bits(r[0]) * Norms.kgPerLb,
      age: null,
    ));
    return int.parse(RegExp(r'at (\d+) lb').firstMatch(text)![1]!);
  }, 2);
  test('fiveRm: the code shows the exact result for every 5RM', () {
    for (final [f as int, _, _, t1 as int, t2 as int] in _rows('fiveRm')) {
      expect(
        (Progression.t1FromFiveRm(f), Progression.t2FromFiveRm(f)),
        (t1, t2),
        reason: '$f',
      );
    }
  });
  _exact('warmup', (r) => round5((r[0]! as int) * ((r[1]! as int) / 10)), 3);
  _exact(
    'water',
    (r) =>
        WaterLog.recommendedMl((r[0]! as int) / 10, r[1]! as int, r[2]! as int),
    4,
  );
  _exact('cardio', (r) {
    final k = Mets.kcal((r[0]! as int) / 10, (r[1]! as int) / 10, r[2]! as int);
    return mathRound(k / 10) * 10;
  }, 4);
  _exact(
    'perWeek',
    (r) => javaFixed((r[0]! as int) * 7.0 / (r[1]! as int), 1),
    3,
  );
  _exact(
    'ratio',
    (r) =>
        ratioText((r[0]! as int) / ((r[1]! as int) / 10)).replaceAll('×', ''),
    3,
  );
  _exact('typed', (r) {
    final n = r[0]! as int;
    return mathRound(
      double.parse('${n ~/ 100}.${(n % 100).toString().padLeft(2, '0')}') * 10,
    );
  }, 2);
  _exact(
    'alpha',
    (r) =>
        (withAlpha(Shades.black, (r[0]! as int) / 1000).toARGB32() >> 24) &
        0xff,
    2,
  );

  _exact(
    'suggest',
    (r) => suggestLoad(_bits(r[0]), r[1]! as int, (r[2]! as int).toDouble()),
    4,
  );
  _exact('margin', (r) => round5((r[0]! as int) * _bits(r[1])), 3);
  _exact(
    'parentRatio',
    (r) => round5((r[0]! as int) * ((r[1]! as int) / 100)),
    3,
  );
  _exact(
    'peerTenths',
    (r) => javaFixed(_bits(r[0]) * Norms.kgPerLb / Norms.kgPerLb, 1),
    2,
  );
}
