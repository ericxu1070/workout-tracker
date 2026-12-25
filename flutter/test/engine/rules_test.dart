import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

AppState _fold(AppState s, List<Event> events) => events.fold(
  s,
  (s, e) => s.apply(Entry(0, Stamp(Day(2030, 1, 1), 0, 0), e)),
);

var _day = 0;

/// One workout of [s]'s next day, each exercise's sets at [reps] of it, or
/// its target.
AppState _workout(AppState s, [List<int>? Function(Exercise)? reps]) {
  final now = Stamp(Day(2030, 1, 1).plusDays(_day++), 9, 0);
  s = _fold(s, Commands.start(s, now));
  expect(s.active, isNotNull);
  for (final ex in s.exercisesOf(s.active!.day)) {
    final done = reps?.call(ex) ?? List.filled(ex.scheme.sets, ex.scheme.reps);
    for (final (i, r) in done.indexed) {
      s = _fold(s, Commands.logSet(s, ex, i + 1, r, ex.weight!, now, {}));
    }
  }
  return _fold(s, Commands.end(s, now.plusSeconds(3600), null));
}

Exercise _ex(AppState s, String day, String id, [Tier tier = Tier.custom]) => s
    .exercisesOf(s.program.day(day)!)
    .firstWhere((e) => e.id == id && e.tier == tier);

