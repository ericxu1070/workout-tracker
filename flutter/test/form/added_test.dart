import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/descriptions.dart';
import 'package:repsilon/form/elbows.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/muscles.dart';

import 'cases.dart';

void main() {
  setUpAll(loadBodies);

  test('each added move has muscles, words, its own figure and its side', () {
    for (final m in Catalog.added) {
      expect(Muscles.catalog[m.id], isNotNull, reason: m.id);
      expect(Descriptions.of(m.id), isNotNull, reason: m.id);
      expect(Motions.known(m.id), isTrue, reason: m.id);
      expect(Motions.of(m.id).side != 0, m.oneSided, reason: m.id);
    }
  });

  test('each move without equipment has its load declared', () {
    expect([
      for (final m in Catalog.all)
        if (m.equipment == null && defaultBodyweightFactor(m.id) == null) m.id,
    ], isEmpty);
  });

  for (final body in Figure.bodies) {
    test('on the $body body each added move reaches what it holds, stays '
        'above the floor and bends its arms within range', () {
      withBody(body, () {
        final p = Poser();
        final bad = <String>{};
        for (final m in Catalog.added) {
          final motion = Motions.of(m.id);
          for (var i = 0; i <= 12; i++) {
            motion.pose(p, i / 12);
            if (p.strain > 0.01) bad.add('${m.id} reaches');
            if (p.lowest() < -0.015) bad.add('${m.id} sinks');
            if (sides.any((s) => p.past(s) > 5.0)) bad.add('${m.id} arms');
          }
        }
        expect(bad, isEmpty);
      });
    });
  }
}
