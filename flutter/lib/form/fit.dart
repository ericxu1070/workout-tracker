import 'dart:math' as math;
import 'dart:typed_data';

import 'rig.dart';

/// Where the camera stands when a figure opens, in degrees around it and
/// above it, and the furthest it looks down.
const defaultYaw = 35.0;
const defaultPitch = 15.0;
const maxPitch = 89.0;

/// How far from the figure the camera stands, in its [Motion.radius]es.
const eyeAt = 3.5;

/// The most of its box a figure fills, across or up, and what is left on
/// each side.
const _room = 0.92;
const _edge = (1 - _room) / 2;

/// The box a figure takes in the camera's view, as slopes off its line of
/// sight: [fill] zooms and centres it in a view.
final class Framed {
  double _left = double.infinity;
  double _right = -double.infinity;
  double _low = double.infinity;
  double _high = -double.infinity;

  void _hold(double u, double v) {
    _left = math.min(_left, u);
    _right = math.max(_right, u);
    _low = math.min(_low, v);
    _high = math.max(_high, v);
  }

  /// The focal length, and where the camera's line of sight lands, that show
  /// it whole and centred in [w] by [h].
  (double, double, double) fill(double w, double h) {
    final f = _room * math.min(w / (_right - _left), h / (_high - _low));
    return (f, (w - f * (_left + _right)) / 2, (h + f * (_low + _high)) / 2);
  }

  /// [view], a [fill] of something else, drawn back and moved only as far as
  /// shows this whole in [w] by [h].
  (double, double, double) keep(
    (double, double, double) view,
    double w,
    double h,
  ) {
    final (from, x, y) = view;
    final f = math.min(from, fill(w, h).$1);
    double on(double at, double side, double low, double high) => math.min(
      math.max(side / 2 + (at - side / 2) * f / from, _edge * side - f * low),
      side - _edge * side - f * high,
    );
    return (f, on(x, w, _left, _right), on(y, h, -_high, -_low));
  }
}

/// The points a camera [dist] from [center] keeps in view.
final class Sight {
  Sight(this.center, this.dist);

  final List<double> center;
  final double dist;

  /// How far out from the middle the points reach, by the centimeter up from
  /// 5 m below it; -1 where there are none.
  late final _rings = Float64List(1000)..fillRange(0, 1000, -1);

  void add(double x, double y, double z) {
    final out = math.sqrt(sq(x - center[0]) + sq(z - center[2]));
    final at = ((y - center[1] + 5) * 100).toInt();
    if (out > _rings[at]) _rings[at] = out;
  }

  /// What holds the points from every side, seen from [defaultPitch] or,
  /// [tilted], from any height. A turn sweeps each point round a ring, whose
  /// widest, highest and lowest points on screen are exact.
  Framed around({required bool tilted}) {
    final fit = Framed();
    for (var pitch = tilted ? 0.0 : defaultPitch; ; pitch += 3) {
      final at = math.min(pitch, tilted ? maxPitch : defaultPitch);
      final c = math.cos(at * deg), s = math.sin(at * deg);
      for (final (slice, out) in _rings.indexed) {
        if (out < 0) continue;
        for (final y in [slice / 100 - 5, (slice + 1) / 100 - 5]) {
          final to = dist - s * y;
          final wide = out / math.sqrt(sq(to) - sq(c * out));
          fit
            .._hold(wide, (c * y - s * out) / (to - c * out))
            .._hold(-wide, (c * y + s * out) / (to + c * out));
        }
      }
      if (at < pitch || !tilted) return fit;
    }
  }

  /// What holds [points] seen from [yaw] at [defaultPitch].
  Framed from(
    double yaw,
    void Function(void Function(double x, double y, double z)) points,
  ) {
    final fit = Framed();
    final cy = math.cos(yaw * deg), sy = math.sin(yaw * deg);
    final cp = math.cos(defaultPitch * deg), sp = math.sin(defaultPitch * deg);
    points((x, y, z) {
      final dx = x - center[0], dy = y - center[1], dz = z - center[2];
      final near = sy * dx + cy * dz;
      final to = dist - sp * dy - cp * near;
      fit._hold((cy * dx - sy * dz) / to, (cp * dy - sp * near) / to);
    });
    return fit;
  }
}
