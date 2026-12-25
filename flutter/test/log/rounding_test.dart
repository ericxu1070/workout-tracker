import 'package:repsilon/cardio/cardio_math.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/engine/strength.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';

import '../log/digest.dart';

import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/exact.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/week.dart';
import 'package:repsilon/strength_ui/rated.dart';
import 'package:flutter_test/flutter_test.dart';

const _day = Day(2026, 11, 2);

int _half(int top, int bottom) => (2 * top + bottom) ~/ (2 * bottom);

String _tenthsOf(int tenths) => '${tenths ~/ 10}.${tenths % 10}';

String _weighIn(int seq, Day d, int tenths) {
  final at = '${d}T07:05:00-08:00';
  return '{"v":2,"seq":$seq,"ts":"$at","type":"body_weight",'
      '"entry_id":"w$seq","at":"$at","weight":${_tenthsOf(tenths)}}';
}

AppState _weighIns(List<int> tenths) =>
    _weighInsOn({for (final (i, t) in tenths.indexed) _day.plusDays(i): t});

AppState _weighInsOn(Map<Day, int> tenths) => AppState.fold([
  for (final (i, MapEntry(key: d, value: t)) in tenths.entries.indexed)
    ?LogCodec.decode(_weighIn(i + 1, d, t)),
]);

int _kcal(String nutriments) => switch (OpenFoodFacts.parse(
  '{"status":1,"product":{"product_name":"Bar","nutriments":{$nutriments}}}',
  '12345678',
)) {
  Found(:final product) => product.kcal,
  final other => throw StateError('$other'),
};

final _factors = {
  for (final MapEntry(:key, :value) in defaultBodyweightFactors.entries)
    if (const Builtins().factor(key) == value) (value * 100).round(): key,
};

List<String> _pushUps(double bodyweightLb, double addedLb, int reps) {
  const at = '2030-03-08T18';
  return [
    '{"v":2,"seq":1,"ts":"$at:00:00-08:00","type":"session_start",'
        '"session_id":"s1","program":"gzclp","day":"A2","mode":"open"}',
    '{"v":2,"seq":2,"ts":"$at:05:00-08:00","type":"set","session_id":"s1",'
        '"exercise":"push_up","tier":"t3","stage":"3x15+","set_index":0,'
        '"target_reps":$reps,"actual_reps":$reps,"target_weight":0,'
        '"weight":0,"amrap":true,"added_lb":$addedLb,'
        '"bodyweight_lb":$bodyweightLb}',
    '{"v":2,"seq":3,"ts":"$at:20:00-08:00","type":"session_end",'
        '"session_id":"s1","program":"gzclp","day":"A2",'
        '"started_at":"$at:00:00-08:00","duration_sec":1200}',
  ];
}

