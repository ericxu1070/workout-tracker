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

String _name(Map<String, Object?> c) {
  final input = c['in']! as Map<String, Object?>;
  return '${input['id']} on ${input['body']}';
}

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

  Object? solved(Map<String, Object?> input) => withBody(
    input['body']! as String,
    () => motion(Motions.of(input['id']! as String)),
  );
  final changed = changedCases('figure_changed', solved);
  final mine = {for (final c in changed) caseKey(c)};
  final kotlin = [
    for (final file in [
      'figure_lifts',
      'figure_bodyweight',
      'figure_stretches',
      'figure_bodies',
    ])
      ...cases(file),
  ];

  test('every case changed on purpose replaces a Kotlin one', () {
    expect(mine.difference({for (final c in kotlin) caseKey(c)}), isEmpty);
  });

  for (final c in kotlin) {
    if (mine.contains(caseKey(c))) continue;
    test('${_name(c)} matches Kotlin', () {
      expect(
        differences(solved(c['in']! as Map<String, Object?>), c['out']).take(8),
        isEmpty,
      );
    });
  }
  for (final c in changed) {
    test('${_name(c)} matches its changed case', () {
      expect(
        differences(solved(c['in']! as Map<String, Object?>), c['out']).take(8),
        isEmpty,
      );
    });
  }
}
