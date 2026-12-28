import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/accessories.dart';
import 'package:repsilon/form/body.dart';
import 'package:repsilon/form/bodyweight.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/gym.dart';
import 'package:repsilon/form/holds.dart';
import 'package:repsilon/form/lifts.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/one_sided.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/stretches.dart';

import 'cases.dart';

/// How far point [q] is inside [g], in millimetres; negative outside it.
double _inside(Placed g, V q) {
  final r = q - g.frame.o;
  final x = r.dot(g.frame.x), y = r.dot(g.frame.y), z = r.dot(g.frame.z);
  final deep = identical(g.mesh, Body.rod)
      ? math.min(g.sx - math.sqrt(x * x + z * z), math.min(y, g.sy - y))
      : identical(g.mesh, Body.ball)
      ? g.sx - r.len
      : math.min(
          g.sx / 2 - x.abs(),
          math.min(g.sy / 2 - y.abs(), g.sz / 2 - z.abs()),
        );
  return deep * 1000;
}

/// Feet that still go deeper than 8 mm, and how deep.
const _feet = {'decline_bench_press': 40.0, 'leg_press_calf_raise': 20.0};

void main() {
  setUpAll(loadBodies);

  for (final body in Figure.bodies) {
    test('the head and the feet of the $body body stay out of the gear', () {
      withBody(body, () {
        final n = Figure.mesh.verts, skin = bodyFile('skin-$body');
        final share = skin.lengthInBytes - 2 * n;
        final head = <int>[], feet = <int>[];
        for (var v = 0; v < n; v++) {
          if (skin.getUint8(share + v) >= 128) {
            head.add(v);
          } else if (const {
            Bone.footL,
            Bone.toesL,
            Bone.footR,
            Bone.toesR,
          }.contains(Bone.values[Figure.lead[v]])) {
            feet.add(v);
          }
        }
        final p = Poser(), pos = Float32List(n * 3);
        final bad = <String>[];
        double worst(List<int> part) {
          var most = double.negativeInfinity;
          for (final v in part) {
            final q = V(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
            for (final g in p.gear) {
              most = math.max(most, _inside(g, q));
            }
          }
          return most;
        }

        for (final id in [
          for (final defs in [
            lifts,
            accessories,
            gym,
            bodyweight,
            holds,
            oneSided,
            stretches,
          ])
            ...defs.keys,
        ]) {
          for (final d in [0.0, 0.25, 0.5, 0.8, 1.0]) {
            Motions.of(id).pose(p, d);
            Figure.pose(p, pos);
            final h = worst(head), f = worst(feet);
            if (h > 2) bad.add('$id $d head $h');
            if (f > (_feet[id] ?? 8)) bad.add('$id $d feet $f');
          }
        }
        expect(bad, isEmpty);
      });
    });
  }
}
