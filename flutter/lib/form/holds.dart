import 'dart:math' as math;

import 'body.dart';
import 'mobility.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

/// An isometric hold eases a short way in, stays a good while, then lets go.
const holding = Tempo(2.0, 5.0, 1.5, 1.0);

extension Hips on Poser {
  /// Rests the [s] hand on the side of the hip, on that body's own skin.
  void handOnHip(int s) {
    final p = this[Bone.pelvis];
    final out = p.x * s.toDouble();
    final at = p.at(s * 0.04, 0.1, 0.01);
    palm(
      s,
      at +
          out *
              (atLeast(
                    proud([Bone.pelvis, Bone.waist], at, out, r: 0.08),
                    0.03,
                  ) +
                  0.006),
      p.z - p.y * 0.5,
      out - p.z * 0.6,
      out,
    );
  }
}

Motion _sidePlank() {
  const add = 1.5;
  List<V>? toes;
  return Motion(holding, ground: true, yaw: 15, side: l, (p, d) {
    void pose(double t) {
      const legs = Build.thigh + Build.shin - 0.004;
      final len = p.trunkLength();
      final elbow = const V(0.0, 0.045, -0.02) + p.shift;
      final sh = elbow + V.up * Build.upperArm;
      final ahead = len + legs * math.cos(add * deg);
      final side = Build.shoulder - Build.hip + legs * math.sin(add * deg);
      final a =
          math.atan2(side, ahead) +
          math.asin(
            clampD(
              (sh.y - p.shift.y - 0.05) /
                  math.sqrt(ahead * ahead + side * side),
              -1.0,
              1.0,
            ),
          );
      final up = V(math.cos(a), math.sin(a), 0.0);
      final left = V(math.sin(a), -math.cos(a), 0.0);
      final mid = sh - left * Build.shoulder;
      final hips = mid - up * len;
      final ankles = [
        for (final s in sides)
          hips +
              left * (s * Build.hip) +
              (left * (-s * math.sin(add * deg)) - up * math.cos(add * deg)) *
                  legs,
      ];
      final sag = hips + left * lerp(0.1, 0.0, t);
      p.pelvisOn(Frame.along(sag, mid - sag, V.fwd));
      p.spine();
      p.head(tilt: lerp(8.0, 0.0, t));
      p.nudge(sh - p.shoulder(l));
      for (final (k, s) in sides.indexed) {
        final at = ankles[k];
        final rr = (at - p.hip(s)).len;
        final knee =
            180.0 -
            math.acos(
                  clampD(
                    (Build.thigh * Build.thigh +
                            Build.shin * Build.shin -
                            rr * rr) /
                        (2 * Build.thigh * Build.shin),
                    -1.0,
                    1.0,
                  ),
                ) /
                deg;
        final toe = toes?[s == l ? 0 : 1];
        double off(double twist, double ankle) {
          var aim = at - p.hip(s);
          for (var n = 0; n < 3; n++) {
            p.legToward(s, aim, knee: knee, ankle: ankle, twist: twist);
            aim = aim + (at - p[Bone.foot(s)].o);
          }
          return toe == null
              ? -p[Bone.foot(s)].y.dot(V.fwd)
              : (p[Bone.toes(s)].o - at - toe).len;
        }

        var twist = 0.0;
        var ankle = 0.0;
        var step = 16.0;
        for (var n = 0; n < 8; n++) {
          twist = argMin([
            twist - step,
            twist,
            twist + step,
          ], (it) => off(it, ankle));
          if (toe != null) {
            ankle = argMin([
              ankle - step,
              ankle,
              ankle + step,
            ], (it) => off(twist, it));
          }
          step /= 2;
        }
        off(twist, ankle);
      }
    }

    if (toes == null) {
      pose(1.0);
      toes = [for (final s in sides) p[Bone.toes(s)].o - p[Bone.foot(s)].o];
    }
    pose(d);
    p.palm(
      l,
      const V(0.0, 0.022, Build.forearm + 0.055) + p.shift,
      V.fwd,
      const V(0.0, -1.0, -0.4),
    );
    p.handOnHip(r);
  });
}

Motion _copenhagen() => Motion(holding, yaw: -15, side: l, (p, d) {
  final elbow = const V(0.0, 0.045, -0.02) + p.shift;
  p.pelvis(V.zero, roll: -92.0);
  p.spine(side: lerp(12.0, 0.0, d));
  p.head(tilt: lerp(-8.0, 0.0, d));
  p.nudge(elbow + V.up * Build.upperArm - p.shoulder(r));
  p.leg(l, plane: 90.0, ankle: 10.0);
  p.leg(r, raise: 18.0, plane: 0.0, knee: 20.0, ankle: 10.0);
  p.palm(
    r,
    const V(0.0, 0.022, Build.forearm + 0.055) + p.shift,
    V.fwd,
    const V(0.0, -1.0, -0.4),
  );
  p.handOnHip(l);
  final foot = p[Bone.footL].o;
  final top = p.lowest([Bone.footL, Bone.shinL]);
  final out = (foot.x - p[Bone.pelvis].o.x).sign;
  p.block(Frame.world.moved(V(foot.x, top - 0.04, foot.z)), 0.4, 0.08, 0.36);
  p.blockAt(
    foot.x + out * 0.14,
    foot.z - 0.12,
    0.08,
    top - 0.08,
    0.08,
    Tone.metal,
  );
});

