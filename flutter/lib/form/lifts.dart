import 'dart:math' as math;

import 'accessories.dart';
import 'body.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

/// A flat bench's pad top.
const padTop = 0.44;

/// How a hinge is set to the body that does it: the [grip] between the
/// fists, and how far [back] of where the move was drawn the body stands.
typedef Fit = ({double grip, double back});

typedef _Hinged = void Function(Poser p, double d, Fit f);

/// A pull from the floor or a hinge, [low] down from standing tall (0) to its
/// deepest (1), where the bar is at [bar] and the shoulders [ahead] of it.
/// [legs] is the hip's distance from the ankle standing and at the deepest.
/// The bar's height standing is what the body has with its knees and hips
/// open, and the bar slows into it, so the hips never snap straight.
void _hinge(
  Poser p,
  double low,
  Fit fit, {
  required double bar,
  required double ahead,
  required (double, double) legs,
  double over = 0.75,
  double tall = -0.12,
  double width = 0.12,
  double out = 6.0,
  bool hex = false,
}) {
  p.shoulders(up: -0.01);
  final far = clampD(low, 0.0, 1.0);
  const ankle = V(0.0, Build.ankle, -0.07);
  final trunk = p.trunkLength(waist: -3.0, chest: 3.0);
  double hang(double z) => drop(fit.grip, z);
  final up = tall - fit.back;
  final top =
      ankle.y + math.sqrt(sq(legs.$1 + trunk) - sq(up - ankle.z)) - hang(up);
  final y = lerp(top, bar, math.pow(far, 1.5).toDouble());
  final z = lerp(tall, ahead, phase(far, 0.0, over)) - fit.back;
  final sh = V(0.0, y + hang(z), z);
  final hip = reach(
    ankle,
    sh,
    lerp(legs.$1, legs.$2, math.pow(far, 2.5).toDouble()),
    trunk,
    V.back,
  );
  p.trunk(hip, sh, waist: -3.0, chest: 3.0);
  final mid = V(0.0, y, 0.0);
  if (hex) {
    p.hold(
      mid,
      fit.grip,
      const V(-1.0, 0.0, 0.0),
      const V(0.3, 0.0, -1.0),
      across: false,
    );
    p.hexBar(mid);
  } else {
    p.hold(mid, fit.grip, const V(0.0, 0.0, -1.0), const V(0.3, 0.0, -1.0));
    p.barbell(mid);
  }
  for (final s in sides) {
    p.plant(s, V(s * width, 0.0, 0.069), out: out);
  }
}

/// A bar on the upper back; with [over] the trunk first moves to bring it
/// there along z.
V _onBack(Poser p, {double? over}) {
  V rest() => p[Bone.chest].at(0.0, 0.262, -0.112);
  if (over != null) p.nudge(V(0.0, 0.0, over - rest().z));
  final at = rest();
  final bar = V(0.0, at.y, at.z);
  p.carry(0.9, bar);
  p.hold(bar, 0.86, const V(0.0, 0.2, 1.0), const V(0.3, -1.0, -0.5));
  p.barbell(bar);
  return bar;
}

V _atThighs(Poser p, double grip) {
  final sh = p.shouldersAt;
  var z = 0.1;
  for (var k = 0; k < 2; k++) {
    final y = sh.y - drop(grip, z - sh.z);
    z =
        p.proud(
          [Bone.thighL, Bone.thighR, Bone.pelvis],
          V(0.0, y, 0.0),
          V.fwd,
          r: 0.014,
          across: V.left,
        ) +
        0.016;
  }
  return V(0.0, sh.y - drop(grip, z - sh.z), z);
}

