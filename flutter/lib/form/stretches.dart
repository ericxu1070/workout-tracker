import 'dart:math' as math;

import 'body.dart';
import 'mobility.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

/// A stretch eases in, holds, eases out and rests, slowly enough to follow
/// while the player is paused.
const holdTempo = Tempo(2.5, 2.0, 2.0, 1.0);

Motion stretch(
  PoseAt build, {
  bool balance = false,
  bool ground = false,
  double? yaw,
}) => Motion(holdTempo, build, balance: balance, ground: ground, yaw: yaw);

/// The knee joint's height kneeling on the floor.
const knee = 0.056;

/// The hips' midpoint over knees [width] apart kneeling at [z], the thighs
/// [lean] degrees back from upright.
V kneeling(double width, double z, double lean) {
  final out = width / 2 - Build.hip;
  final r = math.sqrt(Build.thigh * Build.thigh - out * out);
  return V(0.0, knee + r * math.cos(lean * deg), z - r * math.sin(lean * deg));
}

/// The forward pitch about the hips at [hip] that brings [p], posed with the
/// pelvis upright, to height [y].
double pitchTo(V hip, V p, double y) {
  final v = p - hip;
  return (math.acos(
            clampD((y - hip.y) / math.sqrt(v.y * v.y + v.z * v.z), -1.0, 1.0),
          ) -
          math.atan2(v.z, v.y)) /
      deg;
}

extension Floor on Poser {
  /// Pitches the trunk up from hips at [hip] so the shoulders land [arm]
  /// from the wrists at [wrists].
  void bridge(
    V hip,
    V wrists,
    double arm, {
    double waist = 0.0,
    double chest = 0.0,
    double side = 0.0,
    V pole = V.up,
  }) {
    pelvis(V.zero);
    spine(waist: waist, chest: chest, side: side);
    final q = shouldersAt - this[Bone.pelvis].o;
    final sh = reach(
      V(0.0, hip.y, hip.z),
      V(0.0, wrists.y, wrists.z),
      math.sqrt(q.y * q.y + q.z * q.z),
      arm,
      pole,
    );
    trunk(
      hip,
      V(hip.x + q.x, sh.y, sh.z),
      waist: waist,
      chest: chest,
      side: side,
    );
  }

  /// The [s] palm flat on the floor along [dir] from its shoulder, [arm]
  /// from it, the elbow toward [elbow].
  void reachFloor(int s, V dir, double arm, V elbow) {
    final sh = shoulder(s);
    final u = dir.across(V.up).unit();
    var floor = 0.0;
    var last = 0.0;
    var was = 0.0;
    for (var k = 0; k < 6; k++) {
      final down = sh.y - floor - 0.022;
      final wrist =
          V(sh.x, floor + 0.022, sh.z) +
          u * math.sqrt(math.max(0.0, arm * arm - down * down));
      palm(s, wrist + u * 0.075 - const V(0.0, 0.022, 0.0), u, elbow);
      final lo = lowest([Bone.forearm(s)]);
      if (lo > -0.0002) return;
      final gain = k == 0 ? 1.0 : clampD((lo - last) / (floor - was), 0.2, 1.0);
      last = lo;
      was = floor;
      floor -= lo / gain;
    }
  }

  /// The [s] fist resting on the floor at [at], on its knuckles.
  void fistOnFloor(int s, V at, V elbow, V palm) {
    grip(s, at, elbow, palm);
    final it = lowest([Bone.hand(s)]);
    if (it < 0) grip(s, at - V(0.0, it, 0.0), elbow, palm);
  }

  /// Sits on the floor, the pelvis tipped [pitch] forward.
  void sit(
    double pitch, {
    double waist = 0.0,
    double chest = 0.0,
    double twist = 0.0,
  }) {
    pelvis(const V(0.0, 0.2, 0.0), pitch: pitch);
    spine(waist: waist, chest: chest, twist: twist);
    rest(0.0, [Bone.pelvis]);
  }

  /// The [s] leg straight out ahead, lowered until it rests on the floor.
  void outstretched(int s, double pitch, double ankle) => lower(
    s,
    88.0 + pitch,
    2,
    (it) => leg(s, raise: it, knee: 4.0, ankle: ankle),
  );