Motion _plank() => Motion(holding, yaw: 60, (p, d) {
  const ball = -1.3;
  const rise = 75.0;
  const y = 0.045 + Build.upperArm;
  final ank = ankle(const V(0.0, 0.0, ball), rise);
  const legs = 0.855;
  final len = legs + p.trunkLength();
  final sh = V(
    0.0,
    y,
    ank.z + math.sqrt(len * len - (y - ank.y) * (y - ank.y)),
  );
  p.trunk(
    reach(ank, sh, legs, len - legs, V.up),
    sh,
    waist: lerp(-10.0, 0.0, d),
  );
  p.head(nod: lerp(-4.0, -10.0, d));
  for (final s in sides) {
    p.palm(
      s,
      V(s * (Build.shoulder - 0.03), 0.022, sh.z + Build.forearm + 0.055),
      V.fwd,
      V(s * 0.3, -1.0, -0.4),
    );
  }
  for (final s in sides) {
    p.plant(s, V(s * 0.1, 0.0, ball), rise: rise, knee: V.down);
  }
});

Motion _wallSit() {
  var wall = double.nan;
  return Motion(holding, (p, d) {
    void pose(double t) {
      p.pelvis(V(0.0, lerp(0.68, 0.5, t), 0.0), pitch: -2.0);
      p.spine(waist: -2.0, chest: 2.0);
      p.head(nod: 10.0);
      for (final s in sides) {
        p.plant(s, V(s * 0.15, 0.0, 0.57), out: 8.0);
      }
    }

    if (wall.isNaN) {
      var least = 0.0;
      for (final (i, t) in const [0.0, 0.5, 1.0].indexed) {
        pose(t);
        var back = double.infinity;
        p.skin([Bone.pelvis, Bone.waist, Bone.chest], (_, _, z) {
          back = math.min(back, z);
        });
        least = i == 0 ? back : math.min(least, back);
      }
      wall = least;
    }
    pose(d);
    for (final s in sides) {
      p.palmOn(s, Bone.thigh(s), 0.26, V(s * 0.6, 0.0, -1.0));
    }
    p.block(Frame.world.moved(V(0.0, 0.75, wall - 0.05)), 1.0, 1.5, 0.1);
  });
}

const _lowBars = 0.24;

Motion _lSit() => Motion(holding, balance: true, yaw: 50, (p, d) {
  const width = 0.5;
  p.shoulders(up: -0.03);
  final sh = V(0.0, _lowBars + drop(width), 0.0);
  p.trunk(
    sh - V(0.0, math.cos(8 * deg), math.sin(8 * deg)) * 0.5,
    sh,
    waist: 10.0,
    chest: 4.0,
  );
  p.head(nod: 8.0);
  p.hold(
    const V(0.0, _lowBars, 0.0),
    width,
    const V(-1.0, 0.0, 0.0),
    const V(0.15, 0.0, -1.0),
    across: false,
  );
  for (final s in sides) {
    p.leg(s, raise: lerp(80.0, 92.0, d), plane: 91.0, knee: 2.0, ankle: -30.0);
  }
  for (final s in sides) {
    final x = s * width / 2;
    p.rod(V(x, _lowBars, -0.17), V(x, _lowBars, 0.17), 0.017);
    for (final z in const [-0.13, 0.13]) {
      p.rod(V(x, 0.02, z), V(x, _lowBars, z), 0.015);
    }
    p.rod(V(x, 0.02, -0.2), V(x, 0.02, 0.2), 0.02);
  }
});

Motion _hollowHold() => Motion(holding, ground: true, yaw: 70, (p, d) {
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
    p.leg(s, raise: lerp(8.0, 18.0, d), plane: 91.0, knee: 2.0, ankle: -30.0);
  }
});

Motion _supermanHold() => Motion(holding, ground: true, yaw: 70, (p, d) {
  p.pelvis(const V(0.0, 0.12, 0.0), pitch: 90.0);
  p.spine(waist: lerp(-8.0, -14.0, d), chest: lerp(-7.0, -12.0, d));
  p.head(nod: lerp(4.0, 8.0, d));
  for (final s in sides) {
    p.arm(
      s,
      raise: lerp(166.0, 170.0, d),
      plane: 90.0,
      elbow: 6.0,
      pronate: 0.0,
    );
  }
  for (final s in sides) {
    p.leg(s, raise: lerp(-8.0, -16.0, d), plane: 91.0, knee: 2.0, ankle: -40.0);
  }
});

final Map<String, Make> holds = {
  'plank': _plank,
  'side_plank': _sidePlank,
  'wall_sit': _wallSit,
  'l_sit': _lSit,
  'hollow_hold': _hollowHold,
  'superman_hold': _supermanHold,
  'copenhagen_side_plank': _copenhagen,
};
