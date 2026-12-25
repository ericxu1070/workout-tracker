import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/picks.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:flutter_test/flutter_test.dart';

final class Log {
  AppState state = AppState.fold(const []);
  Stamp clock = Stamp.parse('2026-11-02T08:00:00-08:00');
  var _seq = 0;

  void add(List<Event> events) {
    for (final e in events) {
      state = state.apply(Entry(++_seq, clock, e));
    }
  }

  void day() => clock = clock.plusSeconds(86400);

  /// The next workout, each slot in [swaps] swapped first and every set
  /// logged at 5 reps, ended an hour later.
  void workout([Map<String, String> swaps = const {}]) {
    day();
    add(Commands.lightDay(state, Plates()));
    add(Commands.start(state, clock));
    for (final ex in state.sessionExercises()) {
      if (swaps[ex.id] case final name?) add(Commands.swap(state, ex, name));
    }
    for (final ex in state.sessionExercises()) {
      for (var i = 1; i <= ex.scheme.sets; i++) {
        add(Commands.logSet(state, ex, i, 5, ex.weight ?? 45, clock, const {}));
      }
    }
    add(Commands.end(state, clock.plusSeconds(3600), null));
  }

  void quick(String name, int sets, int reps, int? weight) {
    day();
    add(Commands.quickLog(state, name, sets, reps, weight, clock));
  }
}

Log gzclp() => Log()
  ..add(
    Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, Programs.gzclp),
  );

CardioLogged ride(String id, String activity, Stamp at, int minutes) =>
    CardioLogged(
      entryId: id,
      activity: activity,
      name: activity,
      startedAt: at.format(),
      durationSec: minutes * 60,
    );

StretchLogged stretched(String id, String routine, Stamp at) =>
    StretchLogged(id: id, at: at.format(), routine: routine, durationSec: 300);

Exercise fresh(String id, [Tier tier = Tier.t2]) =>
    Exercise(id, id, tier, Schemes.of(tier).first, null);