Motion _press(Tempo tempo, double dip) => Motion(tempo, balance: true, (p, d) {
  final x = clampD((d - 0.3) / 0.7, 0.0, 1.0);
  final e = dip == 0 ? d : x * x * (2 - x);
  p.pelvis(
    V(0.0, stand - dip * math.sin(math.pi * phase(d, 0.0, 0.45)), 0.0),
    pitch: -3 * (1 - e),
  );
  p.spine(waist: -6.0, chest: 2.0);
  p.shoulders(up: 0.035 * phase(e, 0.6, 1.0), fwd: 0.01);
  final sh = p.shouldersAt;
  final rack = V(
    0.0,
    sh.y + 0.03,
    sh.z +
        math.max(
          0.1,
          p.proud([Bone.chest], V(0.27, sh.y - 0.12, sh.z), V.fwd, r: 0.08) +
              0.05,
        ),
  );
  final top = V(0.0, sh.y + drop(0.54), sh.z + 0.01);
  final bar = V(
    0.0,
    lerp(rack.y, top.y, e),
    lerp(rack.z, top.z, phase(e, 0.3, 0.9)),
  );
  p.head(
    nod: 4.0,
    retract: 12 * phase(e, 0.05, 0.3) * (1 - phase(e, 0.55, 0.85)),
  );
  p.carry(0.55, bar);
  p.hold(
    bar,
    0.54,
    const V(0.0, 0.35, 1.0),
    lerpV(
      const V(0.25, -1.0, 0.7),
      const V(1.0, -0.1, 0.1),
      phase(e, 0.2, 0.9),
    ),
  );
  p.barbell(bar);
  p.feet(width: 0.3, ahead: 0.1, out: 8.0);
});

Motion _row(V hip, V torso, double nod) =>
    Motion(const Tempo(0.9, 0.3, 1.5, 0.6), balance: true, yaw: 60, (p, d) {
      p.trunk(hip, hip + torso, waist: -3.0, chest: 3.0);
      p.shoulders(fwd: lerp(0.03, -0.04, d));
      p.head(nod: nod);
      final sh = p.shouldersAt;
      final hang = V(0.0, sh.y - drop(0.5), sh.z);
      final c = p[Bone.chest];
      final on = c.at(0.0, 0.03, 0.0);
      final lay =
          on +
          c.z *
              (p.proud(
                    [Bone.chest, Bone.waist],
                    on,
                    c.z,
                    r: 0.026,
                    across: V.left,
                  ) +
                  0.014);
      final touch = V(0.0, lay.y, lay.z);
      final bar = lerpV(hang, touch, d);
      p.carry(0.5, bar);
      p.hold(bar, 0.5, const V(0.0, -0.3, -1.0), const V(0.45, 0.6, -0.6));
      p.barbell(bar);
      p.feet(width: 0.3, ahead: 0.05, out: 8.0);
    });

Motion _curl(double pronate) =>
    Motion(const Tempo(1.0, 0.3, 1.8, 0.6), balance: true, (p, d) {
      p.pelvis(const V(0.0, stand, 0.0), pitch: 2.0);
      p.spine(waist: -6.0, chest: 3.0);
      p.shoulders(fwd: -0.01);
      for (final s in sides) {
        p.arm(
          s,
          raise: 8 + 8 * d,
          plane: 80.0,
          elbow: lerp(8.0, 140.0, d),
          pronate: pronate,
          fist: true,
          clear: atMost(p.hang(), 9.0),
        );
      }
      final mid = (p.hand(l) + p.hand(r)) * 0.5;
      p.carry(0.3, mid);
      p.barbell(mid, plate: 0.14, half: 0.42, sleeve: 0.18);
      p.feet(width: 0.3, ahead: 0.1, out: 8.0);
    });

Motion _atBar(
  Tempo tempo,
  double grip,
  void Function(Poser p, double d) pose,
) => Motion(tempo, balance: true, yaw: 145, (p, d) {
  p.standTall(2.0);
  pose(p, d);
  final bar = _atThighs(p, grip);
  p.hold(bar, grip, const V(0.0, 0.0, -1.0), const V(1.0, 0.0, -0.3));
  p.barbell(bar);
  p.carry(0.3, bar);
});

