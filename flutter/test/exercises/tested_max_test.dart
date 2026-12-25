import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/strength_ui/rated.dart' as strength;
import 'package:flutter_test/flutter_test.dart';

final _day = Programs.of(Programs.gzclp).days.first.id;
const _start = Stamp(Day(2030, 3, 4), 18 * 3600, -8 * 3600);

SetLogged _set(
  int i,
  int reps,
  int lb, {
  double? rpe,
  bool maxAttempt = false,
}) => SetLogged(
  sessionId: 's',
  exercise: 'squat',
  tier: 't1',
  stage: '10x1',
  setIndex: i,
  targetReps: 1,
  actualReps: reps,
  targetWeight: lb,
  weight: lb,
  amrap: false,
  rpe: rpe,
  maxAttempt: maxAttempt,
);

AppState _state(List<SetLogged> sets) {
  final events = <Event>[
    const ProgramStart(
      fiveRm: {'squat': 225, 'bench': 165, 'deadlift': 275, 'ohp': 105},
      program: Programs.gzclp,
    ),
    SessionStart(sessionId: 's', program: Programs.gzclp, day: _day),
    ...sets,
    SessionEnd(
      sessionId: 's',
      program: Programs.gzclp,
      day: _day,
      startedAt: _start.format(),
      durationSec: 3600,
    ),
  ];
  return AppState.fold([
    for (final (i, e) in events.indexed)
      ?LogCodec.decode(
        LogCodec.encode(Entry(i + 1, _start.plusSeconds(60 * i), e)),
      ),
  ]);
}

ExerciseLog _squat(List<SetLogged> sets) =>
    _state(sets).exerciseLogs().firstWhere((l) => l.id == 'squat');

void main() {
  test('a programmed 10x1 day of unmarked singles is no tested max', () {
    final log = _squat([
      for (var i = 1; i <= 10; i++) _set(i, 1, 280, rpe: i == 1 ? 6 : null),
      _set(11, 5, 225),
    ]);
    expect(singles(log), isEmpty);
    expect(testedMax(log), isNull);
    expect(rated(log)?.what, 'Estimated 1RM 263 lb from 225 lb × 5');
  });

  test('a single at RPE 10 is a tested max', () {
    final log = _squat([_set(1, 1, 280, rpe: 9.5), _set(2, 1, 300, rpe: 10)]);
    expect(testedMax(log)?.lb, 300);
    expect(rated(log)?.what, 'Tested 1RM 300 lb');
  });

  test('a single marked as a max attempt is a tested max', () {
    final log = _squat([_set(1, 1, 290), _set(2, 1, 285, maxAttempt: true)]);
    expect(testedMax(log)?.lb, 285);
    expect(rated(log)?.what, 'Tested 1RM 285 lb');
  });

  test(
    'only a single with weight waits as untested on the Strength screen',
    () {
      Set<NormLift> untested(List<SetLogged> sets) {
        final state = _state(sets);
        return strength.untestedLifts(state, strength.ratedLifts(state));
      }

      expect(untested([_set(1, 1, 280)]), {NormLift.squat});
      expect(untested([_set(1, 1, 0)]), isEmpty);
    },
  );

  test('a set line without the mark reads and writes back unchanged', () {
    const old =
        '{"v":2,"seq":3,"ts":"2030-03-04T18:02:00-08:00","type":"set",'
        '"session_id":"s","exercise":"squat","tier":"t1","stage":"10x1",'
        '"set_index":1,"target_reps":1,"actual_reps":1,"target_weight":280,'
        '"weight":280,"amrap":false,"rpe":8.0}';
    final entry = LogCodec.decode(old)!;
    expect((entry.event as SetLogged).maxAttempt, isFalse);
    expect(LogCodec.encode(entry), old);
    final marked = old.replaceFirst('}', ',"max_attempt":true}');
    expect(LogCodec.encode(LogCodec.decode(marked)!), marked);
    expect((LogCodec.decode(marked)!.event as SetLogged).maxAttempt, isTrue);
  });
}
