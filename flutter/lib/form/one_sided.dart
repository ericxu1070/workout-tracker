import 'dart:math' as math;

import 'accessories.dart';
import 'body.dart';
import 'holds.dart';
import 'lifts.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

void _upright(Poser p, double x, double z, V at, V to) {
  p.rod(V(x, 0.0, z), V(x, 2.0, z), 0.022);
  p.rod(V(x, at.y, z), at, 0.025);
  p.disc(at, V.left, 0.045, 0.03, Tone.metal);
  p.cable(at, to);
}

void _holdUpright(Poser p, int s, double x, double z, double y, V elbow) =>
    p.grip(s, V(x, y, z), elbow, V(-s * 1.0, 0.0, -0.3), V.up);

void _handle(Poser p, int s) {
  final h = p.hand(s);
  p.rod(h - p[Bone.hand(s)].x * 0.06, h + p[Bone.hand(s)].x * 0.06, 0.012);
}

final Map<String, Make> oneSided = {
  'single_leg_deadlift': () =>
      Motion(const Tempo(2.0, 0.4, 1.4, 0.8), balance: true, side: l, (p, d) {
        final pitch = lerp(4.0, 76.0, d);
        p.pelvis(V(0.0, lerp(stand, 0.87, d), 0.0), pitch: pitch);
        p.spine(waist: -4.0, chest: 4.0);
        p.head(nod: lerp(4.0, -14.0, d));
        p.plant(l, const V(0.1, 0.0, 0.1), out: 6.0);
        p.leg(
          r,
          raise: lerp(-10.0, -2.0, d),
          plane: 88.0,
          knee: lerp(35.0, 6.0, d),
          ankle: 10.0,
        );
        p.arm(
          r,
          raise: pitch,
          plane: 90.0,
          elbow: 5.0,
          fist: true,
          clear: p.hang(0.06),
        );
        p.dumbbell(p.hand(r), p[Bone.handR].x, 0.06);
        p.arm(
          l,
          raise: lerp(20.0, 70.0, d),
          plane: lerp(10.0, -10.0, d),
          elbow: 12.0,
        );
        p.carry(0.12, p.hand(r));
      }),
  'single_leg_calf_raise': () => Motion(
    const Tempo(1.0, 0.6, 1.6, 0.6),
    balance: true,
    side: l,
    (p, d) {
      final rise = lerp(-18.0, 35.0, d);
      p.pelvis(V(0.0, 0.07 + stand + ankle(V.zero, rise).y - Build.ankle, 0.0));
      p.spine(waist: -6.0, chest: 3.0);
      p.plant(l, const V(0.1, 0.1, 0.1), out: 8.0, rise: rise, edge: true);
      p.leg(r, raise: 2.0, plane: 90.0, knee: 75.0, ankle: -20.0);
      p.arm(
        l,
        raise: 4.0,
        plane: 30.0,
        elbow: 5.0,
        fist: true,
        clear: p.hang(0.06),
      );
      p.dumbbell(p.hand(l), p[Bone.handL].x, 0.06);
      _holdUpright(p, r, -0.4, 0.2, 1.2, const V(-0.6, -1.0, -0.5));
      p.rod(const V(-0.4, 0.0, 0.2), const V(-0.4, 2.0, 0.2), 0.022);
      p.carry(0.15, p.hand(l));
      p.blockAt(0.1, 0.23, 0.36, 0.1, 0.3);
    },
  ),
  'single_arm_rear_delt_fly': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        const hip = V(0.0, 0.86, -0.15);
        p.trunk(hip, hip + const V(0.0, 0.215, 0.462), waist: -3.0, chest: 3.0);
        p.head(nod: -12.0);
        p.plant(l, const V(0.15, 0.0, 0.0), out: 8.0);
        p.plant(r, const V(-0.15, 0.0, 0.2), out: 8.0);
        p.arm(
          l,
          raise: lerp(65.0, 92.0, d),
          plane: lerp(90.0, 0.0, d),
          elbow: 20.0,
          fist: true,
        );
        p.dumbbell(p.hand(l), p[Bone.handL].x, 0.05);
        p.palmOn(r, Bone.thighR, 0.32, const V(-1.0, 0.4, -0.2));
        p.carry(0.05, p.hand(l));
      }),
  'single_arm_cable_rear_delt_fly': () =>
      Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, side: l, (p, d) {
        p.standTall(2.0);
        p.arm(
          l,
          raise: 85.0,
          plane: lerp(128.0, -4.0, d),
          elbow: 8.0,
          pronate: 90.0,
          fist: true,
        );
        _handle(p, l);
        _holdUpright(p, r, -0.58, 0.32, 1.15, const V(-0.6, -0.8, -0.6));
        _upright(p, -0.58, 0.32, const V(-0.5, 1.42, 0.62), p.hand(l));
      }),
  'single_arm_lateral_raise': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        p.standTall(4.0);
        p.arm(
          l,
          raise: lerp(12.0, 85.0, d),
          plane: 25.0,
          elbow: 15.0,
          fist: true,
          clear: p.hang(0.06),
        );
        p.dumbbell(p.hand(l), p[Bone.handL].x, 0.06);
        p.handOnHip(r);
        p.carry(0.05, p.hand(l));
      }),
  'single_arm_cable_lateral_raise': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        p.pelvis(const V(0.0, stand, 0.0), pitch: 4.0, roll: 5.0);
        p.spine(waist: -6.0, chest: 3.0, side: 4.0);
        p.feet(width: 0.3, ahead: 0.1, out: 8.0);
        p.arm(
          l,
          raise: lerp(14.0, 85.0, d),
          plane: 25.0,
          elbow: 15.0,
          fist: true,
          clear: p.hang(0.06),
        );
        _handle(p, l);
        _holdUpright(p, r, -0.5, 0.28, 1.05, const V(-0.6, -1.0, -0.4));
        _upright(p, -0.5, 0.28, const V(-0.44, 0.12, 0.28), p.hand(l));
      }),
  'single_arm_cable_curl': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        p.standTall(2.0);
        p.shoulders(fwd: -0.01);
        p.arm(
          l,
          raise: 8 + 8 * d,
          plane: 80.0,
          elbow: lerp(8.0, 140.0, d),
          pronate: 0.0,
          fist: true,
          clear: p.hang(0.05),
        );
        _handle(p, l);
        p.handOnHip(r);
        p.tower(0.2, 0.7, const V(0.2, 0.12, 0.62), p.hand(l));
      }),
  'single_arm_dumbbell_curl': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        p.standTall(2.0);
        p.arm(
          l,
          raise: 5 + 10 * d,
          plane: 80.0,
          elbow: lerp(8.0, 135.0, d),
          pronate: lerp(90.0, 0.0, phase(d, 0.1, 0.5)),
          fist: true,
          clear: lerp(p.hang(0.072), p.hang(), phase(d, 0.05, 0.45)),
        );
        p.dumbbell(p.hand(l), p[Bone.handL].x, 0.06);
        p.handOnHip(r);
        p.carry(0.07, p.hand(l));
      }),
  'step_up': () => Motion(const Tempo(1.2, 0.3, 1.4, 0.6), side: l, (p, d) {
    final up = phase(d, 0.0, 0.7);
    final t = phase(d, 0.05, 0.8);
    p.pelvis(
      V(0.0, lerp(0.9, padTop + stand - 0.01, up), lerp(0.0, 0.32, up)),
      pitch: lerp(20.0, 3.0, up),
    );
    p.spine(waist: -4.0, chest: 3.0);
    p.head(nod: lerp(10.0, 4.0, up));
    p.plant(l, const V(0.1, padTop, 0.42), out: 5.0);
    p.plant(
      r,
      V(-0.1, padTop * t + 0.28 * math.sin(math.pi * t), lerp(-0.05, 0.42, t)),
      out: 5.0,
      rise: 25.0 * (1 - t),
    );
    for (final s in sides) {
      p.arm(
        s,
        raise: 4.0,
        plane: 30.0,
        elbow: 5.0,
        fist: true,
        clear: p.hang(0.11),
      );
    }
    p.bells();
    p.carry(0.3, (p.hand(l) + p.hand(r)) * 0.5);
    p.blockAt(0.0, 0.38, 0.55, padTop, 0.42);
  }),
  'cable_glute_kickback': () =>
      Motion(const Tempo(0.9, 0.4, 1.5, 0.6), balance: true, side: l, (p, d) {
        p.pelvis(const V(0.0, stand - 0.03, 0.0), pitch: 22.0);
        p.spine(waist: -4.0, chest: 2.0);
        p.head(nod: -4.0);
        p.plant(r, const V(-0.1, 0.0, 0.1), out: 6.0);
        p.leg(
          l,
          raise: lerp(42.0, -28.0, d),
          plane: lerp(85.0, 90.0, d),
          knee: lerp(66.0, 8.0, d),
          ankle: lerp(20.0, 0.0, d),
        );
        _holdUpright(p, l, 0.0, 0.5, 1.18, const V(0.6, -1.0, -0.5));
        _holdUpright(p, r, 0.0, 0.5, 1.02, const V(-0.6, -1.0, -0.5));
        _upright(p, 0.0, 0.5, const V(0.08, 0.12, 0.43), p[Bone.footL].o);
      }),
  'pallof_press': () => Motion(
    const Tempo(1.0, 1.0, 1.0, 0.6),
    balance: true,
    side: l,
    (p, d) {
      p.standTall(0.0, 0.42);
      final c = p[Bone.chest];
      final on = c.at(0.0, 0.12, 0.0);
      final chest = on + c.z * (p.proud([Bone.chest], on, c.z, r: 0.06) + 0.08);
      final h = chest + V(0.0, 0.0, 0.34 * d);
      for (final s in sides) {
        p.grip(
          s,
          h + V(s * 0.035, 0.0, 0.0),
          V(s * 1.0, -1.0, -0.4),
          V(-s * 1.0, 0.0, 0.0),
        );
      }
      _upright(p, 0.95, 0.3, V(0.88, chest.y, 0.3), h);
    },
  ),
  'cable_woodchop': () =>
      Motion(const Tempo(0.9, 0.3, 1.5, 0.6), balance: true, side: l, (p, d) {
        p.pelvis(
          const V(0.0, stand - 0.04, 0.0),
          pitch: lerp(2.0, 22.0, d),
          yaw: lerp(10.0, -15.0, d),
        );
        p.spine(waist: -4.0, chest: 3.0, twist: lerp(20.0, -30.0, d));
        p.head(turn: lerp(25.0, -30.0, d));
        p.feet(width: 0.5, ahead: 0.1, out: 12.0);
        final c = lerpV(const V(0.36, 1.66, 0.3), const V(-0.2, 0.96, 0.38), d);
        for (final s in sides) {
          p.grip(
            s,
            c + V(s * 0.04, 0.0, 0.0),
            V(s * 0.8, -0.5, -0.4),
            V(-s * 1.0, 0.0, 0.0),
          );
        }
        _upright(p, 0.85, 0.05, const V(0.8, 2.0, 0.1), c);
      }),
  'dumbbell_side_bend': () =>
      Motion(const Tempo(1.0, 0.3, 1.4, 0.6), balance: true, side: l, (p, d) {
        p.pelvis(const V(0.0, stand, 0.0));
        p.spine(waist: -6.0, chest: 3.0, side: lerp(-28.0, 8.0, d));
        p.feet(width: 0.3, ahead: 0.1, out: 8.0);
        p.grip(
          r,
          p.shoulder(r) + V(-0.06, 0.03 - Build.arm, 0.0),
          const V(-1.0, 0.0, -0.3),
          V.left,
        );
        p.dumbbell(p.hand(r), p[Bone.handR].x, 0.065);
        p.handOnHip(l);
        p.carry(0.1, p.hand(r));
      }),
};