/// Fits the hinge [at] poses to this body's own skin, so the bar rides up
/// the legs and the arms hang outside them.
Fit _fit(Poser p, double low, _Hinged at) {
  at(p, low, (grip: 0.5, back: 0.0));
  var wide = 0.0;
  p.skin([Bone.thighL, Bone.shinL], (x, _, _) => wide = math.max(wide, x));
  p.reset();
  final grip = math.max(0.5, 2 * (wide + 0.06));
  var back = 0.0;
  for (var k = 0; k <= 10; k++) {
    at(p, k / 10.0, (grip: grip, back: 0.0));
    final bar = p.gear
        .firstWhere((it) => identical(it.mesh, Body.rod) && it.sx == 0.014)
        .frame
        .o;
    final s = p.sunk(
      [Bone.thighL, Bone.thighR, Bone.shinL, Bone.shinR],
      V(0.0, bar.y, bar.z),
      V.fwd,
      0.014,
      V.left,
    );
    p.reset();
    back = k == 0 ? s : math.max(back, s);
  }
  return (grip: grip, back: back);
}

Motion _hinged(Tempo tempo, double low, _Hinged at, [PoseAt? after]) {
  Fit? fit;
  return Motion(tempo, (p, d) {
    at(p, d, fit ??= _fit(p, low, at));
    after?.call(p, d);
  });
}

