import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/workout/flow.dart';

void main() {
  test('the rest label names the exercise as every other place writes it', () {
    final squat = Exercise(
      'squat',
      'Squat',
      Tier.t1,
      Schemes.of(Tier.t1).first,
      190,
    );
    expect(restLabel(squat, 1), 'Rest after Squat set 1');
    expect(
      restLabel(squat, squat.scheme.sets),
      'Rest after Squat last\u00a0set',
    );
  });
}
