import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_move.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';

void main() {
  final rolled = {
    StretchMoves.foamRollRearShoulder.id,
    StretchMoves.foamRollItBand.id,
    StretchMoves.foamRollAdductors.id,
    StretchMoves.gluteBall.id,
    StretchMoves.fireHydrantCircles.id,
  };
  final library = [
    for (final area in BodyArea.values) ...StretchMoves.forArea(area),
  ];

  test('ACSM 2011: every one-sided library stretch holds 60 s, 30 s a side; '
      'rolls and circles keep their times', () {
    final oneSided = [
      for (final m in library)
        if (m.isUnilateral && !m.isDynamic) m,
    ];
    expect(oneSided, hasLength(32));
    for (final m in oneSided) {
      if (rolled.contains(m.id)) {
        expect(m.holdSec, lessThan(60), reason: m.id);
      } else {
        expect(
          (m.holdSec, m.firstSideSec, m.secondSideSec),
          (60, 30, 30),
          reason: m.id,
        );
        expect(MoveSchedule(m, null).totalMs, 8000 + 30000 + 3000 + 30000);
      }
    }
  });

  test('a routine defined before the change, at 30 s on a one-sided move, '
      'still plays 15 s a side', () {
    const line =
        '{"v":2,"seq":1,"ts":"2026-04-11T17:57:57+09:00",'
        '"type":"stretch_routine_define","routine":"my_split",'
        '"name":"My split","moves":[{"move":"hips_pigeon","hold_sec":30}]}';
    final state = AppState.fold([LogCodec.decode(line)!]);
    final pigeon = state.customStretches['my_split']!.moves.single;
    expect(pigeon.id, StretchMoves.pigeonPose.id);
    expect(
      (pigeon.holdSec, pigeon.firstSideSec, pigeon.secondSideSec),
      (30, 15, 15),
    );
    expect(MoveSchedule(pigeon, null).totalMs, 8000 + 15000 + 3000 + 15000);
    expect(StretchMoves.pigeonPose.holdSec, 60);
  });

  test('After workout still fills 8 to 10 minutes, and each routine lasts '
      'the sum of its holds', () {
    final day = Day(2030, 3, 14);
    final after = StretchRoutines.afterWorkout(null, day);
    expect(after.totalDurationSec, inInclusiveRange(480, 600));
    for (final id in StretchRoutines.ids) {
      final r = StretchRoutines.of(id, null, day);
      expect(
        r.totalDurationSec,
        r.moves.fold(0, (s, m) => s + m.firstSideSec + m.secondSideSec),
        reason: id,
      );
    }
  });
}
