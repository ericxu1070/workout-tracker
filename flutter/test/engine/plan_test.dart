import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Log {
  final lines = <String>[];
  var now = const Stamp(Day(2026, 1, 5), 18 * 3600, -8 * 3600);

  AppState get state =>
      AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);

  void write(List<Event> events) {
    for (final e in events) {
      lines.add(LogCodec.encode(Entry(lines.length + 1, now, e)));
    }
  }

  void days(int n) => now = now.plusSeconds(n * 86400);

  void workout(int Function(Exercise ex, int set) reps) {
    write(Commands.start(state, now));
    for (final ex in state.sessionExercises()) {
      for (var i = 1; i <= ex.scheme.sets; i++) {
        write(
          Commands.logSet(state, ex, i, reps(ex, i), ex.weight!, now, const {}),
        );
      }
    }
    write(Commands.end(state, now.plusSeconds(3000), null));
  }

  Exercise get next => state.exercisesOf(state.nextDay).single;
}

Program _one(Slot slot) => Program(
  '',
  'Mine',
  [
    ProgramDay('a', 'Workout A', [slot]),
  ],
  null,
  const [1, 4],
);

_Log _started(Slot slot, int weight) {
  final log = _Log();
  log.write(Commands.setup({for (final l in Lift.values) l: 100}, 'gzclp'));
  log.write(Commands.saveProgram(log.state, _one(slot), use: true));
  log.write(Commands.startingWeight(log.state, log.next, weight));
  return log;
}

Slot _slot(Plan plan, {int sets = 3, int reps = 5, String ex = 'bench'}) =>
    Slot(ex, Tier.custom, Wave(sets, [reps, reps, reps]), plan);

int _all(Exercise ex, int _) => ex.scheme.reps;

