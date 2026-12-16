import 'package:repsilon/stretch/stretch_move.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';
import 'package:test/test.dart';

import 'vectors.dart';

List<Object?> _span(Span s) => [s.stage.name, s.side, s.startMs, s.lengthMs];

StretchMove _move(int holdSec, bool oneSided) => StretchMove(
  id: 'm',
  name: 'M',
  targetArea: BodyArea.hips,
  holdSec: holdSec,
  cue: '',
  isUnilateral: oneSided,
);

void main() {
  final v = leanVectors('stretch');

  test('a move runs on the timeline the Lean model says', () {
    final moves = (v['moves']! as List).cast<Map<String, Object?>>();
    expect(moves, hasLength(242));
    for (final m in moves) {
      final s = MoveSchedule(
        _move(m['holdSec']! as int, m['oneSided']! as bool),
        null,
      );
      final why = '${m['holdSec']} ${m['oneSided']}';
      expect(s.spans.map(_span).toList(), m['spans'], reason: why);
      expect(s.totalMs, m['total'], reason: why);
      for (final [ms as int, want]
          in (m['at']! as List).cast<List<Object?>>()) {
        expect(_span(s.spanAt(ms)), want, reason: '$why at $ms');
      }
      expect(
        [
          for (final c in s.cues) [c.atMs, c.words],
        ],
        m['cues'],
        reason: why,
      );
    }
  });

  test('a paced hold fits the reps the Lean model says', () {
    final rows = (v['reps']! as List).cast<List<Object?>>();
    expect(rows, hasLength(4 * 121));
    for (final [q, ms as int, reps as int] in rows) {
      final [n as int, d as int] = q! as List;
      final p = n / d;
      final s = MoveSchedule(_move(10, false), Pacing(p, 0, 0));
      expect(s.reps(ms), reps, reason: '$p $ms');
    }
  });
}
