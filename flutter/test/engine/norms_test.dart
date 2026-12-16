import 'dart:io';

import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/engine/strength_norms.dart';
import 'package:repsilon/log/standing.dart';
import 'package:test/test.dart';

import '../kotlin_app.dart';
import 'cases.dart';

const _tolerance = 1e-12;

NormLift _lift(Object? id) => NormLift.values.firstWhere((l) => l.id == id);

Peer _peer(Input i) => (
  female: i['female'] as bool,
  bodyKg: num_(i['bodyKg']),
  bodyLb: num_(i['bodyKg']) / Norms.kgPerLb,
  age: numOrNull(i['age']),
);

Map<String, Object?>? _standing(Standing? s) => s == null
    ? null
    : {
        'lift': s.lift.id,
        'lb': s.lb,
        'percentile': s.percentile,
        'rank': s.rank,
      };

void main() {
  test('strength_norms.dart is the table the Kotlin app ships', () {
    expect(
      strengthNorms,
      File(
        '$kotlinApp/src/main/resources/dev/gzclp/tracker/engine/strength-norms.txt',
      ).readAsStringSync(),
    );
  }, skip: withoutKotlin);

  replay('norms', _tolerance, (i) {
    final norm = Norms.of(i['female'] as bool, _lift(i['lift']));
    final peer = _peer(i);
    Object? tried(double Function() f) {
      try {
        return f();
      } on RangeError {
        return 'throws';
      }
    }

    return {
      'percentile': tried(() => norm.percentile(num_(i['liftKg']), peer)),
      'liftAt': tried(() => norm.liftAt(num_(i['p']), peer)),
      'density': tried(() => norm.density(num_(i['liftKg']), peer)),
    };
  });

  replay(
    'norms_meta',
    0,
    (_) => {
      'fromYear': Norms.fromYear,
      'toYear': Norms.toYear,
      'lifters': Norms.lifters,
      'standingDays': standingDays,
      'lifts': [
        for (final l in NormLift.values) {'id': l.id, 'label': l.label},
      ],
      'competition': [for (final l in NormLift.lifts) l.id],
      'of': {
        for (final id in ['squat', 'bench', 'deadlift', 'total', '', 'Squat'])
          id: NormLift.of(id)?.id,
      },
    },
  );

  replay(
    'standing',
    _tolerance,
    (i) => _standing(standing(_lift(i['lift']), i['lb'] as int, _peer(i))),
  );

  replay(
    'overall',
    _tolerance,
    (i) => _standing(
      overall(
        (i['lifts'] as Map<String, Object?>).map(
          (k, v) => MapEntry(_lift(k), v as int),
        ),
        _peer(i),
      ),
    ),
  );
}