void main() {
  group('pickedExercises', () {
    test('ranks by how often and how recently: three old logs beat one new '
        'one, and one new log beats one old one', () {
      final l = gzclp();
      for (var i = 0; i < 3; i++) {
        l.quick('Push-up', 1, 10, null);
      }
      l.quick('Lateral raise', 1, 12, 15);
      expect(pickedExercises(l.state), ['push_up', 'lateral_raise']);
      expect(timesLogged(l.state), {'push_up': 3, 'lateral_raise': 1});

      final m = gzclp()
        ..quick('Push-up', 1, 10, null)
        ..quick('Lateral raise', 1, 12, 15);
      expect(pickedExercises(m.state), ['lateral_raise', 'push_up']);
    });

    test('keeps the limit, and lists nothing with no log', () {
      final l = gzclp()..workout();
      expect(pickedExercises(l.state, 2), hasLength(2));
      expect(pickedExercises(gzclp().state), isEmpty);
    });
  });

  group('swapPicks', () {
    test('counts the finished workouts that ended with the slot swapped', () {
      final l = gzclp()..workout({'squat': 'Leg press'});
      for (var i = 0; i < 3; i++) {
        l.workout();
      }
      l.workout({'squat': 'Leg press'});
      final p = swapPicks(l.state, ('squat', Tier.t1));
      expect(p.swapped, {'leg_press': 2});
      expect(swappedFirst(p, 'leg_press'), (0, -2));
      expect(swappedFirst(p, 'hack_squat'), (1, 0));
      expect(oftenPicked(p, 'leg_press'), isTrue);
      expect(swapPicks(l.state, ('squat', Tier.t2)).swapped, isEmpty);
    });

    test('a swap taken back, a discarded workout and a deleted one count '
        'nothing', () {
      Log started() {
        final l = gzclp()..day();
        l.add(Commands.lightDay(l.state, Plates()));
        l.add(Commands.start(l.state, l.clock));
        final squat = l.state.sessionExercises().first;
        expect(squat.id, 'squat');
        l.add(Commands.swap(l.state, squat, 'Leg press'));
        return l;
      }

      final back = started();
      back.add(
        Commands.swap(back.state, back.state.sessionExercises().first, 'Squat'),
      );
      final squat = back.state.sessionExercises().first;
      back.add(
        Commands.logSet(back.state, squat, 1, 3, 190, back.clock, const {}),
      );
      back.add(Commands.end(back.state, back.clock.plusSeconds(600), null));
      expect(back.state.sessions, hasLength(1));

      final discarded = started();
      discarded.add(Commands.end(discarded.state, discarded.clock, null));
      expect(discarded.state.sessions, isEmpty);

      final deleted = gzclp()..workout({'squat': 'Leg press'});
      expect(swapPicks(deleted.state, ('squat', Tier.t1)).swapped, {
        'leg_press': 1,
      });
      deleted.add(
        Commands.delete(
          deleted.state,
          WorkoutDeletion(deleted.state.sessions.last.id),
        ),
      );

      for (final l in [back, discarded, deleted]) {
        expect(swapPicks(l.state, ('squat', Tier.t1)).swapped, isEmpty);
      }
    });

    test('a move logged often is one the user often picks; once swapped '
        'to is not yet often', () {
      final l = gzclp()..workout({'squat': 'Leg press'});
      final p = swapPicks(l.state, ('squat', Tier.t1));
      expect(oftenPicked(p, 'leg_press'), isFalse);
      for (var i = 0; i < 2; i++) {
        l.quick('Leg press', 1, 10, 200);
      }
      final q = swapPicks(l.state, ('squat', Tier.t1));
      expect(q.logged['leg_press'], oftenLogged);
      expect(oftenPicked(q, 'leg_press'), isTrue);
      expect(loggedFirst(q, 'leg_press'), (0, -oftenLogged));
      expect(loggedFirst(q, 'hack_squat'), (1, 0));
    });
  });

  group('quick log', () {
    test('the newest quick log and the sets of each exercise\'s last one', () {
      final l = gzclp();
      expect(lastQuickLog(l.state), isNull);
      l
        ..quick('Push-up', 3, 12, null)
        ..quick('Lateral raise', 2, 12, 15)
        ..workout();
      expect(lastQuickLog(l.state), 'lateral_raise');
      expect(lastQuickSets(l.state, 'push_up'), hasLength(3));
      expect(lastQuickSets(l.state, 'lateral_raise'), hasLength(2));
      expect(lastQuickSets(l.state, 'squat'), isEmpty);
    });
  });

  group('relatedWeight', () {
    Log benched(int weight, int reps) =>
        gzclp()..quick('Bench press', 3, reps, weight);

    test('a barbell lift with the same muscles starts from the bench\'s '
        'e1RM at its own reps', () {
      final l = benched(185, 5);
      final ex = fresh('incline_bench_press');
      final want = Plates().round(
        (epleyLoad(epley(185, 5).round(), ex.scheme.reps)).round(),
      );
      expect(relatedWeight(l.state, ex, Plates()), want);
      expect(want, lessThan(185));
      expect(Commands.nextWeight(l.state, ex, Plates()), want);
    });

    test('never heavier than the related lift\'s top weight', () {
      final l = benched(185, 10);
      final ex = fresh('incline_bench_press', Tier.t1);
      expect(ex.scheme.reps, lessThan(10));
      expect(relatedWeight(l.state, ex, Plates()), 185);
    });

    test('the lightest of several related lifts', () {
      final l = benched(185, 5)..quick('Incline bench press', 3, 5, 135);
      expect(
        relatedWeight(l.state, fresh('machine_chest_press'), Plates()),
        isNull,
      );
      final ex = fresh('close_grip_bench_press');
      expect(relatedWeight(l.state, ex, Plates()), isNull);
      final decline = fresh('decline_bench_press');
      expect(
        relatedWeight(l.state, decline, Plates()),
        Plates().round(epleyLoad(epley(135, 5), decline.scheme.reps).round()),
      );
      expect(
        relatedWeight(benched(185, 5).state, decline, Plates()),
        greaterThan(135),
      );
    });

    test('none across equipment, across muscles, for a bodyweight move, or '
        'with no related lift logged: the light start stays', () {
      final l = benched(185, 5);
      for (final id in [
        'dumbbell_bench_press',
        'chest_fly',
        'push_up',
        'leg_press',
      ]) {
        expect(relatedWeight(l.state, fresh(id), Plates()), isNull, reason: id);
      }
      expect(
        Commands.nextWeight(l.state, fresh('dumbbell_bench_press'), Plates()),
        Commands.firstWeight(l.state.builtins, 'dumbbell_bench_press'),
      );
      expect(
        relatedWeight(gzclp().state, fresh('incline_bench_press'), Plates()),
        isNull,
      );
    });

    test('a lift with its own sets never starts from a related one', () {
      final l = gzclp()
        ..quick('Dumbbell bench press', 3, 8, 80)
        ..quick('Incline dumbbell press', 3, 8, 40);
      expect(
        relatedWeight(l.state, fresh('incline_db_press'), Plates()),
        isNull,
      );
      l.add(Commands.chooseLight(l.state, 'ppl'));
      for (final d in l.state.program.days) {
        for (final e in l.state.exercisesOf(d)) {
          if (e.id == 'incline_db_press') {
            expect(e.weight, lessThanOrEqualTo(40));
          }
        }
      }
    });

    test('a lift with its own sets keeps its own estimate', () {
      final l = benched(185, 5)..quick('Incline bench press', 3, 5, 95);
      final ex = fresh('incline_bench_press');
      expect(
        Commands.nextWeight(l.state, ex, Plates()),
        Commands.estimate(l.state, ex, Plates()),
      );
    });

    test('a program chosen after the start starts a new lift from a '
        'related one, and with none at its first weight', () {
      Exercise incline(Log l) =>
          [for (final d in l.state.program.days) ...l.state.exercisesOf(d)]
              .firstWhere((e) => e.id == 'incline_db_press');
      final l = gzclp()..quick('Dumbbell bench press', 3, 8, 50);
      l.add(Commands.chooseLight(l.state, 'ppl'));
      expect(incline(l).weight, inInclusiveRange(15, 50));
      final m = gzclp()..add(Commands.chooseLight(gzclp().state, 'ppl'));
      expect(incline(m).weight, 10);
    });
  });

  group('cardio', () {
    test('activities rank by sessions, a tie to the newest', () {
      final l = gzclp();
      for (final (i, (a, m)) in [
        ('running', 30),
        ('running', 50),
        ('running', 40),
        ('cycling', 60),
        ('rowing', 20),
      ].indexed) {
        l.day();
        l.add([ride('c$i', a, l.clock, m)]);
      }
      expect(
        [for (final a in usedActivities(l.state, 5)) a.id],
        ['running', 'rowing', 'cycling'],
      );
      expect(usedActivities(l.state, 1).single.name, 'Running');
    });

    test('the usual duration is the median once there are three sessions, '
        'to the minute', () {
      final l = gzclp();
      void go(String id, int min) {
        l.day();
        l.add([ride(id, 'running', l.clock, min)]);
      }

      go('a', 30);
      go('b', 50);
      expect(usualSec(l.state, 'running'), isNull);
      go('c', 40);
      expect(usualSec(l.state, 'running'), 40 * 60);
      go('d', 45);
      expect(usualSec(l.state, 'running'), 43 * 60);
      expect(usualSec(l.state, 'cycling'), isNull);
    });
  });

  group('stretch', () {
    test('the routine run most once it has three runs, a tie to the newest; '
        'one chosen in Settings wins', () {
      final l = gzclp();
      void run(String id, String routine) {
        l.day();
        l.add([stretched(id, routine, l.clock)]);
      }

      run('a', 'desk-reset');
      run('b', 'desk-reset');
      run('c', StretchRoutines.idAfterWorkout);
      run('d', 'no-such-routine');
      run('e', 'no-such-routine');
      run('f', 'no-such-routine');
      expect(usualRoutine(l.state), isNull);
      expect(defaultRoutine(null, l.state), StretchRoutines.idAfterWorkout);
      run('g', 'desk-reset');
      expect(usualRoutine(l.state), 'desk-reset');
      expect(defaultRoutine(null, l.state), 'desk-reset');
      expect(defaultRoutine('front-splits', l.state), 'front-splits');
      run('h', StretchRoutines.idAfterWorkout);
      run('i', StretchRoutines.idAfterWorkout);
      expect(usualRoutine(l.state), StretchRoutines.idAfterWorkout);
      expect(defaultRoutine(null, null), StretchRoutines.idAfterWorkout);
    });
  });
}
