import 'dart:math' as math;

import 'body.dart';
import 'lifts.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

extension Stands on Poser {
  /// A dumbbell in each closed hand, its handle running across the fist.
  void bells([double head = 0.06]) {
    for (final s in sides) {
      dumbbell(hand(s), this[Bone.hand(s)].x, head);
    }
  }

  /// Standing tall with soft knees, the trunk tipped forward [lean] degrees.
  void standTall([double lean = 0.0, double width = 0.3]) {
    pelvis(const V(0.0, stand, 0.0), pitch: lean);
    spine(waist: -6.0, chest: 3.0);
    feet(width: width, ahead: 0.1, out: 8.0);
  }

  /// A cable tower: a post at [x], [z], a pulley at [top], the cable to [to].
  void tower(double x, double z, V top, V to) {
    rod(V(x, 0.0, z), V(x, top.y + 0.12, z), 0.04);
    rod(V(x, top.y, z), top, 0.025);
    disc(top, V.left, 0.045, 0.03, Tone.metal);
    cable(top, to);
  }
}

Motion _swing(bool bell) => Motion(
  bell ? const Tempo(0.6, 0.2, 0.6, 0.1) : const Tempo(1.0, 0.4, 1.4, 0.6),
  balance: true,
  (p, d) {
    p.pelvis(
      V(0.0, lerp(0.82, stand - 0.01, d), lerp(-0.12, 0.0, d)),
      pitch: lerp(62.0, bell ? -2.0 : 0.0, d),
    );
    p.spine(waist: -5.0, chest: 3.0);
    p.head(nod: lerp(-22.0, 3.0, d));
    p.feet(width: 0.46, ahead: 0.12, out: 16.0);
    final a = lerp(-25.0, bell ? 90.0 : 12.0, d) * deg;
    final u = V(0.0, -math.cos(a), math.sin(a));
    final c =
        p.shouldersAt +
        u * (math.sqrt(Build.arm * Build.arm - 0.13 * 0.13) - 0.03);
    for (final s in sides) {
      p.grip(
        s,
        c + V(s * 0.05, 0.0, 0.0),
        V(s * 1.0, 0.0, -0.4),
        bell ? V(0.0, -math.sin(a), -math.cos(a)) : V(-s * 1.0, 0.0, 0.0),
        bell ? V.left : null,
      );
    }
    if (bell) {
      p.kettlebell(c, u);
      p.carry(0.2, c);
    } else {
      const pulley = V(0.0, 0.15, -1.0);
      final k = c + (pulley - c).unit() * 0.18;
      for (final s in sides) {
        p.rod(p.hand(s), k, 0.012, Tone.rubber);
      }
      p.tower(0.0, -1.1, pulley, k);
    }
  },
);

