import 'dart:math' as math;

import 'accessories.dart';
import 'body.dart';
import 'lifts.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';
import 'stretches.dart';

void _seated(
  Poser p, {
  double lean = 0.0,
  double seat = 0.5,
  bool pad = true,
  void Function()? legs,
}) {
  p.pelvis(const V(0.0, 0.6, 0.0), pitch: -lean);
  p.spine(waist: -4.0, chest: 2.0);
  p.head(nod: 4.0);
  p.rest(seat, [Bone.pelvis]);
  p.sitOn(
    seat,
    -0.22,
    0.24,
    legs ??
        () {
          for (final s in sides) {
            p.plant(s, V(s * 0.2, 0.0, 0.5), out: 10.0);
          }
        },
  );
  final hip = p[Bone.pelvis].o;
  p.block(
    Frame.world.moved(V(0.0, seat - 0.04, hip.z + 0.02)),
    0.4,
    0.08,
    0.46,
  );
  p.blockAt(0.0, hip.z - 0.02, 0.1, seat - 0.08, 0.1, Tone.metal);
  if (pad) {
    final sh = p.shouldersAt;
    final front = p[Bone.chest].z;
    final mid = lerpV(hip, sh, 0.6);
    p.block(
      Frame.along(
        mid - front * (p.backOf(mid, front) + 0.04),
        (sh - hip).unit(),
        front,
      ),
      0.4,
      0.75,
      0.08,
    );
  }
}

void _flatBench(Poser p) {
  p.shoulders(up: -0.015, fwd: -0.03);
  p.trunk(
    const V(0.0, 0.6, 0.3),
    const V(0.0, 0.62, -0.2),
    waist: -10.0,
    chest: -8.0,
  );
  p.head(nod: 22.0);
  p.rest(padTop, [Bone.pelvis, Bone.chest]);
  for (final s in sides) {
    p.plant(s, V(s * 0.3, 0.0, 0.85), out: 18.0);
  }
  p.block(
    Frame.world.moved(const V(0.0, padTop - 0.04, -0.12)),
    0.29,
    0.08,
    1.2,
  );
  p.blockAt(0.0, -0.45, 0.12, padTop - 0.08, 0.12, Tone.metal);
  p.blockAt(0.0, 0.3, 0.12, padTop - 0.08, 0.12, Tone.metal);
}

