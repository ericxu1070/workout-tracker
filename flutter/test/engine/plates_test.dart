import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/engine/warmup.dart';

import 'cases.dart';

void main() {
  replay('plates', 0, (i) {
    final bar = i['bar'] as int?;
    final pairs = (i['pairs'] as Map<String, Object?>?)?.map(
      (k, v) => MapEntry(double.parse(k), v as int),
    );
    final p = bar == null ? Plates() : Plates(bar: bar, pairs: pairs);
    final round = p.round(i['target'] as int);
    final side = p.perSide(round);
    return {
      'round': round,
      'perSide': side,
      'labels': side?.map(Plates.label).toList(),
      'exact': p.perSide(i['target'] as int),
    };
  });

  replay(
    'warmup',
    0,
    (i) => [
      for (final (w, r) in warmupSets(i['work'] as int, bar: i['bar'] as int))
        [w, r],
    ],
  );
}