Motion _legPress(bool calf) => Motion(
  calf ? const Tempo(1.0, 0.6, 1.6, 0.6) : const Tempo(2.0, 0.3, 1.2, 0.8),
  (p, d) {
    const n = V(0.0, -0.707, -0.707);
    const up = V(0.0, 0.707, -0.707);
    p.pelvis(const V(0.0, 0.5, 0.0), pitch: -64.0);
    p.spine(waist: -3.0, chest: 6.0);
    p.head(nod: 30.0);
    final reach = 0.86 * math.cos(lerp(15.0, 85.0, calf ? 0.0 : d) * deg / 2);
    final rise = calf ? lerp(-15.0, 30.0, d) : 0.0;
    final lift = ankle(V.zero, 0.0, up, n) - ankle(V.zero, rise, up, n);
    final along = math.sqrt(reach * reach - 0.19 * 0.19 - 0.0016);
    for (final s in sides) {
      p.plant(
        s,
        p.hip(s) +
            V(s * 0.04, 0.0, 0.0) +
            up * (0.19 + Build.ball) -
            n * (along + Build.ankle) +
            lift,
        ground: n,
        ahead: up,
        rise: rise,
      );
    }
    final hipMid = p[Bone.pelvis].o;
    final c =
        hipMid +
        up * (0.19 + Build.ball) -
        n * (along + Build.ankle) +
        n * lift.dot(n);
    p.seen(() {
      p.block(
        Frame.along(c - n * 0.02 + up * 0.03, up, n),
        0.62,
        0.62,
        0.04,
        Tone.metal,
      );
      p.block(
        Frame.along(c - n * 0.1 - up * 0.12, up, n),
        0.5,
        0.5,
        0.12,
        Tone.metal,
      );
    });
    for (final s in sides) {
      final a = hipMid - up * 0.032 - n * 0.6 + V(s * 0.26, 0.0, 0.0);
      final b = hipMid - up * 0.032 - n * 1.1 + V(s * 0.26, 0.0, 0.0);
      p.seen(() {
        p.rod(a, b, 0.03);
        p.rod(V(a.x, 0.0, a.z), a, 0.03);
        p.rod(V(a.x, 0.0, a.z), b, 0.03);
      });
      final h = V(s * 0.3, hipMid.y + 0.04, hipMid.z);
      p.grip(s, h, V(s * 0.6, 0.2, -1.0), V(-s * 1.0, 0.0, 0.0));
      p.rod(h + const V(0.0, 0.0, -0.1), h + const V(0.0, 0.0, 0.1), 0.014);
      p.rod(h + const V(0.0, 0.0, -0.1), V(h.x, 0.0, h.z - 0.1), 0.02);
    }
    final sh = p.shouldersAt;
    final front = p[Bone.chest].z;
    final mid = lerpV(hipMid, sh, 0.5);
    p.block(
      Frame.along(
        mid - front * (p.backOf(mid, front, 0.4) + 0.04),
        (sh - hipMid).unit(),
        front,
      ),
      0.42,
      0.85,
      0.08,
    );
    final seat = p.lowest([Bone.pelvis]);
    p.block(
      Frame.world.moved(V(0.0, seat - 0.04, hipMid.z - 0.05)),
      0.42,
      0.08,
      0.4,
    );
    p.blockAt(0.0, hipMid.z - 0.15, 0.36, seat - 0.08, 0.6, Tone.metal);
  },
);

Motion _pushdown(bool rope) =>
    Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, (p, d) {
      p.standTall(10.0);
      for (final s in sides) {
        p.arm(
          s,
          raise: 10.0,
          plane: 85.0,
          elbow: lerp(95.0, 5.0, d),
          pronate: rope ? 90.0 : 180.0,
          fist: true,
          clear: rope ? 6.0 + 10.0 * d : atMost(p.hang(), 9.0),
        );
      }
      const pulley = V(0.0, 2.05, 0.45);
      final mid = (p.hand(l) + p.hand(r)) * 0.5;
      if (rope) {
        final k = mid + (pulley - mid).unit() * 0.16;
        for (final s in sides) {
          p.rod(p.hand(s), k, 0.012, Tone.rubber);
        }
        p.tower(0.0, 0.5, pulley, k);
      } else {
        p.rod(
          mid + const V(-0.36, 0.0, 0.0),
          mid + const V(0.36, 0.0, 0.0),
          0.014,
        );
        p.tower(0.0, 0.5, pulley, mid);
      }
    });