  /// Swings the [s] leg, posed by [leg] at a raise, down from [raise] until
  /// its shin and foot rest on the floor.
  void lower(int s, double raise, int steps, void Function(double) leg) {
    var r = raise;
    for (var k = 0; k < 12; k++) {
      leg(r);
      final lo = lowest([Bone.shin(s), Bone.foot(s)]);
      if (k >= steps && lo.abs() < 0.0002) return;
      r -= math.asin(clampD(lo / 0.9, -1.0, 1.0)) / deg;
    }
    leg(r);
  }

  /// On the back, arms wide, the knees rolled [fall] degrees down to the
  /// right; [a] crosses the top knee over and turns the head away.
  void supineTwist(double fall, double a) {
    var tip = 0.0;
    void lie() {
      pelvisOn(
        Frame.world
            .moved(const V(0.0, 0.3, 0.0))
            .bend(-90.0 - tip)
            .twist(-fall),
      );
      spine(twist: clampD(fall, -58.0, 58.0));
    }

    for (var k = 0; k < 2; k++) {
      lie();
      tip += (lowest([Bone.chest]) - lowest([Bone.pelvis])) / 0.0065;
    }
    lie();
    head(nod: 10.0, turn: 40 * a);
    rest(0.0);
    final top = a >= 0 ? l : r;
    for (final s in sides) {
      final k = (s == top ? 34.0 : 26.0) * a;
      leg(
        s,
        raise: 92.0,
        plane: 90.0 + s * k,
        twist: -s * k,
        knee: 95.0,
        ankle: -20.0,
      );
      reachFloor(s, V(s * 1.0, 0.0, 0.0), 0.545, const V(0.0, -0.2, 1.0));
    }
  }

  /// On the left side, the bottom upper arm [arm] degrees from the body and
  /// the forearm turned [turn] degrees down by the top hand.
  void sleeper(double turn, double arm) {
    pelvis(const V(0.0, 0.3, 0.0), roll: 90.0);
    spine(chest: 6.0, side: -12.0);
    final a = V(-math.cos(arm * deg), 0.0, math.sin(arm * deg));
    final w = a.cross(V.up);
    final q = turn * deg;
    final fore = V.up * math.cos(q) + w * math.sin(q);
    final back = V.up * math.sin(q) - w * math.cos(q);
    void underneath() {
      final wrist = shoulder(l) + a * Build.upperArm + fore * Build.forearm;
      palm(l, wrist + fore * 0.075 - back * 0.022, fore, a, back);
      leg(l, raise: 50.0, knee: 75.0);
    }

    underneath();
    rest(0.0, [
      ...Bone.trunk,
      Bone.armL,
      Bone.forearmL,
      Bone.thighL,
      Bone.shinL,
      Bone.footL,
    ]);
    underneath();
    palm(
      r,
      this[Bone.forearmL].at(0.0, 0.2, 0.0) + back * 0.025,
      a,
      const V(0.0, 1.0, 0.5),
      back,
    );
    leg(r, raise: 50.0, plane: 96.5, knee: 75.0);
    final head = this[Bone.head].at(0.0, 0.05, 0.0);
    var under = double.negativeInfinity;
    skin([Bone.armL, Bone.forearmL, Bone.handL], (x, _, _) {
      under = math.max(under, x);
    });
    final near = under + 0.01;
    final far = math.max(head.x + 0.14, near + 0.12);
    blockAt((near + far) / 2, head.z, far - near, lowest([Bone.head]), 0.4);
  }
}

