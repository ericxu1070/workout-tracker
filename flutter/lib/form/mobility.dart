import 'dart:math' as math;

import 'body.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';
import 'stretches.dart';

/// A foam roller's radius.
const _roller = 0.075;

/// Slow, even passes back and forth over a roller or ball.
const _rolling = Tempo(1.8, 0.2, 1.8, 0.2);

extension Legs on Poser {
  /// Bends the [s] leg so its ankle lands on [ankle], the knee toward [pole]
  /// and the foot [foot] degrees up from square.
  void legTo(int s, V ankle, V pole, {double foot = -20.0}) {
    final h = hip(s);
    final k = reach(h, ankle, Build.thigh, Build.shin, pole);
    final bend =
        math.acos(clampD((k - h).unit().dot((ankle - k).unit()), -1.0, 1.0)) /
        deg;
    double miss(double t) {
      legToward(s, k - h, knee: bend, ankle: foot, twist: t);
      return (this[Bone.foot(s)].o - ankle).len;
    }

    var best = argMin([
      for (var t = -180; t <= 180; t += 10) t.toDouble(),
    ], miss);
    var step = 5.0;
    for (var n = 0; n < 8; n++) {
      best = argMin([best - step, best, best + step], miss);
      step /= 2;
    }
    miss(best);
  }

  /// Points the [s] leg along [dir], bent as given.
  void legToward(
    int s,
    V dir, {
    double knee = 0.0,
    double ankle = 0.0,
    double twist = 0.0,
  }) {
    final p = this[Bone.pelvis];
    final b = V(dir.dot(p.x), dir.dot(p.y), dir.dot(p.z)).unit();
    leg(
      s,
      raise: math.acos(-b.y) / deg,
      plane: math.atan2(b.z, s * b.x) / deg,
      twist: twist,
      knee: knee,
      ankle: ankle,
    );
  }

  void _roll(V c, V axis, [double half = 0.3]) =>
      rod(c - axis * half, c + axis * half, _roller, Tone.pad);

  /// Arms swept out to the sides and up, [raise] degrees.
  void _sweepUp(int s, double raise) {
    final up = phase(raise, 60.0, 180.0);
    arm(
      s,
      raise: raise,
      plane: lerp(10.0, 6.0, up),
      twist: 90 * up,
      elbow: 4.0,
      pronate: lerp(90.0, 0.0, up),
    );
  }
}

Motion _legsUpWall() {
  var wall = double.nan;
  return stretch((p, d) {
    p.pelvis(const V(0.0, 0.3, 0.0), pitch: -90.0);
    p.spine(waist: -4.0, chest: 2.0);
    p.head(nod: 8.0);
    p.rest(0.0);
    void legs(double t) {
      for (final s in sides) {
        p.leg(
          s,
          raise: lerp(115.0, 86.0, t),
          plane: 91.0,
          knee: lerp(59.0, 3.0, t),
          ankle: lerp(-50.0, -5.0, t),
        );
      }
    }

    if (wall.isNaN) {
      var most = 0.0;
      for (final (i, t) in const [0.0, 0.25, 0.5, 0.75, 1.0].indexed) {
        legs(t);
        var far = 0.0;
        p.skin([
          Bone.shinL,
          Bone.shinR,
          Bone.footL,
          Bone.footR,
          Bone.toesL,
          Bone.toesR,
          Bone.thighL,
          Bone.thighR,
          Bone.pelvis,
        ], (_, _, z) => far = math.max(far, z));
        most = i == 0 ? far : math.max(most, far);
      }
      wall = most;
    }
    legs(d);
    for (final s in sides) {
      p.reachFloor(s, V(s * 0.8, 0.0, -0.6), 0.53, const V(0.0, -0.2, 1.0));
    }
    p.block(Frame.world.moved(V(0.0, 0.7, wall + 0.05)), 1.2, 1.4, 0.1);
  });
}