void _inclineBench(Poser p, [double back = 55.0]) {
  const hip = V(0.0, 0.55, 0.15);
  final a = back * deg;
  p.trunk(
    hip,
    hip + V(0.0, 0.51 * math.sin(a), -0.51 * math.cos(a)),
    waist: -8.0,
    chest: -6.0,
  );
  p.head(nod: 10.0);
  for (final s in sides) {
    p.plant(s, V(s * 0.25, 0.0, 0.75), out: 12.0);
  }
  final sh = p.shouldersAt;
  final front = p[Bone.chest].z;
  final up = (sh - hip).unit();
  final mid = lerpV(hip, sh, 0.55);
  p.block(
    Frame.along(mid - front * (p.backOf(mid, front) + 0.04), up, front),
    0.25,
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
}

void _dumbbellPress(Poser p, double d) {
  final sh = p.shouldersAt;
  final front = p[Bone.chest].z;
  final down = (p[Bone.pelvis].o - sh).unit();
  for (final s in sides) {
    final out = (V(s * 0.75, 0.0, 0.0) + down * 0.55 - front * 0.55).unit();
    final el = p.shoulder(s) + lerpV(V.up, out, d).unit() * Build.upperArm;
    p.grip(s, el + V.up * (Build.forearm + Build.grip), out, V.fwd);
    p.dumbbell(p.hand(s), V.left, 0.07);
  }
}

void _barPress(Poser p, double d, double grip, double at, V pole) {
  final sh = p.shouldersAt;
  final top = V(0.0, sh.y + drop(grip), sh.z + 0.02);
  final c = p[Bone.chest];
  final on = c.at(0.0, at, 0.0);
  final lay =
      on +
      c.z * (p.proud([Bone.chest], on, c.z, r: 0.026, across: V.left) + 0.014);
  final chest = V(0.0, lay.y, lay.z);
  final bar = V(0.0, lerp(top.y, chest.y, d), lerp(top.z, chest.z, d * d));
  p.hold(bar, grip, const V(0.0, 0.3, 1.0), pole);
  p.barbell(bar);
  for (final s in sides) {
    p.rod(
      V(s * 0.55, 0.0, top.z - 0.08),
      V(s * 0.55, top.y + 0.05, top.z - 0.08),
      0.03,
    );
  }
}

/// Sweeps straight arms from [from] to [to] degrees round the shoulders, one
/// arm [over] degrees above the other where they cross.
void _sweep(
  Poser p,
  double d,
  double from,
  double to,
  double elbow, [
  double over = 0.0,
]) {
  for (final s in sides) {
    p.arm(
      s,
      raise: 85 + s * over * (1 - d),
      plane: lerp(from, to, d),
      elbow: elbow,
      pronate: 90.0,
      fist: true,
    );
  }
}

void _fly(Poser p, double d) {
  for (final s in sides) {
    final dir = lerpV(V.up, V(s * 1.0, -0.12, 0.0), d).unit();
    p.grip(
      s,
      p.shoulder(s) + dir * (Build.arm - 0.03),
      lerpV(V(s * 1.0, 0.0, 0.0), const V(0.0, -1.0, 0.2), d),
      lerpV(V(-s * 1.0, 0.0, 0.0), V.up, d),
    );
    p.dumbbell(p.hand(s), V.fwd, 0.07);
  }
}

void _chestPad(Poser p, [double on = -0.03]) {
  final c = p[Bone.chest];
  final at = c.at(0.0, on, 0.0);
  p.block(
    Frame.along(
      at + c.z * (p.proud([Bone.chest, Bone.waist], at, c.z, r: 0.2) + 0.04),
      c.y,
      c.z,
    ),
    0.36,
    0.2,
    0.08,
  );
}

Motion _wristCurl(bool reverse) =>
    Motion(const Tempo(0.8, 0.3, 1.2, 0.4), (p, d) {
      _seated(p, lean: -60.0, pad: false);
      p.head(nod: 10.0);
      for (final s in sides) {
        p.arm(
          s,
          raise: 42.0,
          plane: 90.0,
          elbow: 98.0,
          pronate: reverse ? 180.0 : 0.0,
          wrist: reverse ? lerp(40.0, -35.0, d) : lerp(-40.0, 35.0, d),
          fist: true,
        );
      }
      p.bells();
    });

Motion _pecDeck(bool reverse) =>
    Motion(const Tempo(1.0, 0.4, 1.6, 0.6), yaw: reverse ? 65 : null, (p, d) {
      _seated(p, lean: reverse ? -12.0 : 4.0, pad: !reverse);
      if (reverse) {
        _chestPad(p);
        _sweep(p, d, 88.0, -2.0, 12.0);
      } else {
        _sweep(p, d, 0.0, 100.0, 25.0);
      }
      final sh = p.shouldersAt;
      for (final s in sides) {
        final h = p.hand(s);
        p.rod(h - V.up * 0.08, h + V.up * 0.08, 0.014);
        p.rod(
          h + V.up * 0.08,
          V(s * 0.08, sh.y + 0.42, sh.z + (reverse ? 0.35 : -0.05)),
          0.02,
        );
      }
      p.block(
        Frame.world.moved(V(0.0, sh.y + 0.46, sh.z + (reverse ? 0.35 : -0.05))),
        0.3,
        0.08,
        0.12,
        Tone.metal,
      );
    });

void _handle(Poser p, int s, V pulley) {
  final h = p.hand(s);
  p.rod(h - p[Bone.hand(s)].x * 0.06, h + p[Bone.hand(s)].x * 0.06, 0.012);
  p.tower(pulley.x + s * 0.06, pulley.z, pulley, h);
}

Motion _shoulderPress(bool machine) => Motion(const Tempo(1.2, 0.3, 1.6, 0.8), (
  p,
  d,
) {
  _seated(p, lean: 6.0);
  p.head(nod: 2.0);
  for (final s in sides) {
    final out = V(s * 1.0, -0.2, 0.18).unit();
    final el =
        p.shoulder(s) +
        lerpV(out, V(s * 0.12, 1.0, 0.04).unit(), d).unit() * Build.upperArm;
    p.grip(s, el + V.up * (Build.forearm + Build.grip), out, V.fwd);
    final h = p.hand(s);
    if (machine) {
      p.rod(h - V.left * 0.1, h + V.left * 0.1, 0.014);
      p.rod(h + V(s * 0.1, 0.0, 0.0), V(s * 0.42, h.y - 0.1, h.z - 0.2), 0.02);
    } else {
      p.dumbbell(h, V.left, 0.06);
    }
  }
  if (machine) {
    for (final s in sides) {
      p.rod(V(s * 0.42, 0.0, -0.3), V(s * 0.42, 1.9, -0.3), 0.03);
    }
  }
});

Motion _hipMachine(bool out) => Motion(const Tempo(1.0, 0.5, 1.6, 0.6), (p, d) {
  final open = out ? d : 1 - d;
  p.pelvis(const V(0.0, 0.6, 0.0), pitch: -14.0);
  p.spine(waist: -4.0, chest: 2.0);
  p.head(nod: 8.0);
  p.rest(0.5, [Bone.pelvis]);
  p.sitOn(0.5, -0.22, 0.24, () {
    for (final s in sides) {
      p.leg(
        s,
        raise: 78.0,
        plane: lerp(out ? 88.0 : 84.0, 58.0, open),
        knee: 80.0,
        ankle: 10.0,
      );
    }
  });
  final hip = p[Bone.pelvis].o;
  p.block(Frame.world.moved(V(0.0, 0.46, hip.z + 0.02)), 0.4, 0.08, 0.46);
  p.blockAt(0.0, hip.z - 0.02, 0.1, 0.42, 0.1, Tone.metal);
  final sh = p.shouldersAt;
  final front = p[Bone.chest].z;
  final mid = lerpV(hip, sh, 0.6);
  p.block(
    Frame.along(
      mid - front * (p.backOf(mid, front) + 0.04),
      (sh - hip).unit(),
      front,
    ),
    0.4,
    0.75,
    0.08,
  );
  for (final s in sides) {
    final t = p[Bone.thigh(s)];
    final at = t.at(0.0, Build.thigh - 0.06, 0.0);
    final n = t.y.cross(V.up).unit() * (out ? -s.toDouble() : s.toDouble());
    final pad =
        at +
        n * (p.proud([Bone.thigh(s), Bone.shin(s)], at, n, r: 0.14) + 0.03);
    p.block(Frame.along(pad, V.up, n), 0.2, 0.24, 0.06);
    final f = p[Bone.foot(s)];
    final sole = V(
      f.o.x,
      p.lowest([Bone.foot(s), Bone.toes(s)]) - 0.015,
      f.o.z + 0.05,
    );
    p.block(Frame.world.moved(sole), 0.12, 0.03, 0.22, Tone.metal);
    final down = V(pad.x, sole.y, pad.z);
    p.rod(pad - V.up * 0.12, down, 0.015);
    p.rod(down, sole + V(n.x, 0.0, n.z).unit() * 0.06, 0.015);
    p.grip(
      s,
      V(s * 0.28, 0.52, hip.z),
      V(s * 0.6, 0.3, -0.6),
      V(-s * 1.0, 0.0, 0.0),
    );
    p.rod(
      V(s * 0.28, 0.44, hip.z - 0.1),
      V(s * 0.28, 0.44, hip.z + 0.1),
      0.014,
    );
  }
});

final Map<String, Make> gym = {
  'pec_deck': () => _pecDeck(false),
  'reverse_pec_deck': () => _pecDeck(true),
  'cable_rear_delt_fly': () =>
      Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, (p, d) {
        p.standTall(2.0);
        _sweep(p, d, 118.0, -4.0, 8.0, 6.0);
        for (final s in sides) {
          final h = p.hand(s);
          p.rod(
            h - p[Bone.hand(s)].x * 0.06,
            h + p[Bone.hand(s)].x * 0.06,
            0.012,
          );
          p.tower(-s * 0.95, 0.85, V(-s * 0.9, 1.4, 0.85), h);
        }
      }),
  'dumbbell_bench_press': () => Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
    _flatBench(p);
    _dumbbellPress(p, d);
  }),
  'incline_bench_press': () => Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
    p.shoulders(up: -0.01, fwd: -0.03);
    _inclineBench(p);
    final front = p[Bone.chest].z;
    final down = (p[Bone.pelvis].o - p.shouldersAt).unit();
    _barPress(
      p,
      d,
      0.62,
      0.17,
      const V(0.75, 0.0, 0.0) + down * 0.55 - front * 0.55,
    );
  }),
  'close_grip_bench_press': () =>
      Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
        _flatBench(p);
        _barPress(p, d, 0.42, 0.11, const V(0.35, -1.0, 0.7));
      }),
  'machine_chest_press': () => Motion(const Tempo(1.0, 0.3, 1.6, 0.6), (p, d) {
    _seated(p, lean: 8.0);
    final sh = p.shouldersAt;
    final c = p[Bone.chest];
    final y = sh.y - 0.12;
    final skin = p.proud([Bone.chest], V(0.0, y, c.o.z), V.fwd, r: 0.15);
    for (final s in sides) {
      final near = V(s * 0.26, y, c.o.z + skin + 0.1);
      final far = V(
        s * 0.2,
        y,
        sh.z +
            math.sqrt(Build.arm * Build.arm - 0.12 * 0.12 - 0.02 * 0.02) -
            0.03,
      );
      final h = lerpV(near, far, d);
      p.grip(s, h, V(s * 1.0, -0.5, -0.4), V(-s * 1.0, 0.0, 0.0));
      p.rod(h - V.up * 0.07, h + V.up * 0.07, 0.014);
      final out = V(s * 0.56, h.y - 0.07, h.z);
      p.rod(h - V.up * 0.07, out, 0.02);
      p.rod(out, V(s * 0.56, sh.y + 0.25, sh.z - 0.2), 0.02);
      p.rod(V(s * 0.56, 0.0, sh.z - 0.2), V(s * 0.56, 1.9, sh.z - 0.2), 0.03);
    }
  }),
  'dumbbell_shoulder_press': () => _shoulderPress(false),
  'machine_shoulder_press': () => _shoulderPress(true),
  'cable_lateral_raise': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, side: l, (p, d) {
        p.standTall(4.0);
        p.arm(
          l,
          raise: lerp(14.0, 85.0, d),
          plane: 25.0,
          elbow: 15.0,
          fist: true,
          clear: p.hang(0.06),
        );
        _handle(p, l, const V(-0.4, 0.12, 0.3));
      }),
  't_bar_row': () => Motion(
    const Tempo(0.9, 0.3, 1.5, 0.6),
    balance: true,
    yaw: 80,
    (p, d) {
      const hip = V(0.0, 0.86, -0.2);
      p.trunk(hip, hip + const V(0.0, 0.36, 0.36), waist: -3.0, chest: 3.0);
      p.shoulders(fwd: lerp(0.03, -0.04, d));
      p.head(nod: -12.0);
      final sh = p.shouldersAt;
      final hang = V(0.0, sh.y - drop(0.14), sh.z);
      final c = p[Bone.chest];
      final on = c.at(0.0, 0.0, 0.0);
      final lay =
          on +
          c.z * (p.proud([Bone.chest, Bone.waist], on, c.z, r: 0.06) + 0.07);
      final touch = V(0.0, lay.y, lay.z);
      final h = lerpV(hang, touch, d);
      p.carry(0.5, h);
      p.hold(
        h,
        0.14,
        const V(-1.0, 0.0, 0.0),
        const V(0.7, 0.5, -0.8),
        across: false,
      );
      const pivot = V(0.0, 0.03, -0.95);
      final along = (h - pivot).unit();
      final end = h + along * 0.3;
      p.rod(pivot, end, 0.025);
      for (final s in sides) {
        p.rod(h + V(s * 0.07, 0.0, 0.0), h + along * 0.06 + V.up * 0.03, 0.012);
      }
      p.disc(end - along * 0.05, along, 0.14, 0.06);
      p.disc(pivot, V.left, 0.06, 0.08, Tone.metal);
      p.feet(width: 0.5, ahead: 0.05, out: 15.0);
    },
  ),
  'chest_supported_row': () =>
      Motion(const Tempo(0.9, 0.3, 1.5, 0.6), yaw: 60, (p, d) {
        const a = 45.0 * deg;
        const hip = V(0.0, 0.82, -0.3);
        p.trunk(
          hip,
          hip + V(0.0, 0.51 * math.cos(a), 0.51 * math.sin(a)),
          waist: -2.0,
          chest: 2.0,
        );
        p.shoulders(fwd: lerp(0.04, -0.04, d));
        p.head(nod: -20.0);
        for (final s in sides) {
          p.plant(s, V(s * 0.14, 0.0, hip.z - 0.42), out: 8.0, rise: 25.0);
        }
        final c = p[Bone.chest];
        final mid = lerpV(hip, p.shouldersAt, 0.55);
        p.block(
          Frame.along(
            mid +
                c.z *
                    (p.proud(
                          [Bone.pelvis, Bone.waist, Bone.chest],
                          mid,
                          c.z,
                          r: 0.3,
                        ) +
                        0.04),
            c.y,
            c.z,
          ),
          0.3,
          0.75,
          0.08,
        );
        p.blockAt(0.0, mid.z + 0.25, 0.1, mid.y - 0.2, 0.1, Tone.metal);
        for (final s in sides) {
          final sh = p.shoulder(s);
          final h = lerpV(
            V(sh.x + s * 0.03, sh.y - 0.6, sh.z + 0.02),
            sh + V(s * 0.06, -0.2, -0.22),
            d,
          );
          p.grip(s, h, V(s * 0.3, 0.6, -1.0), V(-s * 1.0, 0.0, 0.0));
          p.dumbbell(h, V.fwd, 0.06);
        }
      }),
  'straight_arm_pulldown': () =>
      Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, yaw: -145, (p, d) {
        p.standTall(18.0, 0.32);
        for (final s in sides) {
          p.arm(
            s,
            raise: lerp(118.0, 22.0, d),
            plane: 84.0,
            elbow: 8.0,
            pronate: 180.0,
            fist: true,
            clear: 4.0,
          );
        }
        final mid = (p.hand(l) + p.hand(r)) * 0.5;
        p.rod(
          mid + const V(-0.32, 0.0, 0.0),
          mid + const V(0.32, 0.0, 0.0),
          0.014,
        );
        p.tower(0.0, 1.25, const V(0.0, 2.1, 1.15), mid);
      }),
  'shrug': () =>
      Motion(const Tempo(0.8, 0.6, 1.2, 0.6), balance: true, yaw: 145, (p, d) {
        p.standTall(2.0);
        p.shoulders(up: lerp(-0.01, 0.05, d));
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
      }),
  'preacher_curl': () => Motion(const Tempo(1.0, 0.3, 2.0, 0.6), (p, d) {
    _seated(p, lean: 4.0, pad: false);
    const slope = 30.0 * deg;
    final arm = V(0.0, -math.sin(slope), math.cos(slope));
    final face = V(0.0, math.cos(slope), math.sin(slope));
    final tilt = lerp(25.0, 140.0, d) * deg - slope;
    final fore = V(0.0, math.sin(tilt), math.cos(tilt));
    for (final s in sides) {
      final el =
          p.shoulder(s) + (arm + V(s * 0.12, 0.0, 0.0)).unit() * Build.upperArm;
      p.grip(
        s,
        el + fore * (Build.forearm + Build.grip),
        V(s * 0.2, -0.6, -0.4),
        V(0.0, math.cos(tilt), -math.sin(tilt)),
        V.left,
      );
    }
    final at = (p.shoulder(l) + p.shoulder(r)) * 0.5 + arm * 0.33;
    final pad =
        at -
        face *
            (p.proud(
                  [Bone.armL, Bone.armR],
                  at,
                  -face,
                  r: 0.12,
                  across: V.left,
                ) +
                0.03);
    p.block(Frame.along(pad, arm, face), 0.5, 0.2, 0.06);
    final edge = pad + arm * 0.1 - face * 0.03;
    final post = V(0.0, edge.y, math.max(edge.z, p[Bone.shinL].o.z + 0.16));
    p.rod(edge, post, 0.03);
    p.rod(post, V(0.0, 0.0, post.z), 0.03);
    final mid = (p.hand(l) + p.hand(r)) * 0.5;
    p.barbell(mid, plate: 0.14, half: 0.38, sleeve: 0.16);
  }),
  'incline_dumbbell_curl': () =>
      Motion(const Tempo(1.0, 0.3, 2.0, 0.6), (p, d) {
        _inclineBench(p, 64.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: 26.0,
            plane: -90.0,
            elbow: lerp(10.0, 120.0, d),
            pronate: 0.0,
            fist: true,
            clear: 22.0,
          );
          p.dumbbell(p.hand(s), p[Bone.hand(s)].x, 0.06);
        }
      }),
  'cable_curl': () => Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (
    p,
    d,
  ) {
    p.pelvis(const V(0.0, stand, 0.0), pitch: 2.0);
    p.spine(waist: -6.0, chest: 3.0);
    p.shoulders(fwd: -0.01);
    for (final s in sides) {
      p.arm(
        s,
        raise: 8 + 8 * d,
        plane: 80.0,
        elbow: lerp(8.0, 140.0, d),
        pronate: 0.0,
        fist: true,
        clear: atMost(p.hang(), 9.0),
      );
    }
    final mid = (p.hand(l) + p.hand(r)) * 0.5;
    p.rod(mid + const V(-0.3, 0.0, 0.0), mid + const V(0.3, 0.0, 0.0), 0.014);
    p.tower(0.0, 0.7, const V(0.0, 0.12, 0.62), mid);
    p.feet(width: 0.3, ahead: 0.1, out: 8.0);
  }),
  'dumbbell_curl': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (p, d) {
        p.standTall(2.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: 5 + 10 * d,
            plane: 80.0,
            elbow: lerp(8.0, 135.0, d),
            pronate: lerp(90.0, 0.0, phase(d, 0.1, 0.5)),
            fist: true,
            clear: lerp(p.hang(0.072), p.hang(), phase(d, 0.05, 0.45)),
          );
        }
        p.bells();
        p.carry(0.15, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'skullcrusher': () => Motion(const Tempo(1.8, 0.3, 1.0, 0.6), (p, d) {
    _flatBench(p);
    final turn = lerp(8.0, 110.0, d) * deg;
    final up = V(0.0, math.cos(12 * deg), -math.sin(12 * deg));
    for (final s in sides) {
      final el =
          p.shoulder(s) + (up + V(s * 0.08, 0.0, 0.0)).unit() * Build.upperArm;
      final h =
          el +
          V(-s * 0.03, math.cos(12 * deg + turn), -math.sin(12 * deg + turn)) *
              (Build.forearm + Build.grip);
      p.grip(
        s,
        h,
        el - p.shoulder(s),
        V(0.0, math.sin(turn), math.cos(turn)),
        V.left,
      );
    }
    p.barbell(
      (p.hand(l) + p.hand(r)) * 0.5,
      plate: 0.14,
      half: 0.38,
      sleeve: 0.16,
    );
  }),
  'front_squat': () => Motion(const Tempo(1.7, 0.25, 1.2, 1.0), balance: true, (
    p,
    d,
  ) {
    p.pelvis(
      V(0.0, lerp(stand - 0.015, 0.45, d), -0.14 * d),
      pitch: 4 + 26 * d,
    );
    p.spine(waist: -10 - 6 * d, chest: 6 - 10 * d);
    p.head(nod: -10.0);
    p.shoulders(up: 0.03);
    final c = p[Bone.chest];
    final at = p.shouldersAt + c.y * 0.03;
    final bar =
        at +
        c.z *
            (p.proud([Bone.chest, Bone.neck], at, c.z, r: 0.014, across: c.x) +
                0.016);
    final fingers = c.y * -0.5 - c.z * 0.866;
    final face = c.y * 0.866 - c.z * 0.5;
    for (final s in sides) {
      p.palm(
        s,
        bar + c.x * (s * 0.24) + c.y * 0.011,
        fingers,
        V(-s * 0.1, -0.1, 1.0),
        face.turn(fingers, s * 46.0),
      );
      // The elbow search flips between two answers here, and the arm snaps.
      p.reached[s == l ? 0 : 1] = false;
    }
    p.carry(0.9, bar);
    p.barbell(bar);
    p.feet(width: 0.42, ahead: 0.12, out: 22.0);
  }),
  'hack_squat': () => Motion(const Tempo(1.7, 0.3, 1.2, 0.9), yaw: 60, (p, d) {
    const lean = 22.0 * deg;
    final up = V(0.0, math.cos(lean), -math.sin(lean));
    final hip = const V(0.0, 0.88, -0.05) - up * (0.38 * d);
    p.trunk(
      hip,
      hip + up * p.trunkLength(waist: -4.0, chest: 2.0),
      waist: -4.0,
      chest: 2.0,
    );
    p.head(nod: 6.0);
    for (final s in sides) {
      p.plant(s, V(s * 0.15, 0.06, 0.45), out: 15.0);
    }
    final front = p[Bone.chest].z;
    final sh = p.shouldersAt;
    final mid = lerpV(hip, sh, 0.5);
    final sled = mid - front * (p.backOf(mid, front) + 0.04);
    p.block(Frame.along(sled, up, front), 0.32, 0.9, 0.08);
    for (final s in sides) {
      final top =
          p.shoulder(s) +
          V.up * (p.proud([Bone.chest], p.shoulder(s), V.up, r: 0.06) + 0.045);
      p.block(Frame.world.moved(top), 0.12, 0.08, 0.22);
      final h = V(s * 0.3, sh.y - 0.02, sh.z + 0.12);
      p.grip(s, h, V(s * 0.6, -1.0, -0.2), V(-s * 1.0, 0.0, 0.0));
      p.rod(h - V.up * 0.08, h + V.up * 0.08, 0.014);
      final behind = sled - front * 0.07 + V(s * 0.2, 0.0, 0.0);
      final rail = behind - up * ((behind.y - 0.06) / up.y);
      p.rod(rail, rail + up * 2.0, 0.03);
      p.rod(behind - up * 0.3, behind - up * 0.3 + front * 0.07, 0.02);
    }
    p.block(
      Frame.world.moved(const V(0.0, 0.03, 0.35)),
      0.7,
      0.06,
      0.7,
      Tone.metal,
    );
  }),
  'lunge': () => Motion(const Tempo(1.6, 0.3, 1.2, 0.8), balance: true, (p, d) {
    p.pelvis(V(0.0, lerp(0.8, 0.48, d), 0.0), pitch: -2.0);
    p.spine(waist: -4.0, chest: 3.0);
    p.head(nod: 4.0);
    p.plant(l, const V(0.09, 0.0, 0.45), out: 5.0);
    p.plant(
      r,
      const V(-0.09, 0.0, -0.42),
      out: 0.0,
      rise: lerp(35.0, 60.0, d),
      knee: V.down,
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
  }),
  'hip_thrust': () => Motion(const Tempo(1.0, 0.6, 1.6, 0.6), (p, d) {
    final a = lerp(-26.0, 0.0, d) * deg;
    const sh = V(0.0, 0.5, 0.0);
    final len = p.trunkLength(waist: -4.0, chest: 0.0);
    p.trunk(sh + V(0.0, len * math.sin(a), len * math.cos(a)), sh, waist: -4.0);
    p.head(nod: lerp(30.0, 45.0, d));
    for (final s in sides) {
      p.plant(s, V(s * 0.2, 0.0, 0.8), out: 10.0);
    }
    final pv = p[Bone.pelvis];
    final top = pv.at(0.0, -0.02, 0.0);
    final at =
        top +
        pv.z *
            (p.proud(
                  [Bone.pelvis, Bone.waist, Bone.thighL, Bone.thighR],
                  top,
                  pv.z,
                  r: 0.08,
                  across: V.left,
                ) +
                0.016);
    final bar = V(0.0, at.y, at.z);
    p.hold(bar, 0.6, const V(0.0, -1.0, 0.0), const V(1.0, 0.3, -0.4));
    p.barbell(bar);
    final back = p.proud([Bone.chest], V(0.0, sh.y, -0.05), V.down, r: 0.12);
    p.block(
      Frame.world.moved(V(0.0, (sh.y - back - 0.01) / 2, -0.22)),
      1.1,
      sh.y - back - 0.01,
      0.36,
    );
  }),
  'seated_calf_raise': () => Motion(const Tempo(1.0, 0.6, 1.6, 0.6), (p, d) {
    final rise = lerp(-15.0, 30.0, d);
    _seated(
      p,
      lean: -6.0,
      pad: false,
      legs: () {
        for (final s in sides) {
          p.plant(s, V(s * 0.14, 0.1, 0.45), out: 6.0, rise: rise, edge: true);
        }
      },
    );
    final knee = p[Bone.shinL].o;
    final top =
        knee.y +
        p.proud(
          [Bone.thighL, Bone.thighR],
          V(0.0, knee.y, knee.z - 0.08),
          V.up,
          r: 0.05,
          across: V.left,
        ) -
        knee.y;
    final pad = V(0.0, knee.y + top + 0.04, knee.z - 0.08);
    p.rod(
      pad + const V(-0.25, 0.0, 0.0),
      pad + const V(0.25, 0.0, 0.0),
      0.04,
      Tone.pad,
    );
    for (final s in sides) {
      p.grip(
        s,
        pad + V(s * 0.3, 0.0, 0.0),
        V(s * 1.0, 0.0, -0.4),
        V.down,
        V.left,
      );
    }
    for (final s in sides) {
      p.rod(pad + V(s * 0.3, -0.0, 0.0), V(s * 0.38, 0.0, pad.z), 0.02);
    }
    p.blockAt(0.0, 0.54, 0.5, 0.1, 0.22);
  }),
  'hip_abduction': () => _hipMachine(true),
  'hip_adduction': () => _hipMachine(false),
  'back_extension': () => Motion(const Tempo(1.2, 0.4, 1.6, 0.6), (p, d) {
    final pitch = lerp(125.0, 45.0, d);
    p.pelvis(const V(0.0, 0.95, 0.0), pitch: pitch);
    p.spine(waist: lerp(10.0, -2.0, d), chest: lerp(6.0, 0.0, d));
    p.head(nod: lerp(10.0, -15.0, d));
    for (final s in sides) {
      p.leg(s, raise: pitch - 45.0, ankle: 10.0);
    }
    for (final s in sides) {
      p.arm(s, raise: 30.0, plane: 140.0, elbow: 120.0, fist: true);
    }
    final legs = V(0.0, -math.sin(45 * deg), -math.cos(45 * deg));
    final n = V(0.0, -math.cos(45 * deg), math.sin(45 * deg));
    final at = p[Bone.pelvis].o + legs * 0.3;
    p.block(
      Frame.along(
        at +
            n *
                (p.proud(
                      [Bone.thighL, Bone.thighR, Bone.pelvis],
                      at,
                      n,
                      r: 0.2,
                    ) +
                    0.04),
        legs,
        -n,
      ),
      0.36,
      0.3,
      0.08,
    );
    final ankleAt = p[Bone.footL].o;
    final back =
        ankleAt -
        legs * 0.06 -
        n *
            (p.proud(
                  [Bone.shinL, Bone.shinR],
                  ankleAt - legs * 0.06,
                  -n,
                  r: 0.05,
                ) +
                0.045);
    p.rod(V(-0.2, back.y, back.z), V(0.2, back.y, back.z), 0.04, Tone.pad);
    p.rod(V(0.0, 0.0, at.z), at + n * 0.15, 0.04);
    p.rod(V(0.0, 0.0, back.z), V(0.0, back.y, back.z), 0.03);
  }),
  'goblet_squat': () =>
      Motion(const Tempo(1.7, 0.25, 1.2, 1.0), balance: true, (p, d) {
        p.pelvis(
          V(0.0, lerp(stand - 0.015, 0.46, d), -0.18 * d),
          pitch: 6 + 30 * d,
        );
        p.spine(waist: -10 + 6 * d, chest: 6.0);
        p.head(nod: 6 + 6 * d);
        final c = p[Bone.chest];
        final on = c.at(0.0, 0.16, 0.0);
        final held = on + c.z * (p.proud([Bone.chest], on, c.z, r: 0.1) + 0.11);
        for (final s in sides) {
          p.grip(
            s,
            held + V(s * 0.03, 0.0, 0.0),
            V(s * 0.25, -1.0, 0.2),
            V(-s * 1.0, 0.0, 0.0),
          );
        }
        p.dumbbell(held, V.up, 0.07);
        p.carry(0.15, held);
        p.feet(width: 0.5, ahead: 0.12, out: 25.0);
      }),
  'dumbbell_fly': () => Motion(const Tempo(1.6, 0.3, 1.2, 0.8), (p, d) {
    _flatBench(p);
    _fly(p, d);
  }),
  'seated_leg_curl': () => Motion(const Tempo(1.0, 0.5, 1.8, 0.6), (p, d) {
    _seated(
      p,
      lean: 12.0,
      legs: () {
        for (final s in sides) {
          p.leg(
            s,
            raise: 84.0,
            plane: 90.0,
            knee: lerp(8.0, 100.0, d),
            ankle: 10.0,
          );
        }
      },
    );
    final t = p[Bone.thighL];
    final knee = t.at(0.0, Build.thigh - 0.1, 0.0);
    final top = p.proud(
      [Bone.thighL, Bone.thighR],
      knee,
      V.up,
      r: 0.05,
      across: V.left,
    );
    p.rod(
      V(-0.25, knee.y + top + 0.045, knee.z),
      V(0.25, knee.y + top + 0.045, knee.z),
      0.04,
      Tone.pad,
    );
    final sh = p[Bone.shinL];
    final at = sh.at(0.0, Build.shin - 0.14, 0.0);
    final back = -sh.z;
    final roll =
        at +
        back *
            (p.proud(
                  [Bone.shinL, Bone.shinR, Bone.footL, Bone.footR],
                  at,
                  back,
                  r: 0.08,
                  across: V.left,
                ) +
                0.05);
    p.rod(V(-0.25, roll.y, roll.z), V(0.25, roll.y, roll.z), 0.04, Tone.pad);
    for (final s in sides) {
      p.rod(
        V(s * 0.27, roll.y, roll.z),
        V(s * 0.27, knee.y + top + 0.045, knee.z),
        0.02,
      );
    }
    final hip = p[Bone.pelvis].o;
    for (final s in sides) {
      p.grip(
        s,
        V(s * 0.28, 0.56, hip.z),
        V(s * 0.6, 0.3, -0.6),
        V(-s * 1.0, 0.0, 0.0),
      );
      p.rod(
        V(s * 0.28, 0.48, hip.z - 0.1),
        V(s * 0.28, 0.48, hip.z + 0.1),
        0.014,
      );
    }
  }),
  'cable_crunch': () => Motion(const Tempo(1.0, 0.5, 1.6, 0.6), (p, d) {
    p.pelvis(
      kneeling(0.26, 0.0, lerp(0.0, 8.0, d)),
      pitch: lerp(12.0, 30.0, d),
    );
    p.spine(waist: lerp(4.0, 40.0, d), chest: lerp(4.0, 30.0, d));
    p.head(nod: lerp(15.0, 35.0, d));
    for (final s in sides) {
      p.kneel(s, V(s * 0.13, knee, 0.0));
    }
    final head = p[Bone.head];
    for (final s in sides) {
      final side = head.x * s.toDouble();
      final on = head.at(0.0, 0.06, 0.02);
      final at = on + side * (p.proud([Bone.head], on, side, r: 0.03) + 0.045);
      p.grip(s, at, V(s * 0.3, -0.6, 0.8), -side);
    }
    const pulley = V(0.0, 2.0, 0.65);
    final c = (p.hand(l) + p.hand(r)) * 0.5;
    final mid = c + (pulley - c).unit() * 0.5;
    for (final s in sides) {
      p.rod(p.hand(s), mid, 0.012, Tone.rubber);
    }
    p.tower(0.0, 0.75, pulley, mid);
  }),
  'incline_dumbbell_fly': () => Motion(const Tempo(1.6, 0.3, 1.2, 0.8), (p, d) {
    p.shoulders(up: -0.01, fwd: -0.03);
    _inclineBench(p);
    _fly(p, d);
  }),
  'decline_bench_press': () => Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
    p.shoulders(up: -0.015, fwd: -0.03);
    const a = 18.0 * deg;
    const hip = V(0.0, 0.74, 0.3);
    p.trunk(
      hip,
      hip + V(0.0, -0.51 * math.sin(a), -0.51 * math.cos(a)),
      waist: -10.0,
      chest: -8.0,
    );
    p.head(nod: 22.0);
    for (final s in sides) {
      p.leg(s, raise: 45.0, knee: 135.0, ankle: 10.0);
    }
    final front = p[Bone.chest].z;
    final sh = p.shouldersAt;
    final pv = p[Bone.pelvis].o;
    final mid = lerpV(pv, sh, 0.4);
    final pad = mid - front * (p.backOf(mid, front) + 0.04);
    p.block(Frame.along(pad, (sh - pv).unit(), front), 0.29, 1.2, 0.08);
    p.blockAt(0.0, pad.z, 0.1, pad.y - 0.05, 0.1, Tone.metal);
    final roll = p[Bone.shinL].at(0.0, Build.shin - 0.07, 0.09);
    p.rod(V(-0.2, roll.y, roll.z), V(0.2, roll.y, roll.z), 0.045, Tone.pad);
    p.rod(V(0.0, 0.0, roll.z + 0.05), V(0.0, roll.y, roll.z), 0.03);
    final down = (pv - sh).unit();
    _barPress(
      p,
      d,
      0.62,
      0.03,
      const V(0.75, 0.0, 0.0) + down * 0.55 - front * 0.55,
    );
  }),
  'dumbbell_pullover': () => Motion(const Tempo(1.8, 0.3, 1.4, 0.6), (p, d) {
    _flatBench(p);
    final turn = lerp(5.0, 105.0, d) * deg;
    final dir = V(0.0, math.cos(turn), -math.sin(turn));
    final c = p.shouldersAt + dir * (Build.arm - 0.1);
    for (final s in sides) {
      p.grip(
        s,
        c + V(s * 0.028, 0.0, 0.0),
        V(s * 1.0, 0.0, 0.0) - dir * 0.3,
        V(-s * 1.0, 0.0, 0.0) + dir * 0.5,
      );
    }
    p.dumbbell(c + dir * 0.02, dir, 0.07);
  }),
  'machine_row': () => Motion(const Tempo(0.9, 0.3, 1.5, 0.6), (p, d) {
    p.shoulders(fwd: lerp(0.04, -0.04, d));
    _seated(p, lean: -6.0, pad: false);
    _chestPad(p, 0.1);
    final sh = p.shouldersAt;
    final reach = math.sqrt(Build.arm * Build.arm - 0.15 * 0.15) - 0.04;
    for (final s in sides) {
      final h = lerpV(
        V(s * 0.18, sh.y - 0.15, sh.z + reach),
        V(s * 0.24, sh.y - 0.2, sh.z + 0.16),
        d,
      );
      p.grip(s, h, V(s * 0.4, -0.3, -1.0), V(-s * 1.0, 0.0, 0.0));
      p.rod(h - V.up * 0.07, h + V.up * 0.07, 0.014);
      p.rod(h + V.up * 0.07, V(s * 0.24, sh.y + 0.42, sh.z + 0.5), 0.02);
    }
    p.block(
      Frame.world.moved(V(0.0, sh.y + 0.46, sh.z + 0.5)),
      0.56,
      0.08,
      0.12,
      Tone.metal,
    );
    p.rod(V(0.0, 0.0, sh.z + 0.62), V(0.0, sh.y + 0.46, sh.z + 0.62), 0.04);
  }),
  'arnold_press': () => Motion(const Tempo(1.2, 0.3, 1.6, 0.8), (p, d) {
    _seated(p, lean: 6.0);
    p.head(nod: 2.0);
    final t = math.min(d / 0.9, 1.0);
    for (final s in sides) {
      final dir =
          V(s * 0.25, -0.45, 1.0).unit() * ((1 - d) * (1 - d)) +
          V(s * 1.0, -0.2, 0.18).unit() * (2 * d * (1 - d)) +
          V(s * 0.12, 1.0, 0.04).unit() * (d * d);
      final el = p.shoulder(s) + dir.unit() * Build.upperArm;
      p.grip(
        s,
        el + V.up * (Build.forearm + Build.grip),
        dir,
        V(-s * math.sin(t * math.pi), 0.0, -math.cos(t * math.pi)),
      );
    }
    p.bells();
  }),
  'front_raise': () =>
      Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (p, d) {
        p.standTall(2.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: lerp(10.0, 90.0, d),
            plane: 80.0,
            elbow: 8.0,
            pronate: 180.0,
            fist: true,
            clear: p.hang(0.06),
          );
        }
        p.bells();
        p.carry(0.1, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'concentration_curl': () =>
      Motion(const Tempo(1.0, 0.3, 2.0, 0.6), side: l, (p, d) {
        _seated(
          p,
          lean: -45.0,
          seat: 0.43,
          pad: false,
          legs: () {
            for (final s in sides) {
              p.plant(s, V(s * 0.32, 0.0, 0.42), out: 25.0);
            }
          },
        );
        p.spine(waist: 7.0, chest: 14.0);
        p.head(nod: 20.0);
        final sh = p.shoulder(l);
        final on =
            lerpV(p[Bone.thigh(l)].o, p[Bone.shin(l)].o, 0.85) +
            const V(-0.14, 0.03, 0.0);
        final down = (on - sh).unit();
        const toward = V(-0.4, 0.0, 1.0);
        final ahead = (toward - down * down.dot(toward)).unit();
        final bend = lerp(15.0, 127.0, d) * deg;
        final el = sh + down * Build.upperArm;
        final fore = down * math.cos(bend) + ahead * math.sin(bend);
        p.grip(
          l,
          el + fore * (Build.forearm + Build.grip),
          down,
          ahead * math.cos(bend) - down * math.sin(bend),
        );
        // The elbow stays braced on the thigh, not searched clear of it.
        p.reached[0] = false;
        p.dumbbell(p.hand(l), p[Bone.hand(l)].x, 0.06);
        p.palmOn(r, Bone.thigh(r), 0.3, const V(-0.6, 0.0, -1.0));
      }),
  'tricep_kickback': () =>
      Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, yaw: 50, (p, d) {
        const hip = V(0.0, 0.86, -0.15);
        p.trunk(hip, hip + const V(0.0, 0.215, 0.462), waist: -3.0, chest: 3.0);
        p.head(nod: -12.0);
        p.feet(width: 0.3, ahead: 0.05, out: 8.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: 20.0,
            plane: -90.0,
            elbow: lerp(100.0, 5.0, d),
            fist: true,
            clear: 8.0,
          );
        }
        p.bells(0.05);
        p.carry(0.1, (p.hand(l) + p.hand(r)) * 0.5);
      }),
  'cable_overhead_tricep_extension': () =>
      Motion(const Tempo(1.8, 0.3, 1.0, 0.6), balance: true, (p, d) {
        p.pelvis(const V(0.0, stand - 0.05, 0.0), pitch: 18.0);
        p.spine(waist: -6.0, chest: 2.0);
        p.head(nod: 6.0);
        p.plant(l, const V(0.12, 0.0, 0.3), out: 6.0);
        p.plant(r, const V(-0.12, 0.0, -0.2), out: 10.0, rise: 20.0);
        for (final s in sides) {
          p.arm(
            s,
            raise: 155.0,
            plane: 85.0,
            elbow: lerp(130.0, 10.0, d),
            fist: true,
          );
        }
        const pulley = V(0.0, 1.75, -0.85);
        final mid = (p.hand(l) + p.hand(r)) * 0.5;
        final k = mid + (pulley - mid).unit() * 0.18;
        for (final s in sides) {
          p.rod(p.hand(s), k, 0.012, Tone.rubber);
        }
        p.tower(0.0, -0.95, pulley, k);
      }),
  'dumbbell_wrist_curl': () => _wristCurl(false),
  'reverse_wrist_curl': () => _wristCurl(true),
};