final Map<String, Make> _kneeling = {
  'upper_back_cat': () => stretch(yaw: 55, (p, d) {
    p.shoulders(fwd: 0.035 * d);
    p.bridge(
      kneeling(0.2, 0.0, 0.0),
      const V(0.0, 0.022, 0.5),
      0.54,
      waist: 24 * d,
      chest: lerp(-4.0, 28.0, d),
    );
    p.head(nod: lerp(-5.0, 45.0, d));
    for (final s in sides) {
      p.kneel(s, V(s * 0.1, knee, 0.0));
      p.palm(s, V(s * 0.19, 0.0, 0.575), V.fwd, V(s * 0.4, 0.2, -1.0));
    }
  }),
  'upper_back_thread_needle': () => stretch((p, d) {
    final hip = kneeling(0.2, 0.0, 0.0);
    final twist = -58 * d;
    p.pelvis(hip);
    p.spine(waist: 6 * d, chest: 4 * d, twist: twist);
    p.pelvis(hip, pitch: pitchTo(hip, p.shoulder(l), lerp(0.562, 0.065, d)));
    p.spine(waist: 6 * d, chest: 4 * d, twist: twist);
    p.head(nod: 10 * d, tilt: -35 * d);
    for (final s in sides) {
      p.kneel(s, V(s * 0.1, knee, 0.0));
    }
    final fingers = lerpV(V.fwd, const V(-1.0, 0.0, 0.0), d).unit();
    final roll = 180 * d * deg;
    final n = V.up.turn(fingers, -180 * d);
    final half = 0.044 * math.sin(roll);
    final face = lerp(0.022, 0.012, d) * math.cos(roll);
    final at =
        lerpV(const V(0.19, 0.0, 0.575), const V(-0.45, 0.0, 0.5), d) +
        V.up * (math.sqrt(half * half + face * face) - n.y * 0.022);
    p.palm(l, at, fingers, const V(0.3, 1.0, -0.5), n);
    final it = p.lowest([Bone.handL]);
    if (it < 0) p.palm(l, at - V.up * it, fingers, const V(0.3, 1.0, -0.5), n);
    p.palm(r, const V(-0.19, 0.0, 0.575), V.fwd, const V(-0.6, 0.6, -0.4));
  }),
  'lats_childs_pose': () => stretch((p, d) {
    final sink = phase(d, 0.0, 0.7);
    final hip = kneeling(0.48, 0.0, 64 * sink);
    p.bridge(
      hip,
      const V(0.0, 0.022, 0.62),
      0.52,
      waist: 12 * sink,
      chest: 8 * sink,
      side: -15 * phase(d, 0.4, 1.0),
    );
    p.head(nod: -12 * sink);
    final walk = V.fwd.turn(V.up, -25 * phase(d, 0.4, 1.0));
    for (final s in sides) {
      p.kneel(s, V(s * 0.24, knee, 0.0), ahead: V(s * 0.325, 0.0, 0.946));
      p.reachFloor(s, walk, 0.53, V(s * 0.5, 0.6, -0.4));
    }
  }),
  'ankles_plantar_sit': () => stretch((p, d) {
    p.pelvis(kneeling(0.2, 0.0, 66 * d), pitch: 5 * d);
    p.spine(waist: -6.0, chest: 3.0);
    for (final s in sides) {
      p.kneel(s, V(s * 0.1, knee, 0.0));
      p.palmOn(s, Bone.thigh(s), lerp(0.2, 0.26, d), V(s * 0.6, 0.0, -1.0));
    }
  }),
  'quads_kneeling_lean': () => stretch((p, d) {
    final lean = 35 * d;
    p.pelvis(kneeling(0.2, 0.0, lean), pitch: -lean);
    p.spine(waist: -4.0, chest: 2.0);
    p.head(nod: 20 * d);
    for (final s in sides) {
      p.kneel(s, V(s * 0.1, knee, 0.0));
      p.arm(s, raise: lerp(5.0, 90.0 - lean, d), plane: 85.0, elbow: 8.0);
    }
  }),
};

