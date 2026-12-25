import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';

void main() {
  for (final (id, holdSec) in [
    ('upper_back_cat', 20),
    ('hips_rfe_hip_flexor', 40),
  ]) {
    test('$id holds at the far end and opens each rep at the start', () {
      final move = StretchMoves.of(id)!
          .copyWith(holdSec: holdSec, isDynamic: true);
      final tempo = Motions.of(id).tempo;
      final s = MoveSchedule(move, Motions.pacing(move));
      var holds = 0;
      var lastRep = -1;
      for (var ms = 0; ms < s.totalMs; ms += 10) {
        final RepPosition? rep = s.repAt(ms);
        if (rep == null) continue;
        final at = tempo.at(Motions.motionSec(move, rep));
        if (rep.phase == Phase.hold) {
          expect(at, closeTo(1.0, 1e-6));
          holds++;
        }
        if (rep.rep != lastRep) {
          expect(at, lessThan(0.01));
          lastRep = rep.rep;
        }
      }
      expect(holds, greaterThan(0));
      expect(lastRep, greaterThan(0));
    });
  }
}