Motion _foamRollRear() {
  double? found;
  var turn = 0.0;
  var spot = V.zero;
  return Motion(_rolling, yaw: 20, (p, d) {
    void reachDown() {
      final bottom = p.shoulder(l);
      p.grip(
        l,
        bottom +
            V(
              math.sqrt(sq(Build.arm - 0.01) - sq(bottom.y - 0.05)),
              0.05 - bottom.y,
              0.0,
            ),
        V.up,
        V.fwd,
      );
    }

    void lie(double roll, double slide) {
      p.pelvisOn(Frame.world.moved(V(slide, 0.3, 0.0)).tilt(roll).twist(-20.0));
      p.spine(side: -6.0, twist: turn);
      p.head(tilt: 20.0);
      reachDown();
    }

    V seat(double roll, double slide) {
      lie(roll, 0.0);
      final lift = 2 * _roller - p.lowest([Bone.chest]);
      final pit = p.shoulder(l) + const V(-0.07, 0.0, 0.0);
      lie(roll, slide);
      p.nudge(V(0.0, lift, 0.0));
      return pit;
    }

    const near = V(0.26, 0.0, 0.32);
    const far = V(0.42, 0.0, 0.2);
    const fingers = V(1.0, 0.0, 0.3);
    V wrist(V at) => at + const V(0.0, 0.022, 0.0) - fingers.unit() * 0.075;
    var roll = found;
    if (roll == null) {
      var lo = 60.0;
      var hi = 90.0;
      for (var k = 0; k < 16; k++) {
        final mid = (lo + hi) / 2;
        lie(mid, 0.0);
        p.rest(2 * _roller, [Bone.chest]);
        if (p.lowest([Bone.pelvis, Bone.waist]) > 0.005) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final at = (lo + hi) / 2;
      roll = at;
      lo = -60.0;
      hi = 0.0;
      for (var k = 0; k < 16; k++) {
        turn = (lo + hi) / 2;
        var most = 0.0;
        for (final (i, slide) in const [-0.045, 0.045].indexed) {
          seat(at, slide);
          final len = (wrist(near) - p.shoulder(r)).len;
          most = i == 0 ? len : math.max(most, len);
        }
        if (most > Build.upperArm + Build.forearm - 0.002) {
          hi = turn;
        } else {
          lo = turn;
        }
      }
      turn = lo;
      bool short(double u) {
        for (final slide in const [-0.045, 0.045]) {
          seat(at, slide);
          if ((wrist(lerpV(near, far, u)) - p.shoulder(r)).len >
              Build.upperArm + Build.forearm - 0.002) {
            return true;
          }
        }
        return false;
      }

      var a = 0.0;
      var b = 1.0;
      if (short(a)) {
        for (var k = 0; k < 12; k++) {
          final u = (a + b) / 2;
          if (short(u)) {
            a = u;
          } else {
            b = u;
          }
        }
      } else {
        b = 0.0;
      }
      spot = lerpV(near, far, b);
      found = at;
    }
    final pit = seat(roll, lerp(-0.045, 0.045, d));
    reachDown();
    p.leg(l, raise: 8.0, knee: 8.0);
    p.palm(r, spot, fingers, const V(0.3, 1.0, 0.3));
    p.plant(
      r,
      const V(-0.36, 0.0, 0.3),
      out: 30.0,
      knee: const V(0.0, 0.6, 1.0),
    );
    p._roll(V(pit.x, _roller, pit.z - 0.08), V.fwd, 0.2);
  });
}

final Map<String, Make> mobility = {
  'hamstrings_legs_up_wall': _legsUpWall,
  'shoulders_backbend': () => stretch(balance: true, yaw: 25, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0), pitch: -2 * d);
    p.spine(waist: 2.0, chest: -4 * d);
    p.head(nod: 4 * d);
    p.shoulders(up: 0.025);
    p.feet(width: 0.22);
    for (final s in sides) {
      p.arm(
        s,
        raise: lerp(160.0, 198.0, d),
        plane: 82.0,
        elbow: 4.0,
        pronate: 20.0,
      );
    }
  }),
  'spine_standing_backbend': () => stretch(balance: true, (p, d) {
    p.pelvis(V(0.0, stand - 0.04 * d, 0.0), pitch: -6 * d);
    p.spine(waist: -8 * d, chest: -26 * d);
    p.head(nod: -18 * d);
    p.feet(width: 0.26);
    final chest = p[Bone.chest];
    for (final s in sides) {
      p.palm(
        s,
        chest.at(s * 0.07, 0.2, -0.1),
        -chest.y,
        chest.y + chest.x * (s * 0.4),
        -chest.z,
      );
    }
  }),
  'shoulders_rear_hand_clasp': () => stretch(balance: true, (p, d) {
    p.pelvis(const V(0.0, stand, 0.0));
    p.spine(chest: -2.0);
    p.head(nod: 4.0);
    p.feet();
    final chest = p[Bone.chest];
    final low = chest.at(0.0, lerp(-0.04, 0.06, d), -0.17);
    final high = chest.at(-0.02, lerp(0.42, 0.5, d), -0.13);
    p.grip(l, low, const V(1.0, -0.4, -0.6), V.back);
    p.grip(r, high, const V(-0.3, 1.0, 0.4), V.fwd);
    p.rod(low - V.up * 0.08, high + V.up * 0.08, 0.014, Tone.pad);
  }),
  'shoulders_wall_wrist_biceps': () => stretch(balance: true, yaw: -40, (p, d) {
    void turnTo(double t) {
      p.pelvis(const V(0.0, stand, 0.0), yaw: -12 * t);
      p.spine(twist: -28 * t);
      p.head(turn: -30 * t);
    }

    turnTo(1.0);
    final wrist = p.shoulder(l) + const V(0.545, 0.0, -0.06);
    turnTo(d);
    p.feet();
    p.palm(
      l,
      wrist + const V(0.022, 0.0, -0.075),
      V.back,
      const V(0.0, -1.0, 0.0),
      const V(-1.0, 0.0, 0.0),
    );
    p.block(Frame.world.moved(V(wrist.x + 0.072, 1.0, 0.0)), 0.1, 2.0, 1.2);
  }),
  'hamstrings_one_leg_pike': () => stretch((p, d) {
    final pitch = lerp(8.0, 42.0, d);
    p.pelvis(const V(0.0, stand, 0.0), pitch: pitch);
    p.spine(waist: 4 * d, chest: 2.0);
    p.head(nod: 10 * d);
    p.plant(r, const V(-0.1, 0.0, 0.1), out: 6.0);
    var raise = 70.0 + pitch;
    for (var k = 0; k < 3; k++) {
      p.leg(l, raise: raise, knee: 3.0, ankle: 15.0);
      raise -=
          math.asin(
            clampD(
              (p.lowest([Bone.shinL, Bone.footL]) - 0.45) / 0.86,
              -1.0,
              1.0,
            ),
          ) /
          deg;
    }
    p.leg(l, raise: raise, knee: 3.0, ankle: 15.0);
    final heel = p[Bone.footL].o;
    p.blockAt(heel.x, heel.z, 0.4, 0.45, 0.4);
    final hip = p.hip(l);
    final leg = p[Bone.footL].o - hip;
    const s = r;
    final n = V(s * 0.5, 0.87, 0.0).across(leg.unit()).unit();
    V on(double t) => hip + leg * t + n * lerp(0.085, 0.05, t);
    double short(double t) =>
        (on(t) - leg.unit() * 0.075 - p.shoulder(s)).len - 0.53;
    var near = 0.1;
    var far = 0.9;
    if (short(far) > 0) {
      for (var k = 0; k < 20; k++) {
        final it = (near + far) / 2;
        if (short(it) > 0) {
          far = it;
        } else {
          near = it;
        }
      }
    }
    final t = short(near) > 0 ? near : far;
    final c = hip + leg * t;
    p.palm(
      s,
      c + n * atLeast(p.proud([Bone.thighL, Bone.shinL], c, n, r: 0.08), 0.03),
      leg,
      V(s * 1.0, -0.2, -0.3),
      n,
    );
    p.palmOnHand(l, const V(1.0, -0.2, -0.3), under: [Bone.thighL, Bone.shinL]);
  }),
  'hips_kneeling_lunge': () => stretch((p, d) {
    const foot = 0.7;
    p.bridge(
      kneeling(0.2, -0.3, -lerp(28.0, 58.0, d)),
      const V(0.0, 0.022, foot - 0.02),
      0.53,
      waist: 20.0,
      chest: 2.0,
    );
    p.head(nod: -6.0);
    p.kneel(r, const V(-0.1, knee, -0.3));
    p.plant(l, const V(0.1, 0.0, foot + 0.05), out: 4.0);
    p.palm(l, const V(0.34, 0.0, foot), V.fwd, const V(0.4, 0.3, -1.0));
    p.palm(r, const V(-0.1, 0.0, foot), V.fwd, const V(-0.4, 0.3, -1.0));
  }),
  'hamstrings_pancake': () => stretch((p, d) {
    var pitch = lerp(24.0, 46.0, d);
    p.sit(pitch, waist: 6 * d, chest: 4 * d);
    for (var k = 0; k < 4; k++) {
      final over =
          p.shouldersAt.y - 0.022 - (Build.upperArm + Build.forearm - 0.005);
      if (over > 0) {
        pitch += over / ((p.shouldersAt.z - p[Bone.pelvis].o.z) * deg);
        p.sit(pitch, waist: 6 * d, chest: 4 * d);
      }
    }
    p.head(nod: lerp(0.0, 12.0, d));
    for (final s in sides) {
      p.lower(
        s,
        88.0 + pitch,
        3,
        (it) => p.leg(
          s,
          raise: it,
          plane: 42.0,
          knee: 3.0,
          twist: 12.0,
          ankle: 8.0,
        ),
      );
      p.reachFloor(s, V(s * 0.25, 0.0, 1.0), 0.53, V(s * 0.6, 0.3, -1.0));
    }
  }),
  'spine_sun_salutation_a': _sunSalutationA,
  'upper_back_foam_roll': () => Motion(_rolling, (p, d) {
    final len = p.trunkLength(chest: -6.0);
    final sh = V(0.0, 0.25, lerp(-0.24, -0.05, d));
    p.trunk(sh + V(0.0, 0.07, math.sqrt(len * len - 0.0049)), sh, chest: -6.0);
    p.rest(2 * _roller, [Bone.chest, Bone.waist]);
    p.head(nod: 22.0);
    final h = p[Bone.head];
    p.palm(l, h.at(0.05, 0.06, -0.1), -h.x + h.y * 0.4, h.x + h.z * 0.6, -h.z);
    p.palmOnHand(r, -h.x + h.z * 0.6, under: [Bone.head], crossed: true);
    for (final s in sides) {
      p.plant(s, V(s * 0.13, 0.0, 0.78), out: 6.0);
    }
    p._roll(const V(0.0, _roller, 0.0), V.left);
  }),
  'shoulders_foam_roll_rear': _foamRollRear,
  'shoulders_capsule': () =>
      stretch((p, d) => p.sleeper(lerp(10.0, 62.0, d), 45.0)),
  'chest_band_pec': () => stretch(yaw: 60, (p, d) {
    p.pelvis(V(0.0, stand - 0.02 - 0.02 * d, 0.14 * d), pitch: 14 * d);
    p.spine(waist: -2 * d, chest: -8 * d, twist: -16 * d);
    p.head(turn: -10 * d);
    p.plant(l, const V(0.1, 0.0, -0.02), out: 8.0, rise: 12 * d);
    p.plant(r, const V(-0.12, 0.0, 0.34), out: 6.0);
    p.arm(r, raise: 8.0, elbow: 12.0);
    const top = V(0.45, 2.1, -0.75);
    final sh = p.shoulder(l);
    final hand = sh + (top - sh).unit() * (Build.arm - 0.004);
    p.grip(l, hand, V.down, V.fwd);
    p.rod(top, hand, 0.009, Tone.rubber);
    p.rod(const V(0.45, 0.0, -0.75), const V(0.45, 2.3, -0.75), 0.035);
  }),
  'lats_rack_lean': () => stretch(yaw: -15, (p, d) {
    const post = V(0.15, 0.0, 0.57);
    final hand = V(post.x, 1.05 - 0.1 * d, post.z);
    void pose(double z) {
      p.pelvis(V(0.0, stand - 0.12 * d, z), pitch: 40 * d, yaw: -8 * d);
      p.spine(waist: 8 * d, chest: 6 * d, side: -18 * d, twist: -14 * d);
    }

    pose(0.0);
    final sh = p.shoulder(l);
    final across = sq(sh.x - hand.x) + sq(sh.y - hand.y);
    pose(hand.z - math.sqrt(sq(Build.arm - 0.004) - across) - sh.z);
    p.head(nod: 12 * d, turn: -10 * d);
    p.feet(width: 0.3);
    p.grip(l, hand, const V(1.0, -0.4, -0.3), V.left);
    p.arm(r, raise: 20.0 + 25 * d, elbow: 30.0);
    p.rod(post, post + V.up * 2.3, 0.025);
  }),
  'shoulders_band_dislocates': () => Motion(
    const Tempo(1.6, 0.3, 1.6, 0.5),
    balance: true,
    (p, d) {
      p.pelvis(const V(0.0, stand, 0.0));
      p.spine(chest: -4 * phase(d, 0.3, 0.7));
      p.head();
      p.feet();
      final q = lerp(25.0, 320.0, d) * deg;
      final rad = math.sqrt(sq(Build.arm - 0.004) - sq(0.62 - Build.shoulder));
      final mid = p.shouldersAt;
      final hands = [
        for (final s in sides)
          mid + V(s * 0.62, -rad * math.cos(q), rad * math.sin(q)),
      ];
      for (final (k, s) in sides.indexed) {
        p.grip(
          s,
          hands[k],
          V(s * 1.0, -0.5, -math.sin(q) * 0.5),
          V(0.0, math.cos(q), -math.sin(q)) * -1.0,
        );
      }
      p.rod(hands[0], hands[1], 0.009, Tone.rubber);
    },
  ),
};