void main() {
  test('every workout adds the amount after a workout at full reps', () {
    final log = _started(_slot(const WeightPlan(0, 5)), 100);
    final weights = <int>[];
    for (var i = 0; i < 4; i++) {
      weights.add(log.next.weight!);
      log.workout(_all);
      log.days(2);
    }
    expect(weights, [100, 105, 110, 115]);
    log.workout((ex, set) => set == 3 ? ex.scheme.reps - 1 : ex.scheme.reps);
    expect(log.next.weight, 120, reason: 'a missed set holds the weight');
    log.workout(_all);
    expect(log.next.weight, 125);
  });

  test('every 2 weeks adds once per 2 weeks, training twice a week', () {
    final log = _started(_slot(const WeightPlan(2, 10)), 100);
    final byWeek = <int>[];
    for (var week = 0; week < 7; week++) {
      byWeek.add(log.next.weight!);
      log.workout(_all);
      log.days(3);
      log.workout(_all);
      log.days(4);
    }
    expect(byWeek, [100, 100, 100, 110, 110, 120, 120]);
  });

  test("a lift's Next time names its sets, reps, weight and rule", () {
    final log = _started(_slot(const WeightPlan(2, 10), reps: 6), 100);
    expect(nextTime(log.state, 'bench'), [
      ('3 × 6', '${log.next.scheme.display} at 100 lb, +10 lb every 2 weeks'),
    ]);
  });

  test('every week is not every workout', () {
    final log = _started(_slot(const WeightPlan(1, 5)), 100);
    final seen = <int>[];
    for (var week = 0; week < 3; week++) {
      log.workout(_all);
      seen.add(log.next.weight!);
      log.days(3);
      log.workout(_all);
      seen.add(log.next.weight!);
      log.days(4);
    }
    expect(seen, [100, 100, 105, 105, 110, 110]);
  });

  test('every 3 and 4 weeks wait their weeks, and a miss waits on', () {
    for (final n in [3, 4]) {
      final log = _started(_slot(WeightPlan(n, 5)), 100);
      final byWeek = <int>[];
      for (var week = 0; week <= 2 * n; week++) {
        byWeek.add(log.next.weight!);
        log.workout(week == n ? (ex, _) => 0 : _all);
        log.days(7);
      }
      expect(byWeek.first, 100);
      expect(byWeek[n + 1], 100, reason: 'the miss in week $n holds');
      expect(byWeek[n + 2], 105);
      expect(byWeek.last, 105, reason: '$n weeks from week ${n + 1}');
    }
  });

  test('double progression adds a rep a workout, then weight at the top', () {
    final log = _started(_slot(const RepsPlan(10, 5), reps: 8), 50);
    final seen = <(int, int)>[];
    for (var i = 0; i < 3; i++) {
      seen.add((log.next.scheme.reps, log.next.weight!));
      log.workout(_all);
      log.days(2);
    }
    seen.add((log.next.scheme.reps, log.next.weight!));
    expect(seen, [(8, 50), (9, 50), (10, 50), (8, 55)]);
    log.workout((ex, set) => set == 1 ? 7 : 8);
    expect((log.next.scheme.reps, log.next.weight), (8, 55));
    log.workout((ex, set) => 10);
    expect(
      (log.next.scheme.reps, log.next.weight),
      (8, 60),
      reason: 'every set at the top adds weight from any target',
    );
  });

  test('keep the weight never changes it', () {
    final log = _started(_slot(const KeepPlan()), 100);
    for (var i = 0; i < 3; i++) {
      log.workout((ex, _) => 20);
      log.days(7);
    }
    expect(log.next.weight, 100);
  });

  test('a hold adds 5 seconds a workout up to its top', () {
    final log = _started(
      _slot(const RepsPlan(45, 5), reps: 30, ex: 'plank'),
      0,
    );
    final seen = <int>[];
    for (var i = 0; i < 5; i++) {
      seen.add(log.next.scheme.reps);
      log.workout(_all);
    }
    expect(seen, [30, 35, 40, 45, 30]);
    expect(log.next.weight, 5);
  });

  test('a new rule keeps the weight; new sets and reps carry it on save', () {
    final log = _started(_slot(const WeightPlan(0, 5)), 100);
    log.workout(_all);
    List<(String, int, int)> sets() => [
      for (final s in log.state.sessions.single.sets)
        (s.exercise, s.weight, s.actualReps),
    ];
    final before = sets();
    final p = log.state.program;
    Program edited(Slot s) => Program(p.id, p.name, [
      ProgramDay('a', 'Workout A', [s]),
    ], p.from);
    log.write(
      Commands.saveProgram(
        log.state,
        edited(_slot(const WeightPlan(2, 5))),
        use: false,
      ),
    );
    expect(log.next.weight, 105);
    log.write(
      Commands.saveProgram(
        log.state,
        edited(_slot(const RepsPlan(10, 5), reps: 8)),
        use: false,
      ),
    );
    expect((log.next.scheme.reps, log.next.weight), (8, 105));
    expect(sets(), before);
  });

  test('the 3-week wave still runs as before in a saved program', () {
    final log = _started(
      Slot('bench', Tier.custom, const Wave(3, [12, 10, 8])),
      100,
    );
    final seen = <int>[];
    for (var i = 0; i < 4; i++) {
      seen.add(log.next.weight!);
      log.workout(_all);
    }
    expect(seen, [100, 105, 110, 105]);
  });

  test('saving before the program starts, then setup, uses the program', () {
    final log = _Log();
    final saved = Commands.saveProgram(
      log.state,
      _one(Commands.suggestedSlot(log.state, 'bench')),
      use: true,
    );
    log.write(saved);
    final id = saved.whereType<ProgramDefine>().single.program;
    log.write(Commands.setup({for (final l in Lift.values) l: 100}, id));
    expect(log.state.programId, id);
    expect(log.next.id, 'bench');
    expect(log.next.plan, const WeightPlan(0, 5));
  });

  test('a saved program reads back the same, and old lines are unchanged', () {
    final log = _started(_slot(const RepsPlan(12, 10), reps: 8), 50);
    final line = log.lines.firstWhere((l) => l.contains('program_define'));
    expect(line, contains('"progression":{"kind":"reps","top":12,"lb":10}'));
    expect(line, contains('"weekdays":[1,4]'));
    expect(LogCodec.encode(LogCodec.decode(line)!), line);
    const old =
        '{"v":2,"seq":1,"ts":"2026-01-05T18:00:00-08:00","type":"program_define",'
        '"program":"mine","name":"Mine","from":"ppl","days":[{"day":"a",'
        '"title":"A","exercises":[{"exercise":"bench","sets":3,"reps":[12,10,8]}]}]}';
    expect(LogCodec.encode(LogCodec.decode(old)!), old);
    final p = AppState.fold([LogCodec.decode(old)!]).customPrograms['mine']!;
    expect(p.days.single.slots.single.plan, isNull);
    expect(p.weekdays, isNull);
  });

  test('a rule the app cannot read falls back to the 3-week wave', () {
    for (final rule in [
      '{"kind":"weight","weeks":9,"lb":5}',
      '{"kind":"reps","top":2,"lb":5}',
      '{"kind":"faster"}',
      '"weight"',
    ]) {
      final line =
          '{"v":2,"seq":1,"ts":"2026-01-05T18:00:00-08:00","type":"program_define",'
          '"program":"mine","name":"Mine","from":"ppl","days":[{"day":"a",'
          '"title":"A","exercises":[{"exercise":"bench","sets":3,'
          '"reps":[8,8,8],"progression":$rule}]}]}';
      final p = AppState.fold([LogCodec.decode(line)!]).customPrograms['mine'];
      expect(p?.days.single.slots.single.plan, isNull, reason: rule);
    }
  });
}
