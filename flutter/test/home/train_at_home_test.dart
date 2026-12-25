import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/recovery.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

final now = Stamp(Day(2030, 3, 15), 12 * 3600, 0);

Hit hit(int day, Muscle m, [double load = 1]) =>
    (at: Stamp(Day(2030, 3, day), 12 * 3600, 0), muscle: m, load: load);

/// [also], and one set yesterday for every other muscle but [never].
List<Hit> yesterdayAnd(List<Hit> also, {Set<Muscle> never = const {}}) => [
  for (final m in Muscle.values)
    if (!never.contains(m) && !also.any((h) => h.muscle == m)) hit(14, m),
  ...also,
];

List<Muscle> muscles(List<Hit> hits) => [
  for (final m in trainAtHome(const Builtins(), hits, now)) m.muscle,
];

void main() {
  group('ranking', () {
    test('a muscle recovered but trained within two days is left out', () {
      expect(
        muscles(
          yesterdayAnd([hit(5, Muscle.calves), hit(10, Muscle.obliques)]),
        ),
        [Muscle.calves, Muscle.obliques],
      );
    });

    test('a muscle untrained but not yet back is left out', () {
      final hits = yesterdayAnd([
        hit(10, Muscle.chest, 400),
        hit(11, Muscle.glutes),
        hit(12, Muscle.quads),
        hit(12, Muscle.abs),
      ]);
      final f = fatigue(hits, now)[Muscle.chest]!;
      expect(hoursUntilBack(Muscle.chest, f), greaterThan(0));
      expect(muscles(hits), [Muscle.glutes, Muscle.abs, Muscle.quads]);
    });

    test('ties go in the body map order', () {
      expect(
        muscles(
          yesterdayAnd([
            hit(10, Muscle.hamstrings),
            hit(10, Muscle.obliques),
            hit(10, Muscle.chest),
            hit(10, Muscle.calves),
          ]),
        ),
        [Muscle.chest, Muscle.obliques, Muscle.hamstrings],
      );
    });

    test('a muscle never trained comes first', () {
      expect(
        muscles(
          yesterdayAnd([hit(5, Muscle.obliques)], never: {Muscle.calves}),
        ),
        [Muscle.calves, Muscle.obliques],
      );
    });

    test('a muscle with no bodyweight move gives way to the next', () {
      expect(
        muscles(
          yesterdayAnd([
            hit(5, Muscle.rearDelts),
            hit(5, Muscle.biceps),
            hit(6, Muscle.traps),
            hit(8, Muscle.chest),
          ]),
        ),
        [Muscle.chest],
      );
    });

    test('none when every muscle was trained yesterday', () {
      expect(muscles(yesterdayAnd(const [])), isEmpty);
    });

    test('each row carries its move and suggestion', () {
      expect(
        trainAtHome(
          const Builtins(),
          yesterdayAnd([hit(5, Muscle.obliques)]),
          now,
        ),
        [(muscle: Muscle.obliques, id: 'side_plank', sets: 3, reps: 30)],
      );
    });
  });

  group('moves', () {
    const b = Builtins();

    test('every listed move works its muscle with no equipment', () {
      for (final MapEntry(key: m, value: moves) in homeMoves.entries) {
        for (final (id, sets, reps) in moves) {
          expect(b.targets(id)?.primary, contains(m), reason: id);
          expect(sets, inInclusiveRange(1, 10), reason: id);
          expect(reps, inInclusiveRange(1, 100), reason: id);
          if (id != homeGearException) {
            expect(b.gear(id), Equipment.bodyweight, reason: id);
          }
        }
        expect(homeMove(b, m)?.id, moves.first.$1, reason: m.label);
      }
    });

    test('the calf raise is the one move with equipment, logged without '
        'weight', () {
      expect(b.gear(homeGearException), isNot(Equipment.bodyweight));
      expect(homeMoves[Muscle.calves]!.first.$1, homeGearException);
    });

    test('each muscle starts on a different move', () {
      final first = [for (final l in homeMoves.values) l.first.$1];
      expect(first.toSet(), hasLength(first.length));
    });

    test('muscles with only bar or loaded moves have none', () {
      for (final m in [
        Muscle.rearDelts,
        Muscle.traps,
        Muscle.upperBack,
        Muscle.biceps,
        Muscle.forearms,
      ]) {
        expect(homeMove(b, m), isNull, reason: m.label);
      }
    });
  });
}