final Map<String, Make> limber = {
  'hips_foam_roll_it_band': () => Motion(_rolling, yaw: 20, (p, d) {
    const top = V(-0.06, 2 * _roller + 0.065, 0.0);
    final line = V(math.cos(10 * deg), math.sin(10 * deg), 0.0);
    void slide(double along) {
      p.pelvisOn(Frame.world.moved(const V(0.0, 0.3, 0.0)).tilt(66.0));
      p.spine(side: 8.0);
      p.head(tilt: -12.0);
      p.nudge(top + line * along - p.hip(l));
    }

    slide(0.21);
    final hand = p.shoulder(l) + const V(0.02, 0.0, 0.08);
    final foot = p.hip(r) + const V(-0.2, 0.0, 0.34);
    slide(lerp(0.34, 0.08, d));
    p.legToward(l, -line, knee: 4.0, ankle: -20.0);
    final over = p.sunk(
      [Bone.thighL],
      const V(-0.06, _roller, 0.0),
      V.down,
      _roller,
      V.fwd,
    );
    if (over > 0) {
      p.nudge(V(0.0, over, 0.0));
      p.legToward(l, -line, knee: 4.0, ankle: -20.0);
    }
    p.plant(r, V(foot.x, 0.0, foot.z), out: 20.0, knee: const V(0.0, 1.0, 0.4));
    p.palm(
      l,
      V(hand.x, 0.0, hand.z),
      const V(1.0, 0.0, 0.3),
      const V(0.0, 0.2, -1.0),
    );
    p.arm(r, raise: 12.0, elbow: 25.0);
    p._roll(const V(-0.06, _roller, -0.2), V.fwd);
  }),
  'hips_foam_roll_adductors': () => Motion(_rolling, yaw: 150, (p, d) {
    const elbow = Build.upperArm + 0.04;
    final ahead = math.sqrt(sq(p.trunkLength()) - sq(elbow - 0.2));
    void lie(double slide, [double lift = 0.0]) =>
        p.trunk(V(slide, 0.2 + lift, 0.0), V(slide, elbow, ahead));
    lie(0.0);
    final at = V(p.hip(l).x + 0.2, _roller, p.hip(l).z - 0.1);
    final hands = [
      for (final s in sides)
        () {
          final it = p.shoulder(s);
          return V(it.x - s * 0.03, 0.0, it.z + Build.forearm + 0.07);
        }(),
    ];
    lie(lerp(0.12, -0.1, d));
    p.head(nod: -6.0);
    void bent() => p.legTo(
      l,
      V(p.hip(l).x + 0.45, 0.135, p.hip(l).z - 0.4),
      const V(1.0, 0.3, 0.0),
      foot: -60.0,
    );
    bent();
    final over = p.sunk([Bone.thighL], at, V.down, _roller, V.fwd);
    if (over > 0) {
      lie(lerp(0.12, -0.1, d), over);
      p.head(nod: -6.0);
      bent();
    }
    p.plant(r, const V(-0.12, 0.0, -0.84), rise: 70.0, knee: V.down);
    for (final (k, s) in sides.indexed) {
      p.palm(s, hands[k], V.fwd, V(s * 0.2, -1.0, -0.3));
    }
    p._roll(at, V.fwd);
  }),
  'hips_glute_ball': () => Motion(_rolling, (p, d) {
    void perch(double q, double rr) {
      p.pelvis(
        V(rr * math.cos(q), 0.3, rr * math.sin(q)),
        pitch: -52.0,
        roll: -6.0,
      );
      p.spine(waist: 8.0, chest: 4.0);
      p.head(nod: 20.0);
      p.rest(0.0, [Bone.pelvis]);
    }

    perch(0.0, 0.0);
    final hands = [
      for (final s in sides)
        () {
          final it = p.shoulder(s);
          return V(
            it.x + s * 0.06,
            0.0,
            it.z - 0.6 * math.sqrt(sq(Build.arm - 0.05) - sq(it.y) - sq(0.06)),
          );
        }(),
    ];
    perch(2 * math.pi * d, 0.03);
    p.plant(
      r,
      const V(-0.12, 0.0, 0.56),
      out: 6.0,
      knee: const V(0.0, 1.0, 0.3),
    );
    p.legTo(
      l,
      p[Bone.shinR].o + const V(0.05, 0.07, -0.03),
      const V(1.0, 0.2, 0.2),
      foot: 50.0,
    );
    for (final (k, s) in sides.indexed) {
      p.palm(s, hands[k], V.back, V(s * 0.3, 0.0, -1.0));
    }
    p.ball(const V(0.1, 0.032, -0.06), 0.032, Tone.rubber);
  }),
  'spine_iron_cross': () =>
      Motion(const Tempo(6.0, 0.0, 0.0, 0.0, 0.25), (p, d) {
        final a = math.cos(2 * math.pi * d);
        p.supineTwist(62 * a, a);
      }),
  'hamstrings_rollover_v_sit': () => Motion(const Tempo(1.8, 0.6, 1.8, 0.4), (
    p,
    d,
  ) {
    final pitch = lerp(-120.0, 26.0, d);
    final waist = lerp(26.0, 18.0, d);
    final chest = lerp(24.0, 12.0, d);
    void pose(double y, double raise) {
      p.pelvis(V(0.0, y, 0.2 * (pitch - 26.0) * deg), pitch: pitch);
      p.spine(waist: waist, chest: chest);
      p.head(nod: 20.0);
      for (final s in sides) {
        p.leg(s, raise: raise, plane: 50.0, knee: 4.0, ankle: -20.0);
      }
      final w = phase(d, 0.35, 1.0);
      for (final s in sides) {
        p.arm(
          s,
          raise: lerp(25.0, 120.0, w),
          plane: lerp(70.0, 80.0, w),
          elbow: 8.0,
          pronate: lerp(0.0, 60.0, w),
        );
        final free = p[Bone.hand(s)];
        final sh = p.shoulder(s);
        final u = V(s * 0.5, 0.0, 1.0).unit();
        final h = sh.y - 0.022;
        final c = math.min(h, 0.4);
        final floor = V(sh.x, h - c, sh.z) + u * math.sqrt(sq(0.45) - sq(c));
        final at = lerpV(
          floor + u * 0.075,
          free.o + free.y * 0.075 + free.z * 0.022,
          w,
        );
        p.palm(
          s,
          at,
          lerpV(u, free.y, w),
          lerpV(V(s * 0.6, 1.0, -0.2), V(s * 1.0, 0.2, -0.2), w),
        );
      }
    }

    var raise = 90.0 + pitch;
    if (d > 0.5) {
      for (var k = 0; k < 3; k++) {
        pose(0.5, raise);
        raise -=
            math.asin(
              clampD(
                (p.lowest([Bone.shinL, Bone.footL]) - p.lowest([Bone.pelvis])) /
                    0.9,
                -1.0,
                1.0,
              ),
            ) /
            deg;
      }
    }
    raise = lerp(115.0, raise, phase(d, 0.5, 0.85));
    pose(0.5, raise);
    const arms = [
      Bone.armL,
      Bone.forearmL,
      Bone.handL,
      Bone.armR,
      Bone.forearmR,
      Bone.handR,
    ];
    pose(
      0.5 -
          p.lowest([
            for (final b in Bone.values)
              if (!arms.contains(b)) b,
          ]),
      raise,
    );
  }),
  'hips_rocking_frog': () => Motion(const Tempo(2.0, 0.6, 2.0, 0.4), (p, d) {
    p.bridge(
      kneeling(0.7, 0.0, lerp(-5.0, 55.0, d)),
      const V(0.0, 0.022, 0.5),
      0.54,
      waist: 6 * d,
      chest: 4.0,
    );
    p.head(nod: 10.0);
    for (final s in sides) {
      p.kneel(s, V(s * 0.35, knee, 0.0));
      p.palm(s, V(s * 0.19, 0.0, 0.575), V.fwd, V(s * 0.4, 0.2, -1.0));
    }
  }),
  'hips_fire_hydrant_circles': () =>
      Motion(const Tempo(2.5, 0.25, 2.5, 0.25), (p, d) {
        p.bridge(kneeling(0.2, 0.0, 0.0), const V(0.0, 0.022, 0.5), 0.54);
        p.head(nod: -5.0);
        final q = 2 * math.pi * d;
        p.kneel(r, const V(-0.1, knee, 0.0));
        p.leg(
          l,
          raise: 90.0 + 20 * math.sin(q),
          plane: 30.0 + 18 * (1 - math.cos(q)),
          knee: 90.0,
          ankle: -60.0,
        );
        for (final s in sides) {
          p.palm(s, V(s * 0.19, 0.0, 0.575), V.fwd, V(s * 0.4, 0.2, -1.0));
        }
      }),
  'hips_mountain_climber': () =>
      Motion(const Tempo(6.0, 0.0, 0.0, 0.0, 0.25), (p, d) {
        final u = math.cos(2 * math.pi * d);
        final w = [for (final s in sides) jerk(math.max(0.0, s * u))];
        const sh = V(0.0, 0.56, 0.45);
        p.trunk(
          lerpV(
            const V(0.0, 0.386, -0.02),
            const V(0.0, 0.3, -0.03),
            math.max(w[0], w[1]),
          ),
          sh,
        );
        p.head(nod: -10.0);
        for (final (k, s) in sides.indexed) {
          final t = w[k];
          p.palm(s, V(s * 0.18, 0.0, 0.525), V.fwd, V(s * 0.3, 0.2, -1.0));
          final back = V(s * 0.1, 0.0, -0.78);
          final front = V(s * 0.38, 0.0, 0.42);
          p.plant(
            s,
            lerpV(back, front, t) + V.up * (0.12 * math.sin(math.pi * t)),
            out: 10 * t,
            rise: lerp(70.0, 45.0, t) + 40 * math.sin(math.pi * t),
            knee: lerpV(
              V(s * 0.3, -1.0, 0.0),
              V(s * 1.0, 0.4, 0.4),
              phase(t, 0.0, 0.5),
            ),
          );
        }
      }),
  'hips_cossack_squat': () =>
      Motion(const Tempo(6.0, 0.0, 0.0, 0.0, 0.25), (p, d) {
        final u = math.cos(2 * math.pi * d);
        final side = u >= 0 ? l : r;
        final deep = jerk(u.abs());
        p.pelvis(
          V(side * 0.3 * deep, stand - 0.07 - 0.4 * deep, -0.06 * deep),
          pitch: 8 + 30 * deep,
        );
        p.spine(waist: 4.0, chest: 4 * deep);
        p.head(nod: -6 * deep);
        for (final s in sides) {
          final toes = V.fwd.turn(V.up, s * 25.0);
          final ball = V(s * 0.4, 0.0, 0.08);
          final up = s == side ? 0.0 : 22 * deep;
          final heel = ball - toes * 0.2;
          p.plant(
            s,
            heel +
                toes * (0.2 * math.cos(up * deg)) +
                V.up * (0.2 * math.sin(up * deg)),
            out: 25.0,
            rise: s == side ? 22 * deep : -up,
          );
          p.arm(s, raise: 20 + 65 * deep, plane: 90.0, elbow: 15.0);
        }
      }),
  'hips_seated_piriformis': () => stretch((p, d) {
    final pitch = lerp(6.0, -6.0, d);
    p.sit(pitch, waist: 18 * d, chest: -2.0, twist: 10 * d);
    p.head(turn: 10 * d);
    p.outstretched(r, pitch, -25.0);
    p.plant(
      l,
      const V(-0.2, 0.0, 0.5),
      knee: lerpV(const V(-0.1, 0.8, 0.5), const V(-0.5, 0.8, 0.3), d),
    );
    final shin = p[Bone.shinL];
    for (final s in sides) {
      p.grip(
        s,
        shin.at(s * 0.035, 0.08, 0.07),
        V(s * 1.0, -0.4, -0.3),
        -shin.z,
      );
    }
  }),
  'hips_rfe_hip_flexor': () => stretch(yaw: 65, (p, d) {
    p.pelvis(
      V(0.0, lerp(0.65, 0.58, d), lerp(0.0, 0.04, d)),
      pitch: lerp(4.0, 10.0, d),
    );
    p.spine(waist: lerp(2.0, -10.0, d), chest: 2.0);
    p.head(nod: 4.0);
    p.plant(r, const V(-0.12, 0.0, 0.5), out: 5.0);
    p.legTo(l, const V(0.1, 0.5, -0.62), const V(0.0, -1.0, 0.4), foot: -60.0);
    p.palmOn(r, Bone.thighR, 0.24, const V(-0.6, 0.0, -1.0));
    p.palmOnHand(l, const V(0.6, 0.0, -1.0), under: [Bone.thighR]);
    p.blockAt(
      0.1,
      p[Bone.footL].o.z - 0.245,
      0.4,
      p.lowest([Bone.footL, Bone.toesL]),
      0.45,
    );
  }),
};