void main() {
  group('Basic beginner routine (thefitness.wiki)', () {
    test('adds 5 lb a workout, 10 on a lower lift whose last set passed '
        '10 reps, 5 on an upper one, and takes 10% off under 15 reps', () {
      int? next(int w, List<int?> reps, {bool lower = false}) => Linear.advance(
        w,
        reps,
        sets: 3,
        target: 5,
        lb: 5,
        more: lower ? 10 : 5,
      )?.$2;
      expect(next(45, [5, 5, 5], lower: true), 50);
      expect(next(50, [5, 5, 12], lower: true), 60);
      expect(next(60, [5, 4, 4], lower: true), 55);
      expect(next(45, [5, 5, 11]), 50);
      expect(next(45, [5, null, null]), isNull);
      expect(next(45, [null, null, null]), isNull);
      expect(next(45, [8, 5, 2]), 50);
      expect(next(0, [5, 5, 5]), 5);
    });

    test('runs A and B in turn, each lift moving on by its own sets', () {
      _day = 0;
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'bbr'));
      s = _fold(s, Commands.startProgram(s, const {}));
      expect(s.workoutsAWeek, 3);
      expect(_ex(s, 'a', 'squat').weight, 45);
      expect(_ex(s, 'a', 'squat').scheme.label, '3x5+');
      expect(_ex(s, 'b', 'deadlift').weight, 95);
      s = _workout(s);
      expect(_ex(s, 'a', 'squat').weight, 50);
      expect(_ex(s, 'a', 'bench').weight, 50);
      expect(s.nextDay.id, 'b');
      s = _workout(s, (ex) => ex.id == 'deadlift' ? [5, 5, 12] : null);
      expect(_ex(s, 'b', 'deadlift').weight, 105);
      expect(_ex(s, 'b', 'ohp').weight, 50);
      s = _workout(s, (ex) => ex.id == 'squat' ? [5, 4, 4] : null);
      expect(_ex(s, 'a', 'squat').weight, 45);
    });
  });

  group('5/3/1 (thefitness.wiki 5/3/1 Primer)', () {
    test('a training max is 90% of the one-rep max a 5RM estimates, and '
        'each week works at its share of it', () {
      expect(Wendler.fromFiveRm(200), 210);
      expect(
        [
          for (final p in [85, 90, 95, 65, 70, 75, 50]) Wendler.share(210, p),
        ],
        [180, 190, 200, 135, 145, 160, 105],
      );
      expect(Wendler.fromShare(180, 85), 210);
    });

    test('three weeks of 5s, 3s and 5/3/1, then the training max goes up '
        '10 lb on a lower lift and 5 on an upper one', () {
      _day = 0;
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'wendler'));
      s = _fold(
        s,
        Commands.startProgram(s, const {Lift.squat: 200, Lift.ohp: 100}),
      );
      expect(s.custom[('squat', Wendler.key)], const CycleState(210));
      final weeks = <(String, int?, String, int?)>[];
      for (var w = 0; w < 3; w++) {
        final sq = _ex(s, 'squat', 'squat');
        final fsl = _ex(s, 'squat', 'squat', Tier.cycle);
        weeks.add((sq.scheme.label, sq.weight, fsl.scheme.label, fsl.weight));
        for (var d = 0; d < 4; d++) {
          s = _workout(s);
        }
      }
      expect(weeks, [
        ('1x5+', 180, '5x5', 135),
        ('1x3+', 190, '5x5', 145),
        ('1x1+', 200, '5x5', 160),
      ]);
      expect(s.custom[('squat', Wendler.key)], const CycleState(220));
      expect(s.custom[('ohp', Wendler.key)], const CycleState(110));
      expect(_ex(s, 'squat', 'squat').weight, Wendler.share(220, 85));
    });

    test('a top set of no reps keeps the training max for the next cycle', () {
      _day = 0;
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'wendler'));
      s = _fold(s, Commands.startProgram(s, const {Lift.squat: 200}));
      for (var i = 0; i < 12; i++) {
        s = _workout(
          s,
          (ex) => ex.id == 'squat' && ex.week == 2 && ex.plan is MaxPlan
              ? (ex.plan! as MaxPlan).top
                    ? [0]
                    : null
              : null,
        );
      }
      expect(s.custom[('squat', Wendler.key)], const CycleState(210));
    });

    test('Boring But Big shares the training max and works at 50% of it', () {
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'wendler'));
      s = _fold(s, Commands.startProgram(s, const {Lift.bench: 150}));
      s = _fold(s, Commands.chooseLight(s, 'wendler_bbb'));
      final bbb = _ex(s, 'bench', 'bench', Tier.cycle);
      expect(bbb.scheme.label, '5x10');
      expect(bbb.weight, Wendler.share(Wendler.fromFiveRm(150), 50));
    });

    test('a weight changed by hand moves the training max it is a share '
        'of', () {
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'wendler'));
      s = _fold(s, Commands.startProgram(s, const {Lift.squat: 200}));
      s = _fold(s, Commands.editWeight(s, _ex(s, 'squat', 'squat'), 200));
      expect(s.custom[('squat', Wendler.key)]!.base, 235);
    });

    test('with no 5RM a lift starts light, or from its latest set of 5', () {
      var s = _fold(AppState(), Commands.chooseProgram(AppState(), 'wendler'));
      s = _fold(s, Commands.startProgram(s, const {}));
      expect(_ex(s, 'squat', 'squat').weight, 45);
      expect(s.custom[('squat', Wendler.key)]!.base, 55);
      for (final day in s.program.days) {
        for (final ex in s.exercisesOf(day).where((e) => e.plan is MaxPlan)) {
          expect(ex.weight, greaterThanOrEqualTo(Wendler.bar), reason: ex.id);
        }
      }
      _day = 0;
      var g = _fold(AppState(), Commands.startProgram(AppState(), const {}));
      g = _workout(g, (ex) => ex.id == 'squat' ? [5, 5, 5, 5, 8] : null);
      final guess = Commands.fiveRmGuess(g, _ex(g, 'A1', 'squat', Tier.t1));
      expect(guess, greaterThan(45));
      g = _fold(g, Commands.chooseLight(g, 'wendler'));
      expect(g.custom[('squat', Wendler.key)]!.base, Wendler.fromFiveRm(guess));
    });
  });

  test('every preset lift and assistance exercise is in the catalog', () {
    final ids = {for (final m in Catalog.all) m.id};
    for (final p in Programs.all) {
      for (final d in p.days) {
        for (final s in d.slots) {
          expect(ids, contains(s.ex), reason: '${p.id} ${d.id}');
        }
      }
    }
  });
}