final Map<String, Make> lifts = {
  'squat': () => Motion(const Tempo(1.7, 0.25, 1.2, 1.0), (p, d) {
    const ball = 0.12;
    const midFoot = ball - 0.055;
    p.pelvis(V(0.0, lerp(stand - 0.015, 0.46, d), 0.0), pitch: 14 + 30 * d);
    p.spine(waist: -10 + 8 * d, chest: 6.0);
    p.head(nod: -2 + 18 * d);
    p.shoulders(fwd: -0.02);
    _onBack(p, over: midFoot);
    p.feet(width: 0.5, ahead: ball, out: 25.0);
  }),
  'bench': () => Motion(const Tempo(1.6, 0.3, 1.1, 0.9), (p, d) {
    p.shoulders(up: -0.015, fwd: -0.03);
    p.trunk(
      const V(0.0, 0.6, 0.3),
      const V(0.0, 0.62, -0.2),
      waist: -14.0,
      chest: -10.0,
    );
    p.head(nod: 22.0);
    p.rest(padTop, [Bone.pelvis, Bone.chest]);
    final sh = p.shouldersAt;
    final top = V(0.0, sh.y + drop(0.62), sh.z + 0.02);
    final c = p[Bone.chest];
    final on = c.at(0.0, 0.13, 0.0);
    final lay =
        on +
        c.z *
            (p.proud([Bone.chest], on, c.z, r: 0.026, across: V.left) + 0.014);
    final chest = V(0.0, lay.y, lay.z);
    final bar = V(0.0, lerp(top.y, chest.y, d), lerp(top.z, chest.z, d * d));
    p.hold(bar, 0.62, const V(0.0, 0.3, 1.0), const V(0.7, -1.0, 0.45));
    p.barbell(bar);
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
    for (final s in sides) {
      p.rod(
        V(s * 0.55, 0.0, top.z - 0.08),
        V(s * 0.55, top.y + 0.05, top.z - 0.08),
        0.03,
      );
    }
  }),
  'deadlift': () => _hinged(
    const Tempo(1.4, 0.5, 1.6, 0.8),
    0.0,
    (p, d, f) =>
        _hinge(p, 1 - d, f, bar: 0.225, ahead: 0.04, legs: (0.857, 0.668)),
    (p, d) => p.head(nod: -8 * (1 - d)),
  ),
  'romanian_deadlift': () => _hinged(
    const Tempo(2.0, 0.4, 1.2, 0.8),
    1.0,
    (p, d, f) => _hinge(p, d, f, bar: 0.42, ahead: 0.04, legs: (0.85, 0.84)),
  ),
  'ohp': () => _press(const Tempo(1.2, 0.4, 1.6, 0.8), 0.0),
  'barbell_row': () =>
      _row(const V(0.0, 0.89, -0.18), const V(0.0, 0.33, 0.39), -12.0),
  'barbell_curl': () => _curl(0.0),
  'reverse_curl': () => _curl(180.0),
  'pendlay_row': () =>
      _row(const V(0.0, 0.79, -0.26), const V(0.0, 0.083, 0.496), -18.0),
  'push_press': () => _press(const Tempo(0.9, 0.4, 1.6, 0.8), 0.09),
  'good_morning': () =>
      Motion(const Tempo(1.6, 0.3, 1.4, 0.8), balance: true, (p, d) {
        p.pelvis(V(0.0, stand - 0.07 * d, 0.0), pitch: 6 + 72 * d);
        p.spine(waist: -10.0, chest: 4.0);
        p.head(nod: 6 - 20 * d);
        p.shoulders(fwd: -0.02);
        _onBack(p);
        p.feet(width: 0.34, ahead: 0.1, out: 10.0);
      }),
  'smith_machine_squat': () => Motion(const Tempo(1.7, 0.25, 1.2, 1.0), (p, d) {
    p.pelvis(
      V(0.0, lerp(stand - 0.015, 0.47, d), -0.14 * d),
      pitch: 4 + 30 * d,
    );
    p.spine(waist: -10 + 6 * d, chest: 6.0);
    p.head(nod: 6 + 6 * d);
    p.shoulders(fwd: -0.02);
    final bar = _onBack(p);
    for (final s in sides) {
      p.rod(V(s * 0.6, 0.0, bar.z), V(s * 0.6, 2.2, bar.z), 0.03);
    }
    p.feet(width: 0.46, ahead: 0.24, out: 18.0);
  }),
  'stiff_leg_deadlift': () => _hinged(
    const Tempo(2.0, 0.4, 1.2, 0.8),
    1.0,
    (p, d, f) => _hinge(p, d, f, bar: 0.3, ahead: 0.1, legs: (0.857, 0.85)),
  ),
  'rack_pull': () => _hinged(
    const Tempo(1.2, 0.5, 1.4, 0.8),
    0.0,
    (p, d, f) =>
        _hinge(p, 1 - d, f, bar: 0.52, ahead: 0.03, legs: (0.857, 0.78)),
    (p, d) {
      for (final s in sides) {
        p.blockAt(s * 0.73, 0.0, 0.2, 0.295, 0.4);
      }
    },
  ),
  'sumo_deadlift': () => Motion(const Tempo(1.4, 0.5, 1.6, 0.8), (p, d) {
    _hinge(
      p,
      1 - d,
      (grip: 0.44, back: 0.0),
      bar: 0.225,
      ahead: 0.02,
      legs: (0.81, 0.5),
      tall: -0.1,
      width: 0.36,
      out: 40.0,
    );
    p.head(nod: lerp(-18.0, 0.0, d));
  }),
  'trap_bar_deadlift': () => Motion(const Tempo(1.4, 0.5, 1.6, 0.8), (p, d) {
    _hinge(
      p,
      1 - d,
      (grip: 0.56, back: 0.0),
      bar: 0.25,
      ahead: 0.06,
      legs: (0.857, 0.5),
      tall: -0.05,
      hex: true,
    );
    p.head(nod: lerp(-18.0, 0.0, d));
  }),
  'barbell_shrug': () => _atBar(const Tempo(0.8, 0.6, 1.2, 0.6), 0.5, (p, d) {
    p.shoulders(up: lerp(-0.01, 0.05, d));
  }),
  'upright_row': () => Motion(const Tempo(1.0, 0.3, 1.6, 0.6), balance: true, (
    p,
    d,
  ) {
    p.standTall(2.0);
    p.shoulders(up: 0.02 * d);
    final low = _atThighs(p, 0.44);
    final c = p[Bone.chest];
    final on = c.at(0.0, 0.04, 0.0);
    final high =
        on +
        c.z * (p.proud([Bone.chest], on, c.z, r: 0.03, across: V.left) + 0.03);
    final bar = lerpV(low, V(0.0, high.y, high.z), d);
    p.hold(bar, 0.44, const V(0.0, 0.0, -1.0), V(1.0, 0.4 * d, -0.3));
    p.barbell(bar);
    p.carry(0.3, bar);
  }),
};