final Map<String, Make> _lunges = {
  'hips_pigeon': () => stretch((p, d) {
    final fold = phase(d, 0.15, 1.0);
    const h = 0.13;
    p.bridge(
      const V(0.0, h, 0.0),
      V(0.0, 0.022, lerp(0.5, 0.8, fold)),
      lerp(0.545, 0.5, fold),
      waist: lerp(-10.0, 14.0, fold),
      chest: 12 * fold,
    );
    p.head(nod: 25 * fold);
    final hipL = p.hip(l);
    final kn = V(
      0.24,
      0.055,
      hipL.z + math.sqrt(sq(Build.thigh) - sq(0.24 - hipL.x) - sq(h - 0.055)),
    );
    final across = V(-math.cos(20 * deg), 0.0, -math.sin(20 * deg));
    final heel =
        V(kn.x, 0.047, kn.z) + across * math.sqrt(sq(Build.shin) - sq(0.008));
    final toes = V(across.z, 0.0, -across.x);
    p.plant(
      l,
      heel - ankle(V.zero, 0.0, toes, -across),
      ground: -across,
      ahead: toes,
      knee: kn - hipL,
    );
    final hipR = p.hip(r);
    p.kneel(
      r,
      V(
        hipR.x - 0.02,
        knee,
        hipR.z - math.sqrt(sq(Build.thigh) - sq(0.02) - sq(h - knee)),
      ),
    );
    for (final s in sides) {
      p.palm(
        s,
        V(s * 0.2, 0.0, lerp(0.575, 0.875, fold)),
        V.fwd,
        V(s * 0.6, 0.3, -1.0),
      );
    }
  }),
  'hips_lizard': () => stretch((p, d) {
    p.bridge(
      kneeling(0.2, -0.3, -lerp(30.0, 63.0, d)),
      const V(0.0, 0.022, 0.48),
      0.53,
      waist: 14.0,
      chest: 4.0,
    );
    p.head(nod: -10.0);
    p.kneel(r, const V(-0.1, knee, -0.3));
    p.plant(l, const V(0.3, 0.0, 0.56), out: 20.0);
    p.palm(l, const V(0.06, 0.0, 0.555), V.fwd, const V(0.3, 0.3, -1.0));
    p.palm(r, const V(-0.22, 0.0, 0.555), V.fwd, const V(-0.3, 0.3, -1.0));
  }),
  'ankles_kneeling_dorsi': () => stretch((p, d) {
    const ball = V(0.1, 0.0, 0.57);
    final lean = 32 * d * deg;
    final front =
        ankle(ball, 0.0) + V(0.0, math.cos(lean), math.sin(lean)) * Build.shin;
    const back = V(-0.1, knee, 0.0);
    final rr = math.sqrt(sq(Build.thigh) - sq(0.01));
    p.pelvis(
      reach(V(0.0, back.y, back.z), V(0.0, front.y, front.z), rr, rr, V.up),
      pitch: 10 * d,
    );
    p.spine(waist: -4.0, chest: 2.0);
    p.head(nod: 12 * d);
    p.kneel(r, back);
    p.plant(l, ball, knee: front - p.hip(l));
    p.palmOn(l, Bone.thighL, 0.36, const V(1.0, 0.0, -0.5));
    p.palmOnHand(r, const V(-1.0, -0.2, 0.3), under: [Bone.thighL]);
  }),
  'quads_couch': () => stretch((p, d) {
    final back = lerp(28.0, 36.0, d);
    final tilt = lerp(16.0, 2.0, d);
    p.pelvis(
      V(
        0.0,
        knee + Build.thigh * math.cos(back * deg),
        Build.thigh * math.sin(back * deg),
      ),
      pitch: tilt,
    );
    p.spine(waist: lerp(6.0, 4.0, d), chest: lerp(6.0, 2.0, d));
    p.head(nod: lerp(8.0, 0.0, d));
    p.leg(l, raise: tilt - back, knee: 180 - back);
    p.plant(r, const V(-0.12, 0.0, 0.8), out: 5.0);
    p.palmOn(r, Bone.thighR, 0.34, const V(-0.6, 0.0, -1.0));
    p.palmOnHand(l, const V(0.6, 0.0, -1.0), under: [Bone.thighR]);
    p.blockAt(0.0, -0.305, 0.8, p.lowest([Bone.footL, Bone.toesL]), 0.5);
  }),
  'calves_wall_drive': () => stretch(yaw: 65, (p, d) {
    final lean = lerp(14.0, 24.0, d);
    const ball = V(0.1, 0.0, -0.55);
    p.pelvis(
      ankle(ball, 0.0) +
          V(0.0, math.cos(lean * deg), math.sin(lean * deg)) * 0.859 -
          const V(Build.hip, 0.0, 0.0),
      pitch: 0.7 * lean,
    );
    p.spine(waist: 2.0, chest: 2.0);
    p.head(nod: 5.0);
    p.plant(l, ball);
    p.plant(r, const V(-0.12, 0.0, -0.15), out: 5.0);
    for (final s in sides) {
      p.palm(s, V(s * 0.2, 1.25, 0.1), V.up, V(s * 1.0, -1.0, -0.5), V.back);
    }
    p.blockAt(0.0, 0.15, 0.6, 1.8, 0.1);
  }),
  'calves_heel_drop': () => stretch(balance: true, (p, d) {
    final rise = -26 * d;
    p.pelvis(V(0.0, 0.07 + stand + ankle(V.zero, rise).y - Build.ankle, 0.0));
    p.spine(waist: -4.0, chest: 2.0);
    p.plant(l, const V(0.1, 0.1, 0.1), out: 6.0, rise: rise, edge: true);
    p.leg(r, raise: 10.0, knee: 75.0, ankle: -20.0);
    p.grip(
      l,
      const V(0.42, 1.1, 0.15),
      const V(0.4, -1.0, -0.6),
      const V(-0.5, 0.0, 1.0),
    );
    p.blockAt(0.0, 0.23, 0.7, 0.1, 0.3);
    p.rod(const V(0.42, 0.0, 0.15), const V(0.42, 1.18, 0.15), 0.018);
  }),
};

