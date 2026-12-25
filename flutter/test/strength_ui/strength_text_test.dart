import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/strength_ui/rated.dart';

import '../account/account_cases_test.dart' show fold;

void main() {
  List<Map<String, Object?>> strength(String name) => [
    for (final c in (jsonDecode(
      File('test/fixtures/cases/$name.json').readAsStringSync(),
    ) as List).cast<Map<String, Object?>>())
      if ((c['in']! as Map)['kind'] == 'strength') c,
  ];
  final kotlin = strength('account_text').single;
  final c = strength('account_text_changed').single;
  final input = c['in']! as Map<String, Object?>;
  final out = c['out']! as Map<String, Object?>;
  final state = fold((input['log']! as List).cast<String>());

  test('the changed case is the Kotlin case with the same input', () {
    expect(jsonEncode(c['in']), jsonEncode(kotlin['in']));
  });

  test('ordinals', () {
    expect([for (var n = 0; n <= 125; n++) ordinal(n)], out['ordinal']);
  });

  test('peers described, with and without the screen space', () {
    Peer kg(bool female, double kg, double? age) =>
        (female: female, bodyKg: kg, bodyLb: kg / Norms.kgPerLb, age: age);
    final peers = <Peer>[
      kg(false, 82.1, null),
      kg(true, 60.0, 34.0),
      kg(false, 81.9, 19.5),
      kg(true, 52.16, 61.49),
      (female: false, bodyKg: 100.5 * Norms.kgPerLb, bodyLb: 100.5, age: 24.5),
    ];
    expect([
      for (final p in peers) [describe(p), describe(p, '\u00a0')],
    ], out['describe']);
    expect(
      normsSource(),
      (out['source']! as String).replaceFirst(
        'heaviest single of the last 90 days',
        'heaviest single at RPE 10 or marked Max attempt in the last 90 days',
      ),
    );
  });

  test('rated lifts and their standings', () {
    final rated = ratedLifts(state);
    expect(
      [
        for (final MapEntry(key: l, value: r) in rated.entries)
          [l.id, r.lb, r.from == null],
      ],
      [
        for (final r in (out['rated']! as List).cast<List<Object?>>())
          r.sublist(0, 3),
      ],
    );
    expect(
      [for (final r in rated.values) r.what],
      [
        'Estimated 1RM 281 lb from 255 lb × 3',
        'Estimated 1RM 187 lb from 160 lb × 5',
      ],
    );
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
