import 'package:repsilon/engine/mets.dart';
import 'package:repsilon/log/cardio_kcal.dart';

import 'cases.dart';

CardioKcalInput _session(Input i) => (
  activity: i['activity'] as String,
  distanceM: i['distanceM'] as int?,
  durationSec: i['durationSec'] as int,
  bodyLb: numOrNull(i['bodyLb']),
);

void main() {
  replay('mets', 0, (i) {
    final m = Mets.of(
      i['activity'] as String,
      i['distanceM'] as int?,
      i['durationSec'] as int,
    );
    return m == null
        ? null
        : {'code': m.code, 'value': m.value, 'fromMph': m.fromMph};
  });

  replay(
    'mets_kcal',
    0,
    (i) =>
        Mets.kcal(num_(i['met']), num_(i['bodyLb']), i['durationSec'] as int),
  );

  replay('cardio_kcal', 0, (i) => cardioKcal(_session(i)));

  replay(
    'kcal_text',
    0,
    (i) => kcalText([
      for (final s in (i['sessions'] as List<Object?>).cast<Input>())
        _session(s),
    ]),
  );
}