final Map<String, Make> _standing = {
  'hamstrings_standing_fold': () => stretch(balance: true, (p, d) {
    final hinge = 72 * phase(d, 0.0, 0.8);
    final hang = phase(d, 0.2, 1.0);
    p.pelvis(V(0.0, stand - 0.05 * d, 0.0), pitch: hinge);
    p.spine(waist: 26 * hang, chest: 18 * hang);
    p.head(nod: 25 * hang);
    p.feet(width: 0.24, out: 6.0);
    for (final s in sides) {
      p.arm(s, raise: hinge + 44 * hang, plane: 92.0, elbow: 12 * d);
    }
  }),
  'quads_standing': () => stretch(balance: true, (p, d) {
    final tuck = 6 * d;
    p.pelvis(const V(0.0, stand, 0.0), pitch: -tuck);
    p.spine(waist: 4 * d, chest: -2.0);
    p.shoulders(up: -0.015, side: l);
    p.plant(r, const V(-0.11, 0.0, 0.1), out: 6.0);
    p.leg(l, raise: -8 * d - tuck, knee: lerp(150.0, 153.0, d), ankle: -55.0);
    final foot = p[Bone.footL];
    p.grip(l, foot.at(0.0, 0.0, 0.03), const V(1.0, -0.5, -0.3), -foot.z);
    p.arm(r, raise: 45.0, plane: 30.0, elbow: 10.0);
  }),
  'upper_back_eagle': () => stretch(balance: true, yaw: 75, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine(waist: 3 * d, chest: 12 * d);
    p.head(nod: 14 * d);
    p.shoulders(fwd: 0.04 + 0.035 * d);
    p.feet();
    final sh = p.shoulder(l);
    final y = sh.y - 0.06 + 0.08 * d;
    final elbow = V(
      -0.02,
      y,
      sh.z + math.sqrt(sq(Build.upperArm) - sq(-0.02 - sh.x) - sq(y - sh.y)),
    );
    final wrist =
        elbow +
        V(0.02, math.sqrt(sq(Build.forearm) - sq(0.02) - sq(0.025)), 0.025);
    final up = (wrist - elbow).across(const V(0.0, 0.0, 1.0)).unit();
    const back = V(0.0, 0.0, -1.0);
    p.palm(l, wrist + up * 0.075 - back * 0.022, up, elbow - sh, back);
    p.palm(
      r,
      wrist + const V(0.0, 0.1, -0.035) + up * 0.075 + back * 0.022,
      up,
      V(0.04, y + 0.08, elbow.z - 0.05) - p.shoulder(r),
      -back,
    );
  }),
  'chest_doorway': () => stretch(yaw: 125, (p, d) {
    p.pelvis(V(0.0, stand - 0.02, 0.02 + 0.12 * d), pitch: 4 * d);
    p.spine(waist: -3 * d, chest: -4 * d, twist: -10 * d);
    p.head(turn: -8 * d);
    const post = V(0.455, 0.0, 0.025);
    final sh = p.shoulder(l);
    p.nudge(
      V(
        post.x - math.sqrt(sq(Build.upperArm) - sq(sh.z - post.z)) - sh.x,
        0.0,
        0.0,
      ),
    );
    p.plant(l, const V(0.1, 0.0, 0.0), out: 8.0, rise: 14 * d);
    p.plant(r, const V(-0.12, 0.0, 0.34), out: 6.0);
    final elbow = V(post.x, sh.y, post.z);
    final wrist =
        elbow + V(0.0, math.sqrt(sq(Build.forearm) - sq(0.013)), 0.013);
    p.palm(
      l,
      wrist + const V(0.0, 0.075, 0.022),
      V.up,
      elbow - p.shoulder(l),
      V.back,
    );
    var face = 0.0;
    p.skin([Bone.armL, Bone.forearmL, Bone.handL], (_, _, z) {
      face = math.max(face, z);
    });
    p.block(Frame.world.moved(V(0.47, 1.03, face + 0.06)), 0.1, 2.06, 0.12);
    p.block(Frame.world.moved(V(-0.52, 1.03, face + 0.06)), 0.1, 2.06, 0.12);
    p.block(Frame.world.moved(V(-0.025, 2.1, face + 0.06)), 1.09, 0.08, 0.12);
  }),
  'chest_behind_back_clasp': () => stretch(balance: true, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine(waist: -4 * d, chest: -10 * d);
    p.head(nod: -8 * d);
    p.shoulders(fwd: -0.03 * d);
    p.feet();
    for (final s in sides) {
      p.grip(
        s,
        V(s * 0.025, lerp(0.88, 0.97, d), lerp(-0.14, -0.36, d)),
        V(s * 1.0, 0.0, -0.4),
        V(-s * 1.0, 0.0, 0.0),
      );
    }
  }),
  'shoulders_cross_body': () => stretch(balance: true, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine();
    p.head(turn: 10 * d);
    p.feet();
    p.shoulders(fwd: 0.025 * d, side: l);
    p.arm(l, raise: 82.0, plane: lerp(135.0, 155.0, d), elbow: 6.0);
    final upper = p[Bone.armL];
    final n = V.fwd.across(upper.y).unit();
    final c = upper.at(0.0, 0.24, 0.0);
    p.palm(
      r,
      c + n * atLeast(p.proud([Bone.armL], c, n, r: 0.06), 0.03),
      V.up.across(n),
      const V(-1.0, -1.0, 0.0),
      n,
    );
  }),
  'shoulders_overhead_triceps': () => stretch(balance: true, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine(chest: -3 * d);
    p.head(nod: 16.0, tilt: -16.0);
    p.feet();
    final chest = p[Bone.chest];
    p.palm(
      l,
      chest.at(0.0, lerp(0.22, 0.14, d), -0.1),
      -chest.y,
      chest.y,
      -chest.z,
    );
    p.palm(
      r,
      p[Bone.armL].at(0.0, Build.upperArm + 0.04, 0.0),
      V.left,
      const V(-1.0, 0.0, 0.6),
    );
  }),
  'lats_side_bend': () => stretch(balance: true, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine(chest: -2.0, side: -30 * d);
    p.head(tilt: -6 * d);
    p.shoulders(up: 0.02);
    p.feet(width: 0.3);
    final chest = p[Bone.chest];
    for (final s in sides) {
      p.grip(
        s,
        chest.at(s * 0.026, 0.8, -0.03),
        chest.x * s.toDouble(),
        chest.x * -s.toDouble(),
      );
    }
  }),
};