final class _Key {
  const _Key(
    this.hip,
    this.pitch,
    this.waist,
    this.chest,
    this.nod,
    this.ball,
    this.rise,
    this.arms, {
    this.sec = 3.0,
    this.hop = 0.0,
    this.lift = 0.0,
  });

  final V hip;
  final double pitch;
  final double waist;
  final double chest;
  final double nod;
  final double ball;
  final double rise;
  final double? arms;
  final double sec;
  final double hop;
  final double lift;

  _Key copy({double? sec, double? hop}) => _Key(
    hip,
    pitch,
    waist,
    chest,
    nod,
    ball,
    rise,
    arms,
    sec: sec ?? this.sec,
    hop: hop ?? this.hop,
    lift: lift,
  );
}

/// Surya Namaskara A as Ashtanga counts it, one breath a count, opening and
/// closing mid down dog.
Motion _sunSalutationA() {
  final p = Poser();
  const hz = 0.15;
  const fz = hz - 1.39;
  const wrist = V(0.0, 0.022, hz - 0.075);
  double length(double waist, double chest) =>
      p.trunkLength(waist: waist, chest: chest);
  double pitch(V hip, V sh, double waist, double chest) {
    p.pelvis(V.zero);
    p.spine(waist: waist, chest: chest);
    final q = p.shouldersAt - p[Bone.pelvis].o;
    final w = sh - hip;
    return (math.atan2(w.z, w.y) - math.atan2(q.z, q.y)) / deg;
  }

  double toFloor(V hip, double waist, double chest, double r) {
    var lo = 40.0;
    var hi = 175.0;
    for (var k = 0; k < 30; k++) {
      final mid = (lo + hi) / 2;
      p.pelvis(hip, pitch: mid);
      p.spine(waist: waist, chest: chest);
      if ((p.shouldersAt - wrist).len > r) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  const upright = _Key(V(0.0, stand, -0.1), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  final ekam = _Key(upright.hip, -4.0, 0.0, -8.0, -25.0, 0.0, 0.0, 186.0);
  const foldHip = V(0.0, 0.85, -0.22);
  final dwe = _Key(
    foldHip,
    toFloor(foldHip, 20.0, 14.0, 0.48),
    20.0,
    14.0,
    30.0,
    0.0,
    0.0,
    null,
  );
  const liftHip = V(0.0, 0.89, -0.15);
  final trini = _Key(
    liftHip,
    toFloor(liftHip, -6.0, -4.0, 0.535),
    -6.0,
    -4.0,
    -28.0,
    0.0,
    0.0,
    null,
  );
  final chatvari = () {
    final ank = ankle(const V(0.0, 0.0, fz), 75.0);
    final len = 0.855 + length(0.0, 0.0);
    const y = 0.22;
    final sh = V(
      0.0,
      y,
      ank.z + math.sqrt(len * len - (y - ank.y) * (y - ank.y)),
    );
    final hip = reach(ank, sh, 0.855, len - 0.855, V.up);
    return _Key(
      hip,
      pitch(hip, sh, 0.0, 0.0),
      0.0,
      0.0,
      -10.0,
      fz,
      75.0,
      null,
      hop: 0.1,
    );
  }();
  const top = V(0.0, 0.093, fz + 0.06);
  final pancha = () {
    final ank = ankle(top, 180.0);
    const sh = V(0.0, 0.022 + 0.535, hz - 0.075);
    final hip = reach(ank, sh, 0.855, length(-28.0, -14.0), V.down);
    return _Key(
      hip,
      pitch(hip, sh, -28.0, -14.0),
      -28.0,
      -14.0,
      -30.0,
      top.z,
      180.0,
      null,
      lift: top.y,
    );
  }();
  final dog = () {
    final ank = ankle(const V(0.0, 0.0, fz), 25.0);
    final len = length(0.0, -5.0);
    final hip = reach(ank, wrist, 0.855, len + 0.545, V.up);
    return _Key(
      hip,
      pitch(hip, hip + (wrist - hip).unit() * len, 0.0, -5.0),
      0.0,
      -5.0,
      15.0,
      fz,
      25.0,
      null,
    );
  }();
  const hold = 15.0;
  final keys = [
    dog,
    dog.copy(sec: hold),
    trini.copy(hop: 0.12),
    dwe,
    ekam,
    upright,
    ekam,
    dwe,
    trini,
    chatvari,
    pancha,
    dog,
    dog.copy(sec: hold),
  ];
  final times = [0.0];
  for (final k in keys.skip(1)) {
    times.add(times.last + k.sec);
  }
  final period = times.last;
  return Motion(Tempo(period, 0.0, 0.0, 0.0, times[5] / period), yaw: 70, (
    p,
    d,
  ) {
    final t = d * period;
    var i = 1;
    while (!(times[i] >= t || i == keys.length - 1)) {
      i++;
    }
    final a = keys[i - 1];
    final b = keys[i];
    final u = clampD((t - times[i - 1]) / (times[i] - times[i - 1]), 0.0, 1.0);
    final e = jerk(u);
    final hop = b.hop * math.sin(math.pi * u);
    p.pelvis(
      lerpV(a.hip, b.hip, e) + V(0.0, hop * 0.6, 0.0),
      pitch: lerp(a.pitch, b.pitch, e),
    );
    p.spine(waist: lerp(a.waist, b.waist, e), chest: lerp(a.chest, b.chest, e));
    p.head(nod: lerp(a.nod, b.nod, e));
    for (final s in sides) {
      final prone = lerp(
        a.ball < -0.5 ? 1.0 : 0.0,
        b.ball < -0.5 ? 1.0 : 0.0,
        e,
      );
      p.plant(
        s,
        V(s * 0.07, lerp(a.lift, b.lift, e) + hop, lerp(a.ball, b.ball, e)),
        rise: lerp(a.rise, b.rise, e),
        knee: lerpV(V(s * 0.12, 0.0, 1.0), V.down, prone),
      );
      final floor = V(s * 0.2, 0.0, hz);
      final elbow = V(s * 0.3, 0.3, -1.0);
      final ra = a.arms;
      final rb = b.arms;
      if (ra == null && rb == null) {
        p.palm(s, floor, V.fwd, elbow);
      } else if (ra != null && rb != null) {
        p._sweepUp(s, lerp(ra, rb, e));
      } else {
        final f = rb == null ? e : 1 - e;
        final raise = lerp(ra ?? rb!, 172.0, f);
        p._sweepUp(s, raise);
        final h = p[Bone.hand(s)];
        final w = phase(f, 0.5, 1.0);
        p.shoulders(up: p.rise(raise) * (1 - w), side: s);
        if (w > 0) {
          p.palm(
            s,
            lerpV(p.hand(s), floor, w),
            lerpV(h.y, V.fwd, w),
            lerpV(-p[Bone.arm(s)].z, elbow, w),
            lerpV(-h.z, V.up, w),
          );
        }
      }
    }
  });
}