void main() {
  group('the 7-day average to tenths', () {
    test('180.1 and 180.2 show 180.2, their exact mean rounded half up', () {
      final avg = sevenDayAverage(
        DayValues({_day: 180.1, _day.plusDays(1): 180.2}),
      );
      expect(tenths(avg.values.last), '180.2');
    });

    test('every two- and three-day mean from 50.0 to 400.0 lb', () {
      for (var a = 500; a <= 4000; a++) {
        for (var d = 0; d <= 9; d++) {
          final two = sevenDayAverage(
            DayValues({_day: a / 10, _day.plusDays(1): (a + d) / 10}),
          );
          expect(tenths(two.values.last), _tenthsOf(_half(2 * a + d, 2)));
          final three = sevenDayAverage(
            DayValues({
              _day: a / 10,
              _day.plusDays(1): (a + d) / 10,
              _day.plusDays(2): (a + 2 * d) / 10,
            }),
          );
          expect(tenths(three.values.last), _tenthsOf(_half(3 * a + 3 * d, 3)));
        }
      }
    });
  });

  group('kJ to kcal', () {
    test('31.38 kJ is 8 kcal, the exact 7.5 rounded half up', () {
      expect(_kcal('"energy-kj_serving":31.38'), 8);
    });

    test('every kJ count in hundredths to 400.00', () {
      for (var h = 0; h <= 40000; h++) {
        final kj = '${h ~/ 100}.${'${h % 100}'.padLeft(2, '0')}';
        expect(_kcal('"energy-kj_100g":$kj'), _half(h * 10, 4184), reason: kj);
      }
    });
  });

  group('Epley on a bodyweight load', () {
    test('0.5 x 85 lb for 12 is 60, the exact 59.5 rounded half up', () {
      expect(epley(0.5 * 85, 12), 60);
      final load = effectiveLoad(
        const Builtins(),
        'ab_wheel_rollout',
        0,
        null,
        85.0,
      )!;
      expect(epley(load, 12), 60);
    });

    test('every factor, body weight 50.0 to 400.0 lb and 1 to 12 reps', () {
      for (final MapEntry(key: f, value: id) in _factors.entries) {
        for (var t = 500; t <= 4000; t++) {
          final load = effectiveLoad(const Builtins(), id, 0, null, t / 10)!;
          for (var r = 1; r <= 12; r++) {
            final want = r == 1
                ? _half(f * t, 1000)
                : _half(f * t * (30 + r), 30000);
            expect(epley(load, r), want, reason: '$id $t $r');
          }
        }
      }
    });
  });

  group('the weight field from a best set', () {
    test('e1rm 70 for 5 at factor 0.5 and 85 lb gives 20, not 15', () {
      expect(
        weightFieldFor(
          const Builtins(),
          'ab_wheel_rollout',
          epleyLoad(70, 5),
          85.0,
        ),
        20,
      );
    });

    test('every factor and e1rm to 300 at 2 to 12 reps, 85.0 to 86.0 lb', () {
      for (final MapEntry(key: f, value: id) in _factors.entries) {
        for (var t = 850; t <= 860; t++) {
          for (var e = 1; e <= 300; e++) {
            for (var r = 2; r <= 12; r++) {
              final rest = 30000 * e - f * t * (30 + r);
              final w = 5 * _floorHalf(rest, 5000 * (30 + r));
              expect(
                weightFieldFor(const Builtins(), id, epleyLoad(e, r), t / 10),
                w < 0 ? 0 : w,
                reason: '$id $t $e $r',
              );
            }
          }
        }
      }
    });
  });

  group('the suggested load', () {
    test('63.25 for 1 at 2 in reserve suggests 60, not 55', () {
      expect(suggestLoad(63.25, 1, 2.0), 60);
      expect(suggestLoad(68.75, 1, 2.0), 65);
      expect(suggestLoad(101.75, 1, 2.0), 95);
      expect(suggestLoad(112.75, 1, 2.0), 105);
    });

    test(
      'every e1rm in quarters to 500 at 1 to 12 reps, 2 and 3 in reserve',
      () {
        for (var q = 1; q <= 2000; q++) {
          for (var reps = 1; reps <= 12; reps++) {
            for (final rir in [2, 3]) {
              expect(
                suggestLoad(q / 4, reps, rir.toDouble()),
                5 * _half(30 * q, 20 * (30 + reps + rir)),
              );
            }
          }
        }
      },
    );
  });

  group("a peer's body weight in lb", () {
    test('an 84.5 lb average is men at 85 lb', () {
      final peer = _weighIns([845]).peer(false, null, _day)!;
      expect(describe(peer), 'men at 85 lb, ages 24 to 34');
      expect(describePeer(peer), 'men at 85 lb, ages 24 to 34');
    });

    test('180.1 and 180.2 compare at 180.2 lb to a tenth', () {
      expect(
        tenths(_weighIns([1801, 1802]).peer(false, null, _day)!.bodyLb),
        '180.2',
      );
    });

    test('every one-day average from 50.0 to 1000.0 lb', () {
      for (var t = 500; t <= 10000; t++) {
        final peer = _weighIns([t]).peer(false, null, _day)!;
        expect(
          describe(peer),
          'men at ${_half(t, 10)} lb, ages 24 to 34',
          reason: '$t',
        );
      }
    });
  });

  group('the sites the sweep found', () {
    test("a week's body weight is its weigh-ins' exact mean", () {
      final week = _weighIns([1801, 1802]).week(_day);
      expect(tenths(week.bodyWeight!), '180.2');
    });

    test('the change on the week before is the exact difference', () {
      final week = _weighInsOn({
        _day.minusDays(7): 1800,
        _day: 1801,
        _day.plusDays(1): 1802,
      }).week(_day);
      expect(
        signedTenths(exactMinus(week.bodyWeight!, week.prevBodyWeight!)),
        '+0.2',
      );
    });

    test('the 7-day average since the first day is the exact difference', () {
      final avg = sevenDayAverage(
        DayValues({_day: 150.0, _day.plusDays(1): 149.1}),
      );
      expect(tenths(-exactMinus(avg.values.last, avg.values.first)), '0.5');
    });

    test("a ratio's change since the first is the exact difference", () {
      final at = Stamp(_day, 0, 0);
      expect(
        javaFixed(
          ratioChange(Ratio(at, 150, 160.0, 0), Ratio(at, 162, 160.0, 0)),
          2,
        ),
        '0.08',
      );
    });

    test('20,955 m in 2:05:00 is 6.25 mph, shown 6.3', () {
      expect(cardioPace('cycling', DistanceUnit.mi, 20955, 7500), '6.3 mph');
    });
  });

  group('the fold', () {
    test('82.5 lb of push-ups for 12 is a record of 116, 115.5 up', () {
      expect(
        digest(_pushUps(125.0, 2.5, 12), Day(2030, 3, 15)),
        contains(' e1rm=116 '),
      );
    });

    test("an estimate keeps Kotlin's double sum, so no history changes", () {
      final sum = 0.64 * 100.5 + 10.0;
      expect(sum, isNot(74.32));
      final state = AppState.fold([
        for (final l in _pushUps(100.5, 10.0, 10)) ?LogCodec.decode(l),
      ]);
      expect(
        state.strength.estimates['push_up'],
        e1rm(sum, 10, rirForSet(null, true)),
      );
    });
  });
}

int _floorHalf(int top, int bottom) {
  final twice = 2 * top + bottom;
  final d = 2 * bottom;
  return twice >= 0 ? twice ~/ d : -((-twice + d - 1) ~/ d);
}
