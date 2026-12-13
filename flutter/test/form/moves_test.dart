import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/holds.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';

import 'cases.dart';

Motion _hollowHold(double legsTo) => Motion(holding, ground: true, yaw: 70, (
  p,
  d,
) {
  p.pelvis(const V(0.0, 0.12, 0.0), pitch: -90.0);
  p.spine(waist: lerp(4.0, 12.0, d), chest: lerp(4.0, 10.0, d));
  p.head(nod: lerp(12.0, 22.0, d));
  for (final s in sides) {
    p.arm(
      s,
      raise: lerp(168.0, 174.0, d),
      plane: 90.0,
      elbow: 4.0,
      pronate: 0.0,
    );
  }
  for (final s in sides) {
    p.leg(s, raise: lerp(8.0, legsTo, d), plane: 91.0, knee: 2.0, ankle: -30.0);
  }
});

void main() {
  setUpAll(loadBodies);

  test('a hollow hold with its legs lifting half a degree higher fails', () {
    final want = cases('figure_bodyweight').firstWhere(
      (c) => (c['in']! as Map<String, Object?>)['id'] == 'hollow_hold',
    )['out'];
    List<String> against(double legsTo) =>
        withBody('male', () => differences(motion(_hollowHold(legsTo)), want));
    expect(against(18.0), isEmpty);
    expect(against(18.5), isNotEmpty);
  });

  for (final file in [
    'figure_lifts',
    'figure_bodyweight',
    'figure_stretches',
    'figure_bodies',
  ]) {
    for (final c in cases(file)) {
      final input = c['in']! as Map<String, Object?>;
      final id = input['id']! as String;
      final body = input['body']! as String;
      test('$id on $body matches Kotlin', () {
        final got = withBody(body, () => motion(Motions.of(id)));
        expect(differences(got, c['out']).take(8), isEmpty);
      });
    }
  }
}
