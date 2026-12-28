import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/fit.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';

import '../form/cases.dart';

const _side = 200;

/// Every triangle of the posed figure at [pos] as [pr] sees it: which pixels
/// it covers, how far off each is, and the weights of its corners there.
void _raster(
  Float32List pos,
  Projector pr,
  void Function(List<int> at, int pixel, double far, List<double> weights) hit,
) {
  final tri = Figure.mesh.tri, n = Figure.mesh.verts;
  final x = Float64List(n), y = Float64List(n), z = Float64List(n);
  for (var v = 0; v < n; v++) {
    pr.project(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
    x[v] = pr.sx;
    y[v] = pr.sy;
    z[v] = pr.depth;
  }
  for (var t = 0; t < tri.length; t += 3) {
    final a = tri[t], b = tri[t + 1], c = tri[t + 2];
    final area = (x[b] - x[a]) * (y[c] - y[a]) - (x[c] - x[a]) * (y[b] - y[a]);
    if (area == 0) continue;
    final right = math.max(x[a], math.max(x[b], x[c]));
    final low = math.max(y[a], math.max(y[b], y[c]));
    for (var j = math.min(y[a], math.min(y[b], y[c])).ceil(); j <= low; j++) {
      for (
        var i = math.min(x[a], math.min(x[b], x[c])).ceil();
        i <= right;
        i++
      ) {
        final u =
            ((i - x[a]) * (y[c] - y[a]) - (x[c] - x[a]) * (j - y[a])) / area;
        final w =
            ((x[b] - x[a]) * (j - y[a]) - (i - x[a]) * (y[b] - y[a])) / area;
        if (u < 0 || w < 0 || u + w > 1) continue;
        final weights = [1 - u - w, u, w];
        final far = z[a] * weights[0] + z[b] * u + z[c] * w;
        hit([a, b, c], j * _side + i, far, weights);
      }
    }
  }
}

/// How much of the working color of [id] at depth [d] the head of [body]
/// hides from someone at [yaw], as a share of what would show without it.
double hidden(String id, String body, double d, double yaw) =>
    withBody(body, () {
      final n = Figure.mesh.verts, skin = bodyFile('skin-$body');
      final head = Uint8List.sublistView(
        skin,
        skin.lengthInBytes - 2 * n,
        skin.lengthInBytes - n,
      );
      final share = (stretchFocus[id] ?? Worked.of(id))!.figure;
      final m = Motions.of(id)..solve();
      final p = Poser(), pos = Float32List(n * 3);
      m.pose(p, d, 0);
      Figure.pose(p, pos);
      final far = m.radius * eyeAt;
      final pr = Projector()
        ..set(
          yaw,
          defaultPitch,
          m.center,
          far,
          0.46 * _side * math.sqrt(far * far - m.radius * m.radius) / m.radius,
          _side / 2,
          _side / 2,
        );
      const all = _side * _side;
      final skinAt = Float64List(all)..fillRange(0, all, double.infinity);
      final headAt = Float64List(all)..fillRange(0, all, double.infinity);
      final color = Float64List(all);
      _raster(pos, pr, (at, pixel, z, w) {
        final isHead = at.fold(0, (s, v) => s + head[v]) > 384;
        final nearest = isHead ? headAt : skinAt;
        if (z >= nearest[pixel]) return;
        nearest[pixel] = z;
        if (isHead) return;
        color[pixel] = [for (var k = 0; k < 3; k++) share[at[k]] * w[k]]
            .reduce((a, b) => a + b);
      });
      var shown = 0.0, whole = 0.0;
      for (var i = 0; i < all; i++) {
        whole += color[i];
        if (skinAt[i] < headAt[i]) shown += color[i];
      }
      return 1 - shown / whole;
    });

void main() {
  setUpAll(loadBodies);

  for (final id in [
    'archer_pull_up',
    'barbell_row',
    'barbell_shrug',
    'chest_supported_row',
    'chin_up',
    'elevated_pike_push_up',
    'l_sit_pull_up',
    'lat_pulldown',
    'lats_rack_lean',
    'mountain_climber',
    'negative_pull_up',
    'one_arm_pull_up',
    'pendlay_row',
    'pike_push_up',
    'pull_up',
    'rear_delt_fly',
    'reverse_pec_deck',
    'scapular_pull_up',
    'shoulders_backbend',
    'shrug',
    'straight_arm_pulldown',
    'tricep_kickback',
    'upper_back_cat',
    'upper_back_eagle',
  ]) {
    test('the head hides under a tenth of the working color of $id', () {
      final yaw = Motions.of(id).yaw ?? defaultYaw;
      for (final body in Figure.bodies) {
        for (final d in [0.0, 0.5, 1.0]) {
          expect(hidden(id, body, d, yaw), lessThan(0.1), reason: '$body $d');
        }
      }
    });
  }

  for (final (yaw, ids) in [
    (
      145,
      [
        'archer_pull_up',
        'barbell_shrug',
        'chin_up',
        'lat_pulldown',
        'negative_pull_up',
        'one_arm_pull_up',
        'pull_up',
        'scapular_pull_up',
        'shrug',
      ],
    ),
    (-140, ['l_sit_pull_up']),
    (-145, ['straight_arm_pulldown']),
  ]) {
    test('the moves for the back start from behind, at $yaw', () {
      for (final id in ids) {
        expect(Motions.of(id).yaw, yaw, reason: id);
      }
    });
  }

  test('the assisted pull-ups start from the front, where their band is', () {
    for (final id in ['assisted_chin_up', 'assisted_pull_up']) {
      expect(Motions.of(id).yaw, isNull, reason: id);
    }
  });

  test('the head hides much of a barbell row seen from the front', () {
    expect(hidden('barbell_row', 'male', 0, defaultYaw), greaterThan(0.2));
  });
}
