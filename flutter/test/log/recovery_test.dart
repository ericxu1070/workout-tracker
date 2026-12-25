import 'dart:math' as math;

import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/recovery.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

Stamp at(int day, int hour, {int offset = 0}) =>
    Stamp(Day(2030, 3, day), hour * 3600, offset);

Hit hit(Stamp at, Muscle m, [double load = 1]) =>
    (at: at, muscle: m, load: load);

SetLogged set(
  String exercise, {
  int reps = 5,
  int setIndex = 0,
  int? sets,
  String id = 's',
  bool amrap = false,
  double? rpe,
}) => SetLogged(
  sessionId: id,
  exercise: exercise,
  tier: 'T1',
  stage: '5x3',
  setIndex: setIndex,
  targetReps: 5,
  actualReps: reps,
  targetWeight: 100,
  weight: 100,
  amrap: amrap,
  rpe: rpe,
  sets: sets,
);

void main() {
  final program = Programs.all.first;
  final day = program.days.first;
  final now = at(15, 12);

  group('fatigue', () {
    test('a set exactly now counts in full', () {
      expect(fatigue([hit(now, Muscle.quads)], now)[Muscle.quads], 1.0);
    });

    test('decays to 1/e after one time constant and 1/e^3 after three', () {
      final quads = [hit(now.plusSeconds(-24 * 3600), Muscle.quads)];
      final calves = [hit(now.plusSeconds(-3 * 18 * 3600), Muscle.calves)];
      expect(fatigue(quads, now)[Muscle.quads], closeTo(math.exp(-1), 1e-12));
      expect(fatigue(calves, now)[Muscle.calves], closeTo(math.exp(-3), 1e-12));
    });

    test('big muscles recover over 24 h, small ones over 18 h', () {
      expect(hoursOf(Muscle.quads), 24);
      expect(hoursOf(Muscle.chest), 24);
      expect(hoursOf(Muscle.biceps), 18);
      expect(hoursOf(Muscle.calves), 18);
    });

    test('a secondary hit is half a primary one', () {
      final state = AppState(
        sessions: [
          SessionRecord(
            'w',
            program,
            day,
            now,
            600,
            [set('bench')],
            setTimes: [now],
          ),
        ],
      );
      final f = fatigue(state.hits(), now);
      expect(f[Muscle.chest], 1.0);
      expect(f[Muscle.triceps], 0.5);
      expect(f[Muscle.shoulders], 0.5);
    });

    test('an empty log has no fatigue', () {
      expect(fatigue(AppState().hits(), now), isEmpty);
    });

    test('a set after now counts for nothing yet', () {
      final f = fatigue([hit(now.plusSeconds(60), Muscle.quads)], now);
      expect(f[Muscle.quads], isNull);
    });

    test('elapsed time is absolute across a DST change', () {
      final before = Stamp(Day(2030, 3, 9), 22 * 3600, -8 * 3600);
      final after = Stamp(Day(2030, 3, 10), 23 * 3600, -7 * 3600);
      expect(Stamp.secondsBetween(before, after), 24 * 3600);
      expect(
        fatigue([hit(before, Muscle.calves)], after)[Muscle.calves],
        closeTo(math.exp(-24 / 18), 1e-12),
      );
    });
  });

  group('recovered', () {
    test('runs from 100% at no fatigue to 0% at full fatigue and past it', () {
      expect(recovered(0), 1.0);
      expect(recovered(4), 0.5);
      expect(recovered(fullFatigue), 0.0);
      expect(recovered(20), 0.0);
    });

    test('back in the hours until 90% recovered', () {
      expect(hoursUntilBack(Muscle.quads, 0.8), 0);
      expect(hoursUntilBack(Muscle.quads, 1.6), 17);
      expect(hoursUntilBack(Muscle.calves, 8), 42);
    });
  });

  group('failure', () {
    double quads(List<SetLogged> sets) => fatigue(
      AppState(sessions: [SessionRecord('w', program, day, now, 600, sets)])
          .hits(),
      now,
    )[Muscle.quads]!;

    test('Refalo 2023: a set to failure weighs 3 sets, its velocity loss '
        '(0.15 m/s) over that of sets left at 3 reps in reserve (0.05)', () {
      expect(failureFactor, closeTo(0.15 / 0.05, 1e-9));
      expect(quads([set('squat', amrap: true)]), 3.0);
      expect(quads([set('squat', rpe: 10)]), 3.0);
      expect(quads([set('squat', reps: 4)]), 3.0);
      expect(quads([set('squat', amrap: true, rpe: 8)]), 1.0);
      expect(quads([set('squat', rpe: 8)]), 1.0);
    });

    test('a top-sets line has one set to failure, its top set', () {
      expect(quads([set('squat', sets: 3, rpe: 10)]), 5.0);
      expect(quads([set('squat', sets: 3)]), 3.0);
    });

    test('Moran-Navarro 2017: 3 sets to failure recover more slowly than '
        '6 sets of the same reps short of it', () {
      final failure = quads([
        for (var i = 1; i <= 3; i++)
          set('squat', setIndex: i, reps: 10, amrap: true),
      ]);
      final short = quads([
        for (var i = 1; i <= 6; i++) set('squat', setIndex: i, reps: 5),
      ]);
      expect((failure, short), (9.0, 6.0));
      expect(hoursUntilBack(Muscle.quads, failure), 59);
      expect(hoursUntilBack(Muscle.quads, short), 49);
    });
  });

  group('hits', () {
    test('each set is at its own time, and the open workout counts', () {
      final first = at(14, 18);
      final second = first.plusSeconds(300);
      final open = at(15, 9);
      final state = AppState(
        sessions: [
          SessionRecord(
            'w',
            program,
            day,
            first.plusSeconds(-60),
            900,
            [
              set('squat'),
              set('squat', setIndex: 1),
              set('squat', setIndex: 2, reps: 0),
            ],
            setTimes: [first, second],
          ),
        ],
        active: ActiveSession('a', program, day, open, {
          (exercise: 'calf_raise', tier: Tier.t3, setIndex: 0): LoggedSet(
            set('calf_raise', id: 'a'),
            open,
          ),
        }),
      );
      final quads = [
        for (final h in state.hits())
          if (h.muscle == Muscle.quads) h.at,
      ];
      expect(quads, [first, second]);
      expect(
        state.hits().where((h) => h.muscle == Muscle.calves).single.at,
        open,
      );
    });

    test('a top set counts each of its sets', () {
      final state = AppState(
        sessions: [
          SessionRecord('w', program, day, now, 0, [set('squat', sets: 3)]),
        ],
      );
      expect(fatigue(state.hits(), now)[Muscle.quads], 3.0);
    });
  });

  group('untrained', () {
    test('days since each muscle was last trained, null when never', () {
      final hits = [
        hit(at(6, 10), Muscle.calves),
        hit(at(12, 10), Muscle.quads),
        hit(at(10, 10), Muscle.quads),
      ];
      final days = daysSince(hits, Day(2030, 3, 15));
      expect(days[Muscle.calves], 9);
      expect(days[Muscle.quads], 3);
      expect(days[Muscle.chest], isNull);
      expect(days.length, Muscle.values.length);
    });

    test('a set later than today is not the last time trained', () {
      final hits = [
        hit(at(12, 10), Muscle.quads),
        hit(at(16, 10), Muscle.quads),
      ];
      expect(daysSince(hits, Day(2030, 3, 15))[Muscle.quads], 3);
    });

    test('days are counted by the local date across a DST change', () {
      final late = Stamp(Day(2030, 3, 9), 23 * 3600 + 1800, -8 * 3600);
      expect(daysSince([hit(late, Muscle.calves)], Day(2030, 3, 10)), {
        ...{for (final m in Muscle.values) m: null},
        Muscle.calves: 1,
      });
    });

    test('an empty log has no muscle trained', () {
      expect(daysSince(const [], Day(2030, 3, 15)).values, everyElement(null));
    });
  });
}
