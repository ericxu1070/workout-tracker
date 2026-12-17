import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:test/test.dart';

import 'vectors.dart';

List<int?> _reps(Object? v) => (v! as List).cast<int?>();

List<Object?> _outcome(Outcome o) => switch (o) {
  Unchanged() => ['unchanged'],
  NeedsFiveRm() => ['five_rm'],
  Change(:final kind, :final to) => [
    kind.id,
    to.weight,
    to.stage,
    to.cycleStart,
  ],
};

void main() {
  final v = leanVectors('program');
  List<List<Object?>> cases(String name) =>
      (v[name]! as List).cast<List<Object?>>();

  test('GZCLP progress is the Lean model on every case', () {
    final all = cases('progress');
    expect(all.length, greaterThan(2000));
    for (final c in all) {
      final got = Progression.progress(
        Tier.of(c[0]! as String)!,
        LiftState(c[1]! as int, c[2]! as int, c[3]! as int),
        _reps(c[4]),
        c[5]! as int,
        c[6]! as int,
      );
      expect(_outcome(got), c[7], reason: '$c');
    }
  });

  test('a manual weight edit is the Lean model on every case', () {
    for (final c in cases('manualEdit')) {
      final r = Progression.manualEdit(
        LiftState(c[0]! as int, c[1]! as int, c[2]! as int),
        c[3]! as int,
      );
      expect([r.weight, r.stage, r.cycleStart], c.sublist(4), reason: '$c');
    }
  });

  test('the 3-week cycle advances as the Lean model on every case', () {
    for (final c in cases('advance')) {
      final sets = c[0]! as int;
      final weeks = [
        for (final r in (c[1]! as List).cast<int>()) Scheme(sets, r, false),
      ];
      final r = Cycle.advance(
        CycleState(c[2]! as int, c[3]! as int),
        _reps(c[4]),
        c[5]! as int,
        weeks,
      );
      expect(
        r == null ? null : [r.$1.id, r.$2.base, r.$2.week],
        c[6],
        reason: '$c',
      );
    }
  });

  test('cycle weights and their manual edits are the Lean model', () {
    for (final c in cases('cycleWeight')) {
      final s = CycleState(c[0]! as int, c[1]! as int);
      if (c.length == 4) {
        expect(Cycle.weight(s, c[2]! as int), c[3], reason: '$c');
      } else {
        final r = Cycle.manualEdit(s, c[3]! as int, c[2]! as int);
        expect([r.base, r.week], c.sublist(4), reason: '$c');
      }
    }
  });

  test('a built program\'s rules advance as the Lean model on every case', () {
    final all = cases('plan');
    expect(all.length, greaterThan(10000));
    for (final c in all) {
      final rule = (c[0]! as List).cast<Object>();
      final plan = switch (rule) {
        ['weight', final int weeks] => WeightPlan(weeks, 0),
        ['reps', final int top] => RepsPlan(top, 0),
        _ => const KeepPlan(),
      };
      final r = Plans.advance(
        plan,
        (weight: c[1]! as int, reps: c[2]! as int, week: 0),
        _reps(c[4]),
        sets: 3,
        bottom: c[3]! as int,
        week: c[5]! as int,
        delta: c[6]! as int,
        repStep: c[7]! as int,
      );
      expect(
        r == null ? null : [r.$1.id, r.$2.weight, r.$2.reps, r.$2.week],
        c[8],
        reason: '$c',
      );
    }
  });

  test('weeks start on Monday as in the Lean model', () {
    for (final c in cases('weekOf')) {
      expect(Plans.weekOf(c[0]! as int), c[1], reason: '$c');
    }
  });

  test('rest by reps is the Lean model from 0 to 60 reps', () {
    for (final c in cases('restSec')) {
      expect(Wave.restSec(c[0]! as int), c[1], reason: '$c');
    }
  });
}