final Map<String, Make> _floor = {
  'hamstrings_downward_dog': () => stretch((p, d) {
    final y = lerp(0.72, 0.77, d);
    p.bridge(
      V(0.0, y, 0.76 - math.sqrt(sq(lerp(1.047, 1.053, d)) - sq(y - 0.022))),
      const V(0.0, 0.022, 0.76),
      0.545,
      chest: -5.0,
      pole: V.down,
    );
    for (final s in sides) {
      p.palm(s, V(s * 0.2, 0.0, 0.835), V.fwd, V(s * 0.6, 0.0, -1.0));
      p.plant(s, V(s * 0.1, 0.0, -0.35), rise: lerp(20.0, 3.0, d));
    }
  }),
  'hamstrings_seated_single': () => stretch((p, d) {
    final pitch = lerp(8.0, 32.0, d);
    p.sit(pitch, waist: 14 * d, chest: lerp(4.0, 14.0, d));
    p.head(nod: lerp(4.0, 18.0, d));
    p.outstretched(l, pitch, 12.0);
    p.plant(
      r,
      const V(-0.02, 0.05, 0.31),
      ground: const V(-1.0, 0.0, 0.0),
      knee: const V(-1.0, 0.05, 0.2),
    );
    final hip = p.hip(l);
    final leg = p[Bone.footL].o - hip;
    final t = lerp(0.45, 0.92, d);
    final n = const V(-0.45, 0.89, 0.0).across(leg.unit()).unit();
    final c = hip + leg * t;
    const under = [Bone.thighL, Bone.shinL, Bone.footL];
    p.palm(
      r,
      c + n * atLeast(p.proud(under, c, n, r: 0.08), 0.03),
      leg,
      const V(-1.0, -0.3, 0.0),
      n,
    );
    p.palmOnHand(l, const V(1.0, -0.3, 0.0), under: under);
  }),
  'hips_butterfly': () => stretch((p, d) {
    p.sit(lerp(8.0, 30.0, d), waist: 14 * d, chest: lerp(4.0, 14.0, d));
    p.head(nod: 14 * d);
    for (final s in sides) {
      p.plant(
        s,
        V(s * 0.012, 0.05, 0.34),
        ground: V(s * 1.0, 0.0, 0.0),
        knee: V(s * 1.0, 0.3, 0.0),
      );
      p.grip(
        s,
        V(s * 0.07, 0.07, 0.38),
        V(s * 1.0, -0.2, -0.3),
        V(-s * 1.0, -0.5, 0.0),
      );
    }
  }),
  'spine_seated_twist': () => stretch((p, d) {
    p.sit(-4.0, waist: 8.0, chest: -2.0, twist: lerp(10.0, 55.0, d));
    p.head(turn: lerp(10.0, 45.0, d));
    p.outstretched(r, 4.0, -25.0);
    p.plant(l, const V(-0.23, 0.0, 0.55), knee: const V(-0.25, 0.8, 0.5));
    p.grip(
      r,
      p[Bone.shinL].o + const V(0.08, -0.02, 0.0),
      const V(-0.3, -0.5, 1.0),
      const V(-1.0, 0.0, 0.0),
    );
    p.fistOnFloor(
      l,
      const V(0.16, 0.045, -0.24),
      const V(0.5, 0.0, -1.0),
      const V(-1.0, 0.0, 0.3),
    );
  }),
  'spine_supine_twist': () =>
      stretch((p, d) => p.supineTwist(lerp(8.0, 62.0, d), d)),
  'spine_cobra': () => stretch((p, d) {
    p.pelvis(const V(0.0, 0.3, 0.0), pitch: 90.0);
    p.spine(waist: lerp(-8.0, -28.0, d), chest: -18 * d);
    p.head(nod: lerp(4.0, -10.0, d));
    p.rest(0.0, [Bone.pelvis, Bone.waist, Bone.chest, Bone.head]);
    for (final s in sides) {
      p.leg(s, raise: 2.0, ankle: -70.0);
      p.palm(s, V(s * 0.25, 0.0, 0.5), V.fwd, V(s * 0.3, 0.3, -1.0));
    }
  }),
  'shoulders_sleeper': () =>
      stretch((p, d) => p.sleeper(lerp(10.0, 58.0, d), 90.0)),
};

final Map<String, Make> stretches = {
  ..._kneeling,
  ..._lunges,
  ..._standing,
  ..._floor,
  ...mobility,
  ...limber,
};
