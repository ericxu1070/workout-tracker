import 'package:repsilon/engine/program.dart';
import 'package:flutter_test/flutter_test.dart';

String _kind(Tier tier, int stage, List<int?> reps) =>
    switch (Progression.progress(tier, LiftState(100, stage), reps, 5, 15)) {
      Change(:final kind) => kind.id,
      Unchanged() => 'unchanged',
      NeedsFiveRm() => 'needsFiveRm',
    };

void main() {
  test('T1 passes a stage on base volume, its total reps: 15 at 5x3+, 12 at '
      '6x2+, 10 at 10x1+ (Lefever 2016)', () {
    expect(_kind(Tier.t1, 0, [3, 3, 3, 2, 4]), 'weight_increase');
    expect(_kind(Tier.t1, 0, [3, 3, 3, 3, 2]), 'stage_change');
    expect(_kind(Tier.t1, 1, [2, 2, 2, 2, 1, 3]), 'weight_increase');
    expect(_kind(Tier.t1, 1, [2, 2, 2, 2, 2, 1]), 'stage_change');
    expect(
      _kind(Tier.t1, 2, [1, 1, 1, 1, 1, 1, 1, 1, 0, 2]),
      'weight_increase',
    );
    expect(_kind(Tier.t1, 2, [1, 1, 1, 1, 1, 1, 1, 1, 1, 0]), 'needsFiveRm');
  });

  test(
    'T2 passes a stage on base volume: 30 at 3x10, 24 at 3x8, 18 at 3x6',
    () {
      expect(_kind(Tier.t2, 0, [11, 10, 9]), 'weight_increase');
      expect(_kind(Tier.t2, 0, [10, 10, 9]), 'stage_change');
      expect(_kind(Tier.t2, 1, [9, 8, 7]), 'weight_increase');
      expect(_kind(Tier.t2, 2, [6, 6, 5]), 'reset');
    },
  );

  test('a set not logged fails no stage, base volume still passes one, and '
      'extra sets do not count', () {
    expect(_kind(Tier.t1, 0, [3, 3, 3, 3, null]), 'unchanged');
    expect(_kind(Tier.t1, 0, [3, 3, 3, 3, 0]), 'stage_change');
    expect(_kind(Tier.t1, 0, [3, 3, 3, null, 6]), 'weight_increase');
    expect(
      _kind(Tier.t1, 2, [
        1,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        null,
      ]),
      'unchanged',
    );
    expect(_kind(Tier.t1, 2, [1, 1, 1, 1, 1, 1, 1, 1, 1, null]), 'unchanged');
    expect(_kind(Tier.t2, 2, [6, 6, null]), 'unchanged');
    expect(_kind(Tier.t2, 0, [10, 10, 9, 5]), 'stage_change');
    expect(_kind(Tier.t2, 0, [null, null, null]), 'unchanged');
  });
}
