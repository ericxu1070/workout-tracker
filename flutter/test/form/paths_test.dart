import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/body.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';

import 'cases.dart';

void main() {
  setUpAll(loadBodies);

  /// Runs [check] on 61 poses of [id], and lists what it notes.
  List<String> through(
    String id,
    void Function(Poser p, void Function(String) bad) check,
  ) {
    final p = Poser(), bad = <String>[];
    for (var k = 0; k <= 60; k++) {
      Motions.of(id).pose(p, k / 60);
      check(p, (it) => bad.add('$id ${k / 60} $it'));
    }
    return bad;
  }

  for (final body in Figure.bodies) {
    test('on the $body body the squat bar stays over the middle of the foot, '
        'in both hands', () {
      final bad = withBody(
        body,
        () => through('squat', (p, bad) {
          var heel = double.infinity, toe = -heel, low = heel;
          p.skin([Bone.footL, Bone.toesL], (_, y, z) {
            heel = math.min(heel, z);
            toe = math.max(toe, z);
            low = math.min(low, y);
          });
          final bar = p.gear
              .firstWhere((g) => identical(g.mesh, Body.rod) && g.sx == 0.014)
              .frame
              .o;
          final off = bar.z - (heel + toe) / 2;
          if (off.abs() > 0.02) bad('bar $off');
          if (low.abs() > 0.005) bad('foot $low');
          for (final s in sides) {
            final it = p.hand(s) - bar;
            final gap = V(0.0, it.y, it.z).len;
            if (gap > 0.002) bad('hand $gap');
          }
          if (p.strain > 0.002) bad('strain ${p.strain}');
        }),
      );
      expect(bad, isEmpty);
    });

    test('on the $body body the heels touch the wall through a handstand, '
        'and nothing goes into it', () {
      final bad = withBody(
        body,
        () => [
          for (final id in ['wall_handstand_push_up', 'wall_handstand_hold'])
            ...through(id, (p, bad) {
              final wall = p.gear
                  .map((g) => g.frame.o.z - g.sz / 2)
                  .reduce(math.min);
              double gap(List<Bone> bones) {
                var far = double.negativeInfinity;
                p.skin(bones, (_, _, z) => far = math.max(far, z));
                return wall - far;
              }

              for (final s in sides) {
                final heel = gap([Bone.foot(s)]);
                if (heel > 0.002) bad('heel $heel');
              }
              final all = gap(Bone.values);
              if (all < -0.001) bad('in the wall $all');
              if (p.strain > 0.002) bad('strain ${p.strain}');
            }),
        ],
      );
      expect(bad, isEmpty);
    });
  }
}