final Map<String, Make> accessories = {
  'dumbbell_row': () => Motion(const Tempo(0.9, 0.3, 1.5, 0.6), side: l, (
    p,
    d,
  ) {
    p.shoulders(fwd: lerp(0.03, -0.03, d), side: l);
    p.trunk(
      const V(-0.03, 0.9, -0.22),
      const V(-0.03, 0.97, 0.27),
      waist: -2.0,
    );
    p.head(nod: -15.0);
    final h = p.hip(r);
    final drop = h.y - padTop - 0.045;
    p.kneel(
      r,
      h + V(0.0, -drop, math.sqrt(Build.thigh * Build.thigh - drop * drop)),
      floor: padTop,
    );
    p.plant(l, const V(0.26, 0.0, -0.06), out: 10.0);
    p.palm(r, const V(-0.21, padTop, 0.33), V.fwd, const V(-1.0, 0.0, -0.3));
    final sh = p.shoulder(l);
    final c = lerpV(
      V(sh.x - 0.03, sh.y - 0.6, sh.z),
      sh + const V(0.045, -0.175, -0.26),
      d,
    );
    p.grip(l, c, const V(0.2, 0.6, -1.0), -V.left);
    p.dumbbell(c, V.fwd, 0.065);
    p.block(
      Frame.world.moved(const V(-0.13, padTop - 0.04, 0.0)),
      0.29,
      0.08,
      1.3,
    );
    p.blockAt(-0.13, -0.5, 0.1, padTop - 0.08, 0.1, Tone.metal);
    p.blockAt(-0.13, 0.5, 0.1, padTop - 0.08, 0.1, Tone.metal);
  }),
  'incline_db_press': () => Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
    p.shoulders(up: -0.01, fwd: -0.03);
    const hip = V(0.0, 0.55, 0.15);
    p.trunk(hip, hip + const V(0.0, 0.293, -0.418), waist: -8.0, chest: -6.0);
    p.head(nod: 10.0);
    final sh = p.shouldersAt;
    final front = p[Bone.chest].z;
    final down = (hip - sh).unit();
    for (final s in sides) {
      final out = (V(s * 0.75, 0.0, 0.0) + down * 0.55 - front * 0.55).unit();
      final el = p.shoulder(s) + lerpV(V.up, out, d).unit() * Build.upperArm;
      p.grip(s, el + V.up * (Build.forearm + Build.grip), out, V.fwd);
      p.dumbbell(p.hand(s), V.left, 0.07);
    }
    for (final s in sides) {
      p.plant(s, V(s * 0.25, 0.0, 0.75), out: 12.0);
    }
    final up = (sh - hip).unit();
    final mid = lerpV(hip, sh, 0.55);
    p.block(
      Frame.along(mid - front * (p.backOf(mid, front) + 0.04), up, front),
      0.29,
      0.7,
      0.08,
    );
    final seat = math.min(
      p.lowest([Bone.pelvis]),
      p.under([Bone.thighL, Bone.thighR], hip.z - 0.1, hip.z + 0.26),
    );
    p.block(
      Frame.world.moved(V(0.0, seat - 0.04, hip.z + 0.08)),
      0.29,
      0.08,
      0.36,
    );
    p.blockAt(0.0, hip.z + 0.05, 0.1, seat - 0.08, 0.1, Tone.metal);
  }),
  'lateral_raise': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (p, d) {
        p.standTall(6.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: lerp(12.0, 85.0, d),
            plane: 25.0,
            elbow: 15.0,
            fist: true,
            clear: p.hang(0.06),
          );
        }
        p.bells();
        p.carry(0.1, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'rear_delt_fly': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, yaw: 110, (p, d) {
        const hip = V(0.0, 0.86, -0.15);
        p.trunk(hip, hip + const V(0.0, 0.215, 0.462), waist: -3.0, chest: 3.0);
        p.head(nod: -12.0);
        p.feet(width: 0.3, ahead: 0.05, out: 8.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: lerp(65.0, 92.0, d),
            plane: lerp(90.0, 0.0, d),
            elbow: 20.0,
            fist: true,
          );
        }
        p.bells(0.05);
        p.carry(0.1, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'hammer_curl': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (p, d) {
        p.standTall(2.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: 5 + 10 * d,
            plane: 80.0,
            elbow: lerp(8.0, 135.0, d),
            fist: true,
            clear: lerp(p.hang(0.072), p.hang(), phase(d, 0.05, 0.45)),
          );
        }
        p.bells();
        p.carry(0.15, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'overhead_tricep_extension': () =>
      Motion(const Tempo(1.8, 0.3, 1.0, 0.6), balance: true, (p, d) {
        p.pelvis(const V(0.0, stand, 0.0));
        p.spine(waist: -8.0, chest: 0.0);
        p.head(nod: 14.0);
        p.shoulders(up: 0.03);
        p.feet(width: 0.3, ahead: 0.1, out: 8.0);
        final sh = p.shouldersAt;
        final turn = lerp(0.0, 125.0, d) * deg;
        final c = V(
          0.0,
          sh.y + 0.29 + 0.27 * math.cos(turn),
          sh.z + 0.02 - 0.27 * math.sin(turn),
        );
        for (final s in sides) {
          p.grip(
            s,
            c + V(s * 0.028, 0.0, 0.0),
            V(s * 1.0, 0.6, 0.0),
            V(-s * 1.0, 0.5, 0.0),
          );
        }
        p.dumbbell(c + const V(0.0, -0.012, 0.0), V.up, 0.07);
        p.carry(0.15, c);
      }),
  'lat_pulldown': () => Motion(const Tempo(1.0, 0.3, 1.8, 0.6), yaw: 145, (
    p,
    d,
  ) {
    p.shoulders(up: 0.03 * (1 - d), fwd: -0.03 * d);
    final lean = lerp(10.0, 18.0, d) * deg;
    const hip = V(0.0, 0.58, 0.0);
    p.trunk(
      hip,
      hip + V(0.0, 0.51 * math.cos(lean), -0.51 * math.sin(lean)),
      waist: -6.0 * d,
      chest: -4.0 * d,
    );
    p.head(nod: -10 * d);
    p.rest(0.48, [Bone.pelvis]);
    p.sitOn(0.48, -0.18, 0.22, () {
      for (final s in sides) {
        p.plant(s, V(s * 0.2, 0.0, 0.5), out: 10.0);
      }
    });
    final sh = p.shouldersAt;
    final top = V(0.0, sh.y + drop(0.76, 0.2), sh.z + 0.2);
    final at = p[Bone.chest].at(0.0, 0.24, 0.13);
    final low = V(0.0, at.y, at.z + 0.03);
    final bar = lerpV(top, low, d);
    p.hold(bar, 0.76, const V(0.0, 0.4, 1.0), const V(1.0, -0.6, -0.1));
    p.rod(bar + const V(-0.6, 0.0, 0.0), bar + const V(0.6, 0.0, 0.0), 0.014);
    p.block(Frame.world.moved(const V(0.0, 0.44, 0.02)), 0.36, 0.08, 0.4);
    p.blockAt(0.0, 0.02, 0.1, 0.4, 0.1, Tone.metal);
    final knee = p[Bone.thigh(l)].at(0.0, Build.thigh - 0.06, 0.0);
    p.rod(
      V(-0.2, knee.y + 0.12, knee.z),
      V(0.2, knee.y + 0.12, knee.z),
      0.045,
      Tone.pad,
    );
    p.tower(0.0, 0.85, const V(0.0, 2.25, 0.12), bar);
  }),
  'seated_cable_row': () => Motion(const Tempo(1.0, 0.3, 1.6, 0.6), (p, d) {
    p.shoulders(fwd: lerp(0.04, -0.04, d));
    final lean = lerp(14.0, -5.0, d) * deg;
    const hip = V(0.0, 0.52, 0.0);
    p.trunk(
      hip,
      hip + V(0.0, 0.51 * math.cos(lean), 0.51 * math.sin(lean)),
      waist: lerp(4.0, -4.0, d),
    );
    p.head(nod: -6.0);
    p.rest(0.42, [Bone.pelvis]);
    p.sitOn(0.42, -0.5, 0.25, () {
      for (final s in sides) {
        p.plant(
          s,
          V(s * 0.12, 0.28, 0.84),
          out: 5.0,
          ground: const V(0.0, 0.25, -1.0),
          ahead: V.up,
        );
      }
    });
    final sh = p.shouldersAt;
    const y = 0.8;
    final far = V(
      0.0,
      y,
      sh.z +
          math.sqrt(
            Build.arm * Build.arm - (sh.y - y) * (sh.y - y) - 0.13 * 0.13,
          ) -
          0.01,
    );
    final w = p[Bone.waist];
    final near = V(
      0.0,
      y,
      w.at(0.0, 0.12, 0.0).z +
          p.proud(
            [Bone.waist, Bone.pelvis, Bone.chest],
            V(0.0, y, w.at(0.0, 0.12, 0.0).z),
            V.fwd,
            r: 0.06,
          ) +
          0.09,
    );
    final handle = lerpV(far, near, d);
    p.hold(
      handle,
      0.1,
      const V(-1.0, 0.0, 0.0),
      const V(0.9, -0.3, -1.0),
      across: false,
    );
    for (final s in sides) {
      p.rod(
        handle + V(s * 0.05, 0.0, 0.0),
        handle + const V(0.0, 0.0, 0.09),
        0.012,
      );
    }
    p.block(
      Frame.along(const V(0.0, 0.3, 0.9), V.up, const V(0.0, 0.25, -1.0)),
      0.5,
      0.45,
      0.04,
      Tone.metal,
    );
    p.block(Frame.world.moved(const V(0.0, 0.38, -0.125)), 0.3, 0.08, 0.75);
    p.blockAt(0.0, -0.05, 0.12, 0.34, 0.3, Tone.metal);
    p.tower(0.0, 1.05, const V(0.0, y, 0.96), handle + const V(0.0, 0.0, 0.09));
  }),
  'chest_fly': () =>
      Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, (p, d) {
        p.pelvis(const V(0.0, stand - 0.05, 0.0), pitch: 12.0);
        p.spine(waist: -4.0, chest: 4.0);
        p.plant(l, const V(0.15, 0.0, 0.3), out: 6.0);
        p.plant(r, const V(-0.15, 0.0, -0.2), out: 10.0, rise: 18.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: lerp(95.0, 55.0, d),
            plane: lerp(-15.0, 110.0, d),
            elbow: 20.0,
            pronate: 0.0,
            fist: true,
          );
        }
        for (final s in sides) {
          p.tower(s * 1.0, -0.15, V(s * 0.96, 1.95, -0.15), p.hand(s));
          p.rod(
            p.hand(s) - p[Bone.hand(s)].x * 0.06,
            p.hand(s) + p[Bone.hand(s)].x * 0.06,
            0.012,
          );
        }
      }),
  'face_pull': () => Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, (
    p,
    d,
  ) {
    p.standTall(-4 * d);
    p.shoulders(fwd: lerp(0.03, -0.04, d));
    final sh = p.shouldersAt;
    const pulley = V(0.0, 1.7, 1.1);
    final spread = lerp(0.06, 0.2, d);
    final mid = V(0.0, lerp(1.6, 1.66, d), lerp(sh.z + 0.55, sh.z + 0.05, d));
    final k = mid + (pulley - mid).unit() * math.sqrt(0.0625 - spread * spread);
    for (final s in sides) {
      final h = mid + V(s * spread, 0.0, 0.0);
      p.grip(s, h, V(s * 1.0, 0.3, -0.6), V(-s * 1.0, 0.0, 0.4));
      p.rod(h, k, 0.012, Tone.rubber);
    }
    p.tower(0.0, 1.15, pulley, k);
  }),
  'tricep_pushdown': () => _pushdown(false),
  'rope_pushdown': () => _pushdown(true),
  'leg_press': () => _legPress(false),
  'leg_press_calf_raise': () => _legPress(true),
  'leg_curl': () => Motion(const Tempo(1.0, 0.5, 2.0, 0.6), (p, d) {
    p.pelvis(const V(0.0, 0.72, 0.0), pitch: 90.0);
    p.spine(chest: -4.0);
    p.head(nod: -30.0);
    p.rest(0.66, [Bone.pelvis, Bone.waist, Bone.chest]);
    for (final s in sides) {
      p.leg(s, knee: lerp(5.0, 115.0, d));
    }
    final roll = p[Bone.shin(l)].at(0.0, 0.37, -0.1);
    final knee = p[Bone.shin(l)].o;
    p.rod(V(-0.2, roll.y, roll.z), V(0.2, roll.y, roll.z), 0.05, Tone.pad);
    p.rod(V(-0.24, knee.y, knee.z), V(-0.24, roll.y, roll.z), 0.02);
    p.disc(V(-0.24, knee.y, knee.z), V.left, 0.05, 0.04, Tone.metal);
    p.rod(V(-0.24, 0.0, knee.z), V(-0.24, knee.y, knee.z), 0.03);
    const bar = V(0.0, 0.48, 0.72);
    p.hold(bar, 0.44, const V(0.0, 0.0, -1.0), const V(1.0, 0.4, -0.3));
    p.rod(bar + const V(-0.3, 0.0, 0.0), bar + const V(0.3, 0.0, 0.0), 0.014);
    for (final s in sides) {
      p.rod(V(s * 0.3, 0.0, bar.z), bar + V(s * 0.3, 0.0, 0.0), 0.02);
    }
    p.block(Frame.world.moved(const V(0.0, 0.62, 0.09)), 0.32, 0.08, 0.94);
    p.blockAt(0.0, -0.2, 0.12, 0.58, 0.12, Tone.metal);
    p.blockAt(0.0, 0.4, 0.12, 0.58, 0.12, Tone.metal);
  }),
  'leg_extension': () => Motion(const Tempo(1.0, 0.5, 2.0, 0.6), (p, d) {
    p.pelvis(const V(0.0, 0.6, 0.0), pitch: -10.0);
    p.spine(waist: -4.0, chest: 4.0);
    p.head(nod: 8.0);
    p.rest(0.5, [Bone.pelvis]);
    p.sitOn(0.5, -0.24, 0.28, () {
      for (final s in sides) {
        p.leg(s, raise: 80.0, knee: lerp(90.0, 5.0, d));
      }
    });
    final roll = p[Bone.shin(l)].at(0.0, 0.36, 0.1);
    final knee = p[Bone.shin(l)].o;
    p.rod(V(-0.2, roll.y, roll.z), V(0.2, roll.y, roll.z), 0.05, Tone.pad);
    p.rod(V(-0.25, knee.y, knee.z), V(-0.25, roll.y, roll.z), 0.02);
    p.disc(V(-0.25, knee.y, knee.z), V.left, 0.05, 0.04, Tone.metal);
    final hipMid = p[Bone.pelvis].o;
    for (final s in sides) {
      final h = V(s * 0.3, 0.56, hipMid.z + 0.05);
      p.grip(s, h, V(s * 0.5, 0.0, -1.0), V(-s * 1.0, 0.0, 0.0));
      p.rod(h + const V(0.0, 0.0, -0.1), h + const V(0.0, 0.0, 0.1), 0.014);
      p.rod(h + const V(0.0, 0.0, -0.1), V(h.x, 0.0, h.z - 0.1), 0.02);
    }
    final sh = p.shouldersAt;
    final front = p[Bone.chest].z;
    final mid = lerpV(hipMid, sh, 0.55);
    p.block(
      Frame.along(
        mid - front * (p.backOf(mid, front) + 0.04),
        (sh - hipMid).unit(),
        front,
      ),
      0.4,
      0.6,
      0.08,
    );
    p.block(Frame.world.moved(const V(0.0, 0.46, 0.02)), 0.4, 0.08, 0.52);
    p.blockAt(0.0, hipMid.z - 0.05, 0.3, 0.42, 0.4, Tone.metal);
  }),
  'calf_raise': () => Motion(const Tempo(1.0, 0.6, 1.6, 0.6), balance: true, (
    p,
    d,
  ) {
    final rise = lerp(-18.0, 35.0, d);
    p.pelvis(V(0.0, 0.07 + stand + ankle(V.zero, rise).y - Build.ankle, 0.0));
    p.spine(waist: -6.0, chest: 3.0);
    for (final s in sides) {
      p.plant(s, V(s * 0.13, 0.1, 0.1), out: 8.0, rise: rise, edge: true);
    }
    for (final s in sides) {
      p.arm(
        s,
        raise: 4.0,
        plane: 30.0,
        elbow: 5.0,
        fist: true,
        clear: p.hang(0.06),
      );
    }
    p.bells();
    p.carry(0.3, (p.hand(l) + p.hand(r)) * 0.5);
    p.blockAt(0.0, 0.23, 0.7, 0.1, 0.3);
  }),
  'kettlebell_swing': () => _swing(true),
  'cable_pull_through': () => _swing(false),
  'farmers_carry': () => sideToSide(const Tempo(0.3, 0.1, 0.3, 0.1), (p, d, s) {
    p.pelvis(const V(0.0, stand - 0.01, 0.0));
    p.spine(waist: -6.0, chest: 4.0);
    p.shoulders(up: -0.01);
    p.plant(-s, V(-s * 0.1, 0.0, 0.1), out: 6.0);
    p.plant(s, V(s * 0.1, 0.1 * d, 0.1 + 0.08 * d), out: 6.0, rise: 15 * d);
    for (final s in sides) {
      p.arm(
        s,
        raise: 4.0,
        plane: 30.0,
        elbow: 5.0,
        fist: true,
        clear: p.hang(0.08),
      );
    }
    p.bells(0.07);
    p.carry(0.5, (p.hand(l) + p.hand(r)) * 0.5);
  }),
};
