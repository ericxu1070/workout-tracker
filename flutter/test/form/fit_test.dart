import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/accessories.dart';
import 'package:repsilon/form/bodyweight.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/fit.dart';
import 'package:repsilon/form/gym.dart';
import 'package:repsilon/form/holds.dart';
import 'package:repsilon/form/lifts.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/one_sided.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/stretches.dart';
import 'package:repsilon/form_ui/scene.dart' show Projector;

import 'cases.dart';

/// The outermost points of a figure over the poses given, around its middle.
final class _Reach {
  static const _slices = 200, _sectors = 36;
  final _out = Float64List(_slices * _sectors);
  late final _seen = [
    for (var i = 0; i < _out.length; i++)
      if (_out[i] > 0) i * 3,
  ];
  final _at = Float64List(_slices * _sectors * 3);

  void add(double x, double y, double z) {
    final out = x * x + z * z;
    final slice = (y * 50).floor() + _slices ~/ 2;
    final turn = (math.atan2(x, z) / (2 * math.pi) + 0.5) * _sectors;
    final i = slice * _sectors + turn.floor() % _sectors;
    if (out <= _out[i]) return;
    _out[i] = out;
    _at
      ..[i * 3] = x
      ..[i * 3 + 1] = y
      ..[i * 3 + 2] = z;
  }

  void each(void Function(double x, double y, double z) block) {
    for (final i in _seen) {
      block(_at[i], _at[i + 1], _at[i + 2]);
    }
  }
}

/// Every place a figure is drawn, in dp: the page and the 3D sheet at the
/// narrowest and widest phone, Show form, Your body, a stretch's preview, its
/// player tall and short, and the square stills.
const _pages = [(288.0, 180.0), (328.0, 205.0), (408.0, 255.0)];
const _turned = [
  (272.0, 380.0),
  (392.0, 380.0),
  (256.0, 320.0),
  (376.0, 320.0),
  (288.0, 280.0),
  (408.0, 280.0),
  (272.0, 184.0),
  (392.0, 184.0),
  (272.0, 224.0),
  (392.0, 224.0),
  (272.0, 128.0),
  (392.0, 128.0),
];

void main() {
  setUpAll(loadBodies);

  final ids = {
    for (final set in [
      lifts,
      accessories,
      gym,
      bodyweight,
      holds,
      oneSided,
      stretches,
    ])
      ...set.keys,
  };

  for (final body in Figure.bodies) {
    test('on the $body body every move stays whole in every view, through its '
        'rep and a full turn', () {
      expect(ids.length, 218);
      final bad = <String>{};
      final pr = Projector();
      final p = Poser();
      withBody(body, () {
        for (final id in ids) {
          final m = Motions.of(id);
          final c = m.center;

          /// Notes each of [boxes] whose [fit] cuts [seen].
          void holds(
            _Reach seen,
            Framed fit,
            String view,
            double yaw,
            double pitch,
            List<(double, double)> boxes,
          ) {
            pr.set(yaw, pitch, const [0, 0, 0], m.radius * eyeAt, 1, 0, 0);
            var left = double.infinity, right = -left;
            var top = left, bottom = -left;
            seen.each((x, y, z) {
              pr.project(x, y, z);
              left = math.min(left, pr.sx);
              right = math.max(right, pr.sx);
              top = math.min(top, pr.sy);
              bottom = math.max(bottom, pr.sy);
            });
            for (final (w, h) in boxes) {
              final (f, cx, cy) = fit.fill(w, h);
              final spare = [
                (cx + f * left) / w,
                1 - (cx + f * right) / w,
                (cy + f * top) / h,
                1 - (cy + f * bottom) / h,
              ].reduce(math.min);
              if (spare < 0.02) bad.add('$id $view $w x $h: $spare');
            }
          }

          _Reach over(Iterable<double> ds, {bool still = false}) {
            final seen = _Reach();
            for (final d in ds) {
              m.pose(p, d, still ? 0 : 1);
              p.framed(
                (x, y, z) => seen.add(x - c[0], y - c[1], z - c[2]),
                pads: still,
              );
            }
            return seen;
          }

          final between = [
            0.0,
            for (var k = 0.5; k < m.steps; k += 2) k / m.steps,
            1.0,
          ];
          final rep = over(between);
          for (var yaw = 5.0; yaw < 360; yaw += 18) {
            holds(rep, m.turning, 'page', yaw, defaultPitch, _pages);
            for (final pitch in const [0.0, 37.0, 64.0, 89.0]) {
              holds(rep, m.tilting, 'turned', yaw, pitch, _turned);
            }
          }
          holds(
            over([1], still: true),
            m.resting,
            'still',
            m.yaw ?? defaultYaw,
            defaultPitch,
            const [(56, 56)],
          );
        }
      });
      expect(bad, isEmpty);
    });
  }
}
