import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/strength_ui/rated.dart';

import '../account/account_cases_test.dart' show fold;

void main() {
  final c = [
    for (final c in (jsonDecode(
      File('../oracle/cases/account_text.json').readAsStringSync(),
    ) as List).cast<Map<String, Object?>>())
      if ((c['in']! as Map)['kind'] == 'strength') c,
  ].single;
  final input = c['in']! as Map<String, Object?>;
  final out = c['out']! as Map<String, Object?>;
  final state = fold((input['log']! as List).cast<String>());

  test('ordinals', () {
    expect([for (var n = 0; n <= 125; n++) ordinal(n)], out['ordinal']);
  });

  test('peers described, with and without the screen space', () {
    final Peer last = (female: false, bodyKg: 100.5 * Norms.kgPerLb, age: 24.5);
    final peers = <Peer>[
      (female: false, bodyKg: 82.1, age: null),
      (female: true, bodyKg: 60.0, age: 34.0),
      (female: false, bodyKg: 81.9, age: 19.5),
      (female: true, bodyKg: 52.16, age: 61.49),
      last,
    ];
    expect([
      for (final p in peers) [describe(p), describe(p, '\u00a0')],
    ], out['describe']);
    expect(normsSource(), out['source']);
  });

  test('rated lifts and their standings', () {
    final rated = ratedLifts(state);
    expect([
      for (final MapEntry(key: l, value: r) in rated.entries)
        [l.id, r.lb, r.tested, r.what],
    ], out['rated']);
    final lifts = {for (final e in rated.entries) e.key: e.value.lb};
    final today = Day.parse(input['today']! as String);
    expect([
      for (final (f, y) in [(false, null), (true, 1992), (false, 2010)])
        if (state.peer(f, y, today) case final peer?)
          {
            'bodyKg': peer.bodyKg,
            'age': peer.age,
            'ranks': [
              for (final l in NormLift.lifts)
                if (lifts[l] case final lb?) standing(l, lb, peer).rank,
            ],
            'total': switch (overall(lifts, peer)) {
              final t? => [t.lb, t.rank],
              null => null,
            },
          }
        else
          null,
    ], out['peers']);
  });

  test('one and two places as Java formats them', () {
    for (final f in (out['fixed']! as List).cast<List<Object?>>()) {
      final v = (f[0]! as num).toDouble();
      expect([f[0], javaFixed(v, 1), ratioText(v)], f);
    }
  });
}
