import 'dart:math' as math;

import 'accessories.dart';
import 'body.dart';
import 'holds.dart';
import 'lifts.dart';
import 'mobility.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';
import 'stretches.dart';

/// The plain, weighted and assisted versions of a bodyweight exercise.
enum Kind { plain, weighted, assisted }

/// A pull-up bar's height.
const _bar = 2.25;

extension _Straps on Poser {
  /// A dip belt around the hips with a 10 kg plate on its chain.
  void belt() {
    final p = this[Bone.pelvis];
    final out = List<double>.filled(10, 0.08);
    skin([Bone.pelvis, Bone.waist, Bone.thighL, Bone.thighR], (x, y, z) {
      final dx = x - p.o.x;
      final dy = y - p.o.y;
      final dz = z - p.o.z;
      final lx = dx * p.x.x + dy * p.x.y + dz * p.x.z;
      final lz = dx * p.z.x + dy * p.z.y + dz * p.z.z;
      if ((dx * p.y.x + dy * p.y.y + dz * p.y.z - 0.07).abs() < 0.03) {
        final k = (rint(math.atan2(lx, lz) / deg / 36).toInt() + 10) % 10;
        out[k] = math.max(out[k], math.sqrt(lx * lx + lz * lz));
      }
    });
    final ring = [
      for (var k = 0; k < 10; k++)
        () {
          final a = k * 36 * deg;
          final it =
              math.max(out[k], (out[(k + 1) % 10] + out[(k + 9) % 10]) / 2) +
              0.018;
          return p.at(it * math.sin(a), 0.07, it * math.cos(a));
        }(),
    ];
    for (var k = 0; k < 10; k++) {
      rod(ring[k], ring[(k + 1) % 10], 0.014, Tone.rubber);
    }
    final fwd = p.z.across(V.up).unit(V.fwd);
    final hung = V(p.o.x, p.o.y - 0.36, p.o.z);
    final plate =
        hung +
        fwd *
            math.max(
              0.2,
              proud(
                    [Bone.thighL, Bone.thighR, Bone.shinL, Bone.shinR],
                    hung,
                    fwd,
                    r: 0.17,
                  ) +
                  0.03,
            );
    for (final s in sides) {
      rod(ring[s == l ? 1 : 9], plate + V.up * 0.15, 0.006);
    }
    disc(plate, fwd, 0.165, 0.035);
  }

  /// A point just off the front of the [s] shin's skin, [down] metres below
  /// the knee.
  V underShin(int s, double down) {
    final it = this[Bone.shin(s)];
    return it.at(
      0.0,
      down,
      proud([Bone.shin(s), Bone.thigh(s)], it.at(0.0, down, 0.0), it.z) + 0.016,
    );
  }

  /// A resistance band looped over [top] and under both bent knees.
  void band(V top) {
    final k = [for (final s in sides) underShin(s, 0.07)];
    final front = List<double>.filled(96, double.negativeInfinity);
    const off = 0.016;
    skin([...Bone.trunk, Bone.thighL, Bone.thighR, Bone.shinL, Bone.shinR], (
      x,
      y,
      z,
    ) {
      if (x.abs() < 0.15) {
        final hi = ((top.y - y + off) / 0.02).toInt();
        for (var i = ((top.y - y - off) / 0.02).toInt(); i <= hi; i++) {
          if (i >= 0 && i < front.length && z + off > front[i]) {
            front[i] = z + off;
          }
        }
      }
    });
    for (final (i, s) in sides.indexed) {
      final from = top + V(s * 0.03, 0.0, 0.0);
      final cap = k[i];
      final fall = from.y - cap.y;
      final hull = [from];
      for (var j = 1; j <= front.length; j++) {
        final y = top.y - (j + 0.5) * 0.02;
        final V pt;
        if (j == front.length || y < cap.y + 0.004) {
          pt = cap;
        } else if (front[j] == double.negativeInfinity) {
          continue;
        } else {
          pt = V(lerp(from.x, cap.x, (from.y - y) / fall), y, front[j]);
        }
        while (hull.length > 1) {
          final a = hull[hull.length - 2];
          if ((hull.last.z - a.z) * (a.y - pt.y) <=
              (pt.z - a.z) * (a.y - hull.last.y)) {
            hull.removeLast();
          } else {
            break;
          }
        }
        hull.add(pt);
        if (identical(pt, cap)) break;
      }
      for (var j = 1; j < hull.length; j++) {
        rod(hull[j - 1], hull[j], 0.008, Tone.rubber);
      }
    }
    rod(k[0], k[1], 0.008, Tone.rubber);
  }

  /// Hanging legs: together and a little ahead, toes pointed; bent at the
  /// knee to sit in a band.
  void dangle(Kind kind, double lift) {
    for (final s in sides) {
      if (kind == Kind.assisted) {
        leg(s, raise: 12 + lift, plane: 91.0, knee: 95.0, ankle: -25.0);
      } else {
        leg(s, raise: 6 + lift, plane: 91.0, knee: 5 + lift, ankle: -30.0);
      }
    }
  }

  /// The body of a pull-up at [d], from the dead hang (0) to the chin over
  /// the bar (1).
  void pulling(
    Kind kind,
    bool chin,
    double d, {
    double? width,
    int archer = 0,
    bool legs = false,
  }) {
    final wide = width ?? (chin ? 0.4 : 0.62);
    shoulders(up: 0.03 * (1 - d), fwd: -0.02 * d);
    final sh = V(
      archer * 0.278 * d,
      lerp(_bar - drop(wide) + (legs ? 0.03 : 0.0), _bar - 0.13, d),
      -0.07 * d,
    );
    trunk(
      sh + V(0.0, -0.5, 0.02 + 0.04 * d),
      sh,
      waist: -4.0 * d,
      chest: -6.0 * d,
      side: -8.0 * archer * d,
    );
    head(nod: -18 * d);
    behind(const V(0.0, _bar, 0.0), 0.016);
    hold(
      const V(0.0, _bar, 0.0),
      wide,
      V(0.0, 0.4, chin ? -1.0 : 1.0),
      chin ? const V(0.3, -0.3, 1.0) : const V(1.0, -0.2, 0.25),
    );
    if (legs) {
      for (final s in sides) {
        leg(s, raise: 88.0, plane: 91.0, knee: 4.0, ankle: -30.0);
      }
    } else {
      dangle(kind, 5 * d);
    }
    pullUpBar();
    _geared(kind);
  }

  void _geared(Kind kind) {
    switch (kind) {
      case Kind.weighted:
        belt();
      case Kind.assisted:
        band(const V(0.0, _bar, 0.0));
      case Kind.plain:
    }
  }

  /// A bar at [_bar] running between the tops of two uprights.
  void pullUpBar() {
    rod(const V(-0.62, _bar, 0.0), const V(0.62, _bar, 0.0), 0.016);
    for (final s in sides) {
      rod(V(s * 0.62, 0.0, 0.0), V(s * 0.62, _bar + 0.05, 0.0), 0.03);
    }
  }
}

Motion _pull(
  Kind kind, {
  required bool chin,
  double? width,
  bool legs = false,
  Tempo tempo = const Tempo(1.0, 0.4, 1.6, 0.6),
}) => Motion(
  tempo,
  balance: true,
  yaw: legs
      ? -140
      : kind == Kind.assisted
      ? null
      : 145,
  (p, d) => p.pulling(kind, chin, d, width: width, legs: legs),
);

Motion _deadHang() => Motion(holding, balance: true, (p, d) {
  const width = 0.62;
  p.shoulders(up: lerp(-0.02, 0.04, d));
  final sh = V(0.0, _bar - drop(width), 0.0);
  p.trunk(sh + const V(0.0, -0.5, 0.02), sh);
  p.hold(
    const V(0.0, _bar, 0.0),
    width,
    const V(0.0, 0.4, 1.0),
    const V(1.0, -0.2, 0.25),
  );
  p.dangle(Kind.plain, 0.0);
  p.pullUpBar();
});

Motion _flexedArmHang() => Motion(
  holding,
  balance: true,
  (p, d) => p.pulling(Kind.plain, true, lerp(0.85, 1.0, d)),
);

Motion _oneArmPull() =>
    Motion(const Tempo(1.4, 0.4, 2.0, 0.6), yaw: 145, side: l, (p, d) {
      const bar = V(0.05, _bar, 0.0);
      final rad = lerp(Build.arm - 0.003, 0.21, d);
      var at = V.zero;
      void body() {
        p.shoulders(up: lerp(0.02, 0.0, d), fwd: -0.02 * d, side: l);
        p.pelvis(
          const V(0.0, 1.1, 0.0) + at,
          pitch: -4.0 * d,
          roll: -lerp(10.0, 20.0, d),
        );
        p.spine(waist: -4.0 * d, chest: -6.0 * d, twist: 12.0 * d);
        p.head(nod: -12.0 * d, turn: -15.0 * d, tilt: -14.0 * (1 - d));
        p.behind(const V(0.0, _bar, 0.0), 0.016);
        p.dangle(Kind.plain, 5 * d);
        p.arm(r, raise: 20.0, plane: 30.0, elbow: 25.0);
        p.arm(l, raise: 170.0, plane: 60.0, elbow: 120.0 * d, fist: true);
      }

      for (var n = 0; n < 4; n++) {
        body();
        final c = p.com();
        final sh = p.shoulder(l);
        final h = V(
          c.x,
          sh.y +
              math.sqrt(
                atLeast(
                  rad * rad -
                      (c.x - sh.x) * (c.x - sh.x) -
                      (c.z - sh.z) * (c.z - sh.z),
                  0.0,
                ),
              ),
          c.z,
        );
        at = at + (bar - h);
      }
      body();
      p.grip(l, bar, const V(0.7, -0.3, 1.0), const V(0.0, 0.4, -1.0), V.left);
      p.pullUpBar();
    });

Motion _scapularPull() =>
    Motion(const Tempo(0.8, 0.6, 1.0, 0.6), balance: true, yaw: 145, (p, d) {
      const width = 0.62;
      p.shoulders(up: lerp(0.04, -0.04, d));
      final sh = V(0.0, _bar - drop(width), 0.0);
      p.trunk(sh + const V(0.0, -0.5, 0.02), sh, chest: -4.0 * d);
      p.head(nod: -6 * d);
      p.hold(
        const V(0.0, _bar, 0.0),
        width,
        const V(0.0, 0.4, 1.0),
        const V(1.0, -0.2, 0.25),
      );
      p.dangle(Kind.plain, 0.0);
      p.pullUpBar();
    });

Motion _hangingRaise({
  required bool knees,
  required bool toes,
}) => Motion(const Tempo(1.0, 0.4, 1.6, 0.6), balance: true, (p, d) {
  const width = 0.62;
  final lift = toes ? lerp(6.0, 150.0, d) : lerp(6.0, knees ? 105.0 : 92.0, d);
  p.shoulders(up: 0.03);
  final tilt = toes ? 33.0 * d * deg : 0.0;
  final sh = V(0.0, _bar - drop(width, toes ? p.shift.z : 0.0) + 0.03 * d, 0.0);
  p.trunk(
    sh + V(0.0, -0.5 * math.cos(tilt), 0.02 + 0.5 * math.sin(tilt)),
    sh,
    waist: toes ? 30.0 * d : 12.0 * d,
  );
  p.head(nod: 6 * d);
  p.hold(
    const V(0.0, _bar, 0.0),
    width,
    const V(0.0, 0.4, 1.0),
    const V(1.0, -0.2, 0.25),
  );
  for (final s in sides) {
    p.leg(
      s,
      raise: lift - (toes ? 30.0 * d : 12.0 * d),
      plane: 91.0,
      knee: knees ? lerp(5.0, 110.0, d) : 4.0,
      ankle: -30.0,
    );
  }
  p.pullUpBar();
});

const _pushTempo = Tempo(1.6, 0.3, 1.0, 0.6);

Motion _pushUp(Kind kind, {double width = 0.24, bool knees = false}) =>
    Motion(_pushTempo, (p, d) => _pushing(p, d, kind, width, 0, knees));

void _pushing(
  Poser p,
  double d,
  Kind kind,
  double width,
  int archer,
  bool knees,
) {
  final box = kind == Kind.assisted ? 0.45 : 0.0;
  final rise = 75.0 - box * 45;
  final ball = kind == Kind.assisted ? -1.3 : -1.39;
  final top = archer != 0
      ? 0.45
      : kind == Kind.assisted
      ? 0.5
      : 0.56;
  final deep = knees || width < 0.15 || archer != 0;
  final y = lerp(box + top, box + (deep ? 0.24 : 0.19), d);
  var yaw = 0.0;
  if (knees) {
    const kn = V(0.0, knee, -0.84);
    final len = Build.thigh + p.trunkLength();
    final sh = V(0.0, y, kn.z + math.sqrt(len * len - (y - kn.y) * (y - kn.y)));
    p.trunk(reach(kn, sh, Build.thigh, len - Build.thigh, V.up), sh);
    for (final s in sides) {
      p.kneel(s, V(s * 0.1, knee, kn.z));
    }
  } else {
    final ank = ankle(V(0.0, 0.0, ball), rise);
    final len = 0.855 + p.trunkLength();
    final x = archer * 0.25 * d;
    final sh = V(
      x,
      y,
      ank.z + math.sqrt(len * len - (y - ank.y) * (y - ank.y) - x * x),
    );
    yaw = math.atan2(x, sh.z - ank.z);
    p.trunk(reach(ank, sh, 0.855, len - 0.855, V.up), sh, yaw: yaw / deg);
  }
  p.head(nod: -10.0);
  final inward = width < 0.15;
  for (final s in sides) {
    p.palm(
      s,
      V(s * width, box, 0.0),
      inward
          ? V(-s * 0.7, 0.0, 1.0)
          : archer != 0
          ? V(s * 1.0, 0.0, 1.0)
          : V.fwd,
      inward ? V(s * 0.6, 0.3, -1.0) : V(s * 0.7, 0.3, -1.0),
    );
  }
  if (!knees) {
    for (final s in sides) {
      p.plant(
        s,
        V(s * 0.1 * math.cos(yaw), 0.0, ball - s * 0.1 * math.sin(yaw)),
        rise: rise,
        knee: V.down,
      );
    }
  }
  switch (kind) {
    case Kind.weighted:
      final c = p[Bone.chest];
      final it = c.at(0.0, 0.12, 0.0);
      p.disc(
        it -
            c.z * (p.proud([Bone.waist, Bone.chest], it, -c.z, r: 0.17) + 0.02),
        c.z,
        0.17,
        0.04,
      );
    case Kind.assisted:
      p.blockAt(0.0, 0.1, 0.7, box, 0.4);
    case Kind.plain:
  }
}

Motion _oneArmPushUp() =>
    Motion(const Tempo(1.8, 0.3, 1.2, 0.6), side: l, (p, d) {
      const ball = -1.39;
      const rise = 75.0;
      const wide = 0.36;
      final y = lerp(0.54, 0.3, d);
      final ank = ankle(const V(0.0, 0.0, ball), rise);
      final legs = math.sqrt(
        0.855 * 0.855 - (wide - Build.hip) * (wide - Build.hip),
      );
      final len = legs + p.trunkLength();
      final sh = V(
        0.0,
        y,
        ank.z + math.sqrt(len * len - (y - ank.y) * (y - ank.y)),
      );
      p.trunk(
        reach(ank, sh, legs, len - legs, V.up),
        sh,
        twist: lerp(-4.0, -10.0, d),
      );
      p.head(nod: -10.0);
      p.palm(l, const V(0.07, 0.0, -0.04), V.fwd, const V(0.5, 0.3, -1.0));
      p.handOnHip(r);
      for (final s in sides) {
        p.plant(s, V(s * wide, 0.0, ball), rise: rise, knee: V.down);
      }
    });

Motion _pikePushUp() =>
    Motion(const Tempo(1.8, 0.3, 1.2, 0.6), yaw: 25, (p, d) {
      const ball = -0.95;
      final ank = ankle(const V(0.0, 0.0, ball), 55.0);
      final sh = V(0.0, lerp(0.56, 0.33, d), lerp(-0.06, 0.06, d));
      p.trunk(reach(ank, sh, 0.855, p.trunkLength(), V.up), sh);
      p.head(nod: 20.0);
      for (final s in sides) {
        p.palm(s, V(s * 0.26, 0.0, 0.0), V.fwd, V(s * 0.6, 0.0, -1.0));
      }
      for (final s in sides) {
        p.plant(s, V(s * 0.1, 0.0, ball), rise: 55.0, knee: V.fwd);
      }
    });

Motion _elevatedPikePushUp() =>
    Motion(const Tempo(1.8, 0.3, 1.2, 0.6), yaw: 25, (p, d) {
      const ball = -0.8;
      final ank = ankle(const V(0.0, padTop, ball), 40.0);
      final sh = V(0.0, lerp(0.56, 0.36, d), lerp(-0.04, 0.05, d));
      p.trunk(reach(ank, sh, 0.855, p.trunkLength(), V.up), sh);
      p.head(nod: 25.0);
      for (final s in sides) {
        p.palm(s, V(s * 0.26, 0.0, 0.0), V.fwd, V(s * 0.6, 0.0, -1.0));
      }
      for (final s in sides) {
        p.plant(s, V(s * 0.1, padTop, ball), rise: 40.0, knee: V.fwd);
      }
      p.blockAt(0.0, -0.86, 0.5, padTop, 0.36);
    });

Motion _wallHandstandPushUp({bool hold = false}) {
  var wall = double.nan;
  return Motion(hold ? holding : const Tempo(2.0, 0.3, 1.2, 0.6), yaw: 80, (
    p,
    d,
  ) {
    final len = p.trunkLength();
    void pose(double t) {
      if (hold) p.shoulders(up: lerp(0.0, 0.035, t));
      final sh = V(
        0.0,
        lerp(drop(0.6) - 0.06, 0.38, hold ? 0.0 : t),
        lerp(0.0, 0.06, hold ? 0.0 : t),
      );
      p.trunk(
        sh + V(0.0, len * math.cos(12 * deg), len * math.sin(12 * deg)),
        sh,
      );
      for (final s in sides) {
        p.leg(s, raise: 3.0, plane: 0.0, ankle: -40.0);
      }
    }

    if (wall.isNaN) {
      var most = 0.0;
      for (final (i, t) in const [0.0, 0.5, 1.0].indexed) {
        pose(t);
        var far = double.negativeInfinity;
        p.skin(
          [
            Bone.footL,
            Bone.footR,
            Bone.toesL,
            Bone.toesR,
            Bone.shinL,
            Bone.shinR,
          ],
          (_, _, z) {
            far = math.max(far, z);
          },
        );
        most = i == 0 ? far : math.max(most, far);
      }
      wall = most;
    }
    pose(d);
    p.head(nod: -25.0);
    for (final s in sides) {
      p.palm(
        s,
        V(s * 0.3, 0.0, -0.06),
        V(s * 0.1, 0.0, 1.0),
        V(s * 0.9, 0.2, -0.5),
      );
    }
    p.block(Frame.world.moved(V(0.0, 1.1, wall + 0.05)), 1.2, 2.2, 0.1);
  });
}

Motion _handstandPress() => Motion(const Tempo(2.0, 0.3, 1.2, 0.6), (p, d) {
  final len = p.trunkLength();
  final sh = V(0.0, lerp(drop(0.6) - 0.06, 0.36, d), lerp(0.0, 0.08, d));
  p.trunk(sh + V.up * len, sh);
  p.head(nod: -25.0);
  for (final s in sides) {
    p.palm(s, V(s * 0.3, 0.0, -0.06), V.fwd, V(s * 0.8, 0.2, -0.6));
  }
  for (final s in sides) {
    p.leg(s, raise: 3.0, plane: 0.0, ankle: -40.0);
  }
});

/// Parallel-bar height for dips.
const _dip = 1.2;

Motion _dipping(Kind kind, {bool rings = false}) =>
    Motion(const Tempo(2.0, 0.3, 1.0, 0.6), balance: true, (p, d) {
      p.shoulders(up: lerp(-0.02, 0.02, d));
      final sh = V(0.0, lerp(_dip + drop(0.5), _dip + 0.33, d), 0.26 * d);
      final lean = lerp(6.0, 24.0, d) * deg;
      p.trunk(sh - V(0.0, math.cos(lean), math.sin(lean)) * 0.51, sh);
      p.head(nod: 12.0);
      p.hold(
        const V(0.0, _dip, 0.0),
        0.5,
        const V(-1.0, 0.0, 0.0),
        const V(0.15, 0.0, -1.0),
        across: false,
      );
      for (final s in sides) {
        p.leg(s, raise: 20.0, plane: 95.0, knee: 85.0, ankle: -20.0);
      }
      for (final s in sides) {
        if (rings) {
          final across = p[Bone.hand(s)].x;
          final out = V(s * 1.0, 0.0, 0.0).across(across).unit();
          final c = p.hand(s) + out * 0.09;
          final ring = [
            for (var k = 0; k < 12; k++)
              c -
                  out * (0.09 * math.cos(k * 30 * deg)) +
                  across * (0.09 * math.sin(k * 30 * deg)),
          ];
          for (var k = 0; k < 12; k++) {
            p.rod(ring[k], ring[(k + 1) % 12], 0.012, Tone.rubber);
          }
          p.rod(
            c + out * 0.09,
            V(c.x + out.x * 0.09, 2.6, c.z + out.z * 0.09),
            0.008,
            Tone.rubber,
          );
        } else {
          p.rod(V(s * 0.25, _dip, -0.5), V(s * 0.25, _dip, 0.45), 0.02);
          p.rod(V(s * 0.25, 0.0, -0.45), V(s * 0.25, _dip, -0.45), 0.03);
          p.rod(V(s * 0.25, 0.0, 0.4), V(s * 0.25, _dip, 0.4), 0.03);
        }
      }
      switch (kind) {
        case Kind.weighted:
          p.belt();
        case Kind.assisted:
          final k = [
            for (final s in sides)
              () {
                final u = p.underShin(s, 0.1);
                return u +
                    V(
                      s *
                          (p.proud(
                                [Bone.shin(s)],
                                V(p[Bone.shin(s)].o.x, u.y, u.z),
                                V(s * 1.0, 0.0, 0.0),
                                r: 0.04,
                              ) +
                              0.012),
                      0.0,
                      0.0,
                    );
              }(),
          ];
          p.rod(V(0.25, _dip, k[0].z), k[0], 0.008, Tone.rubber);
          p.rod(k[0], k[1], 0.008, Tone.rubber);
          p.rod(k[1], V(-0.25, _dip, k[1].z), 0.008, Tone.rubber);
        case Kind.plain:
      }
    });

Motion _muscleUp(Kind kind) => Motion(const Tempo(2.2, 0.6, 2.4, 0.8), (p, d) {
  final sh = V(
    0.0,
    spline(d, [
      _bar - drop(0.6),
      _bar - 0.08,
      _bar + 0.12,
      _bar + drop(0.6) - 0.04,
    ]),
    spline(d, const [0.0, -0.12, 0.04, 0.0]),
  );
  final lean = spline(d, const [0.0, -18.0, 22.0, 14.0]) * deg;
  p.shoulders(up: spline(d, const [0.03, 0.0, 0.01, -0.04]));
  p.trunk(sh - V(0.0, math.cos(lean), math.sin(lean)) * 0.51, sh);
  p.head(nod: spline(d, const [0.0, -15.0, 20.0, 5.0]));
  p.behind(const V(0.0, _bar, 0.0), 0.016);
  p.hold(
    const V(0.0, _bar, 0.0),
    0.6,
    V.fwd,
    lerpV(
      const V(1.0, -0.2, 0.25),
      const V(0.3, 0.0, -1.0),
      phase(d, 0.2, 0.8),
    ),
    round: 1,
  );
  p.dangle(kind, spline(d, const [0.0, 25.0, 45.0, 5.0]));
  p.pullUpBar();
  p._geared(kind);
});

/// The inverted-row bar's height.
const _low = 0.95;

Motion _invertedRow(Kind kind) =>
    Motion(const Tempo(1.0, 0.4, 1.6, 0.6), (p, d) {
      const bar = V(0.0, _low, 0.0);
      void lie(double span) {
        if (kind == Kind.assisted) {
          const kn = V(0.0, 0.5, 0.7);
          final sh = reach(bar, kn, span, 0.94, V.down);
          p.trunk(kn + (sh - kn).unit() * Build.thigh, sh);
          for (final s in sides) {
            p.plant(s, V(s * 0.12, 0.0, 0.905), knee: V.up);
          }
        } else {
          V heelAt(V u) =>
              const V(0.0, 0.025, 0.9) + (V.up.across(u).unit() + u) * 0.05;
          var ank = heelAt(V.back);
          for (var n = 0; n < 2; n++) {
            ank = heelAt((reach(bar, ank, span, 1.365, V.down) - ank).unit());
          }
          final sh = reach(bar, ank, span, 1.365, V.down);
          final u = (sh - ank).unit();
          p.trunk(ank + u * 0.855, sh);
          final toes = V.up.across(u).unit();
          for (final s in sides) {
            p.plant(
              s,
              ank + V(s * 0.1, 0.0, 0.0) + toes * Build.ball - u * Build.ankle,
              ground: u,
              ahead: V.up,
            );
          }
        }
      }

      const near = 0.17;
      lie(near);
      final over = p.sunk(
        [Bone.chest, Bone.waist],
        bar,
        p[Bone.chest].z,
        0.016,
        V.left,
      );
      lie(lerp(0.645, near + atLeast(over, 0.0), d));
      p.shoulders(fwd: lerp(0.03, -0.04, d));
      p.head(nod: 10.0);
      p.hold(bar, 0.5, const V(0.0, 0.0, 1.0), const V(0.5, -1.0, 0.2));
      p.rod(const V(-0.65, _low, 0.0), const V(0.65, _low, 0.0), 0.016);
      for (final s in sides) {
        p.rod(V(s * 0.6, 0.0, 0.0), V(s * 0.6, 1.1, 0.0), 0.03);
      }
      if (kind == Kind.weighted) {
        final w = p[Bone.waist];
        final it = w.at(0.0, 0.05, 0.0);
        p.disc(
          it +
              w.z *
                  (p.proud(
                        [Bone.pelvis, Bone.waist, Bone.chest],
                        it,
                        w.z,
                        r: 0.17,
                      ) +
                      0.02),
          w.z,
          0.17,
          0.04,
        );
      }
    });

Motion _pistol(
  Kind kind,
) => Motion(const Tempo(2.0, 0.3, 1.4, 0.8), balance: true, side: l, (p, d) {
  final pitch = lerp(4.0, 38.0, d);
  p.pelvis(V(0.0, lerp(stand, 0.32, d), -0.18 * d), pitch: pitch);
  p.spine(waist: lerp(-6.0, 10.0, d), chest: 4.0);
  p.head(nod: lerp(5.0, -10.0, d));
  p.plant(l, const V(0.1, 0.0, 0.12), out: 10.0);
  p.leg(
    r,
    raise: lerp(55.0, 95.0 + pitch, d),
    knee: lerp(25.0, 0.0, d),
    ankle: 15.0,
  );
  switch (kind) {
    case Kind.weighted:
      final f = p[Bone.chest];
      final it = f.at(0.0, lerp(0.14, 0.24, d), 0.0);
      final c =
          it +
          f.z * (p.proud([Bone.chest], it, f.z, r: 0.1) + lerp(0.08, 0.42, d));
      var top = 0.0;
      p.skin([Bone.thighR, Bone.shinR], (x, y, z) {
        if ((z - c.z).abs() < 0.1 && (x - c.x).abs() < 0.12 && y > top) {
          top = y;
        }
      });
      final held = V(c.x, math.max(c.y, top + 0.19), c.z);
      for (final s in sides) {
        p.grip(
          s,
          held + V(s * 0.03, 0.0, 0.0),
          V(s * 0.3, -1.0, 0.2),
          V(-s * 1.0, 0.0, 0.0),
        );
      }
      p.dumbbell(held, V.up, 0.07);
      p.carry(0.15, held);
    case Kind.assisted:
      p.rod(const V(0.1, 0.0, 0.45), const V(0.1, 1.5, 0.45), 0.025);
      final y = lerp(1.1, p[Bone.chest].at(0.0, 0.18, 0.0).y, d);
      for (final s in sides) {
        p.grip(
          s,
          V(0.1 + s * 0.035, y, 0.45),
          V(s * 0.5, -0.8, -0.3),
          V(-s * 1.0, 0.0, 0.0),
        );
      }
    case Kind.plain:
      for (final s in sides) {
        p.arm(
          s,
          raise: lerp(70.0, 100.0 + pitch / 2, d),
          plane: 85.0,
          elbow: 10.0,
          fist: true,
        );
      }
  }
});

Motion _benchDip() => Motion(const Tempo(1.8, 0.3, 1.0, 0.6), yaw: 60, (p, d) {
  final sh = V(
    0.0,
    lerp(padTop + 0.56, padTop + 0.31, d),
    lerp(-0.04, 0.04, d),
  );
  p.trunk(sh + V(0.0, -p.trunkLength(), 0.22), sh, waist: -4.0);
  p.head(nod: 6.0);
  for (final s in sides) {
    p.palm(s, V(s * 0.21, padTop, -0.06), V.fwd, V(s * 0.2, 0.0, -1.0));
  }
  for (final s in sides) {
    p.plant(s, V(s * 0.14, 0.0, 0.92), out: 6.0);
  }
  p.blockAt(0.0, -0.3, 0.9, padTop, 0.48);
});

Motion _airSquat() => Motion(const Tempo(1.7, 0.25, 1.2, 1.0), balance: true, (
  p,
  d,
) {
  p.pelvis(V(0.0, lerp(stand - 0.015, 0.46, d), -0.2 * d), pitch: 6 + 36 * d);
  p.spine(waist: -10 + 8 * d, chest: 6.0);
  p.head(nod: 6 + 10 * d);
  for (final s in sides) {
    p.arm(s, raise: lerp(10.0, 125.0, d), plane: 80.0, elbow: 8.0, fist: true);
  }
  p.feet(width: 0.42, ahead: 0.12, out: 20.0);
});

Motion _splitSquat() =>
    Motion(const Tempo(1.6, 0.3, 1.2, 0.8), side: l, (p, d) {
      p.pelvis(V(0.0, lerp(0.84, 0.5, d), -0.02), pitch: lerp(6.0, 20.0, d));
      p.spine(waist: -4.0, chest: 3.0);
      p.head(nod: 4.0);
      p.plant(l, const V(0.1, 0.0, 0.48), out: 5.0);
      p.legTo(
        r,
        const V(-0.1, padTop + Build.ankle - 0.02, -0.5),
        const V(0.0, -1.0, 0.2),
        foot: -70.0,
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
      p.blockAt(-0.1, -0.74, 0.4, padTop, 0.36);
    });

Motion _shrimpSquat() =>
    Motion(const Tempo(2.0, 0.3, 1.4, 0.8), balance: true, side: l, (p, d) {
      final pitch = lerp(6.0, 40.0, d);
      p.pelvis(V(0.0, lerp(stand, 0.5, d), -0.1 * d), pitch: pitch);
      p.spine(waist: lerp(-6.0, 6.0, d), chest: 4.0);
      p.head(nod: lerp(5.0, -5.0, d));
      p.plant(l, const V(0.1, 0.0, 0.14), out: 10.0);
      p.leg(
        r,
        raise: pitch - 18.0,
        plane: 90.0,
        knee: lerp(100.0, 115.0, d),
        ankle: -40.0,
      );
      for (final s in sides) {
        p.arm(
          s,
          raise: lerp(40.0, 130.0, d),
          plane: 80.0,
          elbow: 8.0,
          fist: true,
        );
      }
    });

Motion _gluteBridge({bool hold = false, bool one = false}) => Motion(
  hold ? holding : const Tempo(1.0, 0.6, 1.6, 0.6),
  ground: true,
  yaw: 70,
  side: one ? l : 0,
  (p, d) {
    final a = lerp(hold ? 22.0 : 4.0, 30.0, d) * deg;
    const sh = V(0.0, 0.13, 0.0);
    final len = p.trunkLength(waist: -4.0, chest: 0.0);
    p.trunk(sh + V(0.0, len * math.sin(a), len * math.cos(a)), sh, waist: -4.0);
    p.head(nod: lerp(20.0, 35.0, d));
    for (final s in sides) {
      if (one && s == r) {
        p.legToward(r, p[Bone.thighL].y, ankle: -20.0);
      } else {
        p.plant(s, V(s * 0.17, 0.0, 0.92), out: 8.0);
      }
    }
    for (final s in sides) {
      p.palm(s, V(s * 0.27, 0.0, 0.58), V.fwd, V(s * 1.0, 0.3, 0.0));
    }
  },
);

Motion _declinePushUp() => Motion(_pushTempo, (p, d) {
  const ball = -1.3;
  final ank = ankle(const V(0.0, padTop, ball), 60.0);
  final len = 0.855 + p.trunkLength();
  double ahead(double y) =>
      ank.z + math.sqrt(len * len - (y - ank.y) * (y - ank.y));
  final y = lerp(0.52, 0.2, d);
  final sh = V(0.0, y, ahead(y));
  p.trunk(reach(ank, sh, 0.855, len - 0.855, V.up), sh);
  p.head(nod: -10.0);
  for (final s in sides) {
    p.palm(s, V(s * 0.24, 0.0, ahead(0.2)), V.fwd, V(s * 0.7, 0.3, -1.0));
  }
  for (final s in sides) {
    p.plant(s, V(s * 0.1, padTop, ball), rise: 60.0, knee: V.down);
  }
  p.blockAt(0.0, ball - 0.08, 0.5, padTop, 0.36);
});

/// Loops from the top of one jump to the top of the next: a fall, a landing
/// that sinks into the squat, and a push back up at the speed that flight
/// needs.
Motion _jumpSquat() {
  const fall = 0.17;
  const land = 0.45;
  const push = 0.55;
  const loop = 2 * fall + land + push;
  const top = stand + 0.03;
  const bottom = 0.5;
  return Motion(
    const Tempo(loop, 0.0, 0.0, 0.0, (fall + land) / loop),
    balance: true,
    (p, d) {
      final t = loop * d;
      final landing = t < fall + land;
      final span = landing ? land : push;
      final s = landing ? t : loop - t;
      final hop = atLeast(9.81 / 2 * (fall * fall - s * s), 0.0);
      final x = clampD((s - fall) / span, 0.0, 1.0);
      final speed = 9.81 * fall * span / (top - bottom);
      final sink = x * x * (3 - 2 * x);
      final low = sink + speed * x * sq(1 - x);
      p.pelvis(
        V(0.0, lerp(top, bottom, low) + hop, -0.18 * sink),
        pitch: 6 + 32 * sink,
      );
      p.spine(waist: -10 + 8 * sink, chest: 6.0);
      p.head(nod: 6 + 8 * sink);
      for (final s in sides) {
        p.arm(
          s,
          raise: lerp(80.0, -30.0, sink),
          plane: 85.0,
          elbow: 10.0,
          fist: true,
          clear: p.hang(0.12),
        );
        p.plant(
          s,
          V(s * 0.2, hop, 0.12),
          out: 15.0,
          rise: 45 * (1 - phase(sink, 0.0, 0.5)),
        );
      }
    },
  );
}

void _behindHead(Poser p) {
  final head = p[Bone.head];
  for (final s in sides) {
    final side = head.x * s.toDouble();
    final on = head.at(0.0, 0.08, -0.03);
    p.grip(
      s,
      on + side * (p.proud([Bone.head], on, side, r: 0.03) + 0.03),
      side + head.z * 0.3,
      -side,
    );
  }
}

void _onBack(Poser p, double pitch, double waist, double chest) {
  p.pelvis(const V(0.0, 0.12, 0.0), pitch: pitch);
  p.spine(waist: waist, chest: chest);
  p.head(nod: 10 + waist * 0.6);
  p.rest(0.0);
}

void _flat(Poser p) {
  for (final s in sides) {
    p.arm(s, raise: 8.0, plane: 0.0, pronate: 180.0);
  }
}

Motion _crunch(bool sit) => Motion(
  sit ? const Tempo(1.2, 0.3, 1.4, 0.5) : const Tempo(1.0, 0.4, 1.2, 0.5),
  ground: true,
  yaw: 70,
  (p, d) {
    _onBack(
      p,
      sit ? lerp(-90.0, -20.0, d) : -90.0,
      sit ? 30 * d : 0.0,
      (sit ? 10 : 30) * d,
    );
    for (final s in sides) {
      p.plant(s, V(s * 0.15, 0.0, 0.5), out: 8.0, knee: V.up);
    }
    _behindHead(p);
  },
);

Motion _legRaise(bool bent) => Motion(
  bent ? const Tempo(1.0, 0.4, 1.4, 0.5) : const Tempo(1.4, 0.3, 1.6, 0.5),
  ground: true,
  yaw: 70,
  (p, d) {
    _onBack(
      p,
      bent ? lerp(-90.0, -125.0, d) : -90.0,
      bent ? 21.0 * d : 0.0,
      bent ? 14.0 * d : 0.0,
    );
    _flat(p);
    for (final s in sides) {
      p.leg(
        s,
        raise: bent ? lerp(80.0, 115.0, d) : lerp(8.0, 88.0, d),
        plane: 91.0,
        knee: bent ? 95.0 : 2.0,
        ankle: -30.0,
      );
    }
  },
);

Motion _birdDog() => sideToSide(const Tempo(1.0, 0.8, 1.0, 0.4), (p, d, s) {
  const hip = V(0.0, 0.5, -0.25);
  const sh = V(0.0, 0.56, 0.25);
  p.trunk(hip, sh, waist: -4.0);
  p.head(nod: lerp(-30.0, -40.0, d));
  for (final a in sides) {
    final on = V(a * 0.17, 0.0, sh.z);
    final t = a == s ? d : 0.0;
    p.palm(
      a,
      lerpV(on, V(a * 0.14, sh.y + 0.05, sh.z + 0.62), t),
      V.fwd,
      lerpV(V(a * 0.7, 0.3, -1.0), V(a * 0.3, -1.0, 0.0), t),
    );
    final u = a == -s ? d : 0.0;
    p.leg(a, raise: lerp(82.0, 2.0, u), knee: lerp(92.0, 4.0, u), ankle: -70.0);
  }
});

Motion _reversePlank() => Motion(holding, yaw: 70, (p, d) {
  const sh = V(0.0, 0.56, 0.0);
  final ank = V(0.0, Build.ankle, 1.32);
  final len = p.trunkLength();
  final hip = sh + (ank - sh).unit() * len - V(0.0, lerp(0.12, 0.0, d), 0.0);
  p.trunk(hip, sh);
  p.head(nod: -15.0);
  for (final s in sides) {
    p.palm(s, V(s * 0.2, 0.0, 0.02), V.fwd, V(s * 0.3, 0.0, -1.0));
    p.legToward(s, ank + V(s * 0.08, 0.0, 0.0) - p.hip(s), ankle: 30.0);
  }
});

Motion _nordicCurl() => Motion(const Tempo(3.5, 0.3, 1.4, 0.8), yaw: 110, (
  p,
  d,
) {
  final lean = lerp(0.0, 62.0, d);
  p.pelvis(kneeling(0.24, 0.0, -lean), pitch: lean);
  p.spine(waist: -4.0, chest: 2.0);
  p.head(nod: lerp(0.0, -15.0, d));
  for (final s in sides) {
    p.kneel(s, V(s * 0.12, knee, 0.0));
  }
  for (final s in sides) {
    p.arm(s, raise: 40.0, plane: 80.0, elbow: 120.0, fist: true);
  }
  final heel = p[Bone.footL].o;
  final top =
      heel.y +
      p.proud([Bone.footL, Bone.shinL], heel, V.up, r: 0.05, across: V.left) -
      heel.y +
      0.045;
  p.rod(
    V(-0.25, heel.y + top + 0.02, heel.z),
    V(0.25, heel.y + top + 0.02, heel.z),
    0.06,
    Tone.rubber,
  );
  for (final s in sides) {
    p.rod(
      V(s * 0.25, 0.0, heel.z),
      V(s * 0.25, heel.y + top + 0.02, heel.z),
      0.03,
    );
  }
});

Motion _abWheel() => Motion(const Tempo(1.8, 0.4, 1.4, 0.6), (p, d) {
  final wheel = V(0.0, 0.09, lerp(0.58, 1.36, d));
  p.bridge(
    kneeling(0.24, 0.0, -lerp(20.0, 63.0, d)),
    wheel,
    Build.arm - 0.02,
    waist: lerp(14.0, 2.0, d),
    chest: 6.0,
  );
  p.head(nod: lerp(10.0, -5.0, d));
  for (final s in sides) {
    p.kneel(s, V(s * 0.12, knee, 0.0));
  }
  p.hold(wheel, 0.22, const V(0.0, 0.0, -1.0), const V(1.0, 0.0, -0.4));
  p.disc(wheel, V.left, 0.09, 0.06);
  p.rod(
    wheel - const V(0.16, 0.0, 0.0),
    wheel + const V(0.16, 0.0, 0.0),
    0.014,
  );
});

Map<String, Make> _three(String id, Motion Function(Kind) make) => {
  id: () => make(Kind.plain),
  'weighted_$id': () => make(Kind.weighted),
  'assisted_$id': () => make(Kind.assisted),
};

final Map<String, Make> bodyweight = {
  ..._three('pull_up', (k) => _pull(k, chin: false)),
  ..._three('chin_up', (k) => _pull(k, chin: true)),
  ..._three('push_up', _pushUp),
  ..._three('dip', _dipping),
  ..._three('muscle_up', _muscleUp),
  ..._three('inverted_row', _invertedRow),
  ..._three('pistol_squat', _pistol),
  'handstand_press': _handstandPress,
  'incline_push_up': () => _pushUp(Kind.assisted),
  'knee_push_up': () => _pushUp(Kind.plain, knees: true),
  'diamond_push_up': () => _pushUp(Kind.plain, width: 0.08),
  'archer_push_up': () => sideToSide(
    _pushTempo,
    (p, d, s) => _pushing(p, d, Kind.plain, 0.5, s, false),
  ),
  'pike_push_up': _pikePushUp,
  'elevated_pike_push_up': _elevatedPikePushUp,
  'wall_handstand_push_up': _wallHandstandPushUp,
  'scapular_pull_up': _scapularPull,
  'negative_pull_up': () =>
      _pull(Kind.plain, chin: false, tempo: const Tempo(0.7, 0.6, 4.0, 0.8)),
  'l_sit_pull_up': () => _pull(Kind.plain, chin: false, legs: true),
  'archer_pull_up': () => sideToSide(
    const Tempo(1.0, 0.4, 1.6, 0.6),
    yaw: 145,
    (p, d, s) => p.pulling(Kind.plain, false, d, width: 1.0, archer: s),
  ),
  'bench_dip': _benchDip,
  'ring_dip': () => _dipping(Kind.plain, rings: true),
  'bodyweight_squat': _airSquat,
  'bulgarian_split_squat': _splitSquat,
  'shrimp_squat': _shrimpSquat,
  'glute_bridge': _gluteBridge,
  'nordic_curl': _nordicCurl,
  'hanging_knee_raise': () => _hangingRaise(knees: true, toes: false),
  'hanging_leg_raise': () => _hangingRaise(knees: false, toes: false),
  'toes_to_bar': () => _hangingRaise(knees: false, toes: true),
  'ab_wheel_rollout': _abWheel,
  'one_arm_push_up': _oneArmPushUp,
  'one_arm_pull_up': _oneArmPull,
  'dead_hang': _deadHang,
  'flexed_arm_hang': _flexedArmHang,
  'wall_handstand_hold': () => _wallHandstandPushUp(hold: true),
  'glute_bridge_hold': () => _gluteBridge(hold: true),
  'decline_push_up': _declinePushUp,
  'high_plank': () => Motion(
    holding,
    yaw: 60,
    (p, d) => _pushing(p, 0.0, Kind.plain, 0.24, 0, false),
  ),
  'mountain_climber': () => sideToSide(
    const Tempo(0.35, 0.05, 0.35, 0.05),
    yaw: 60,
    (p, d, s) {
      _pushing(p, 0.0, Kind.plain, 0.24, 0, false);
      p.trunk(
        p[Bone.pelvis].o - p.shift + V(0.0, 0.08 * math.sin(math.pi * d), 0.0),
        p.shouldersAt - p.shift,
      );
      p.head(nod: -10.0);
      for (final a in sides) {
        p.palm(a, V(a * 0.24, 0.0, 0.0), V.fwd, V(a * 0.7, 0.3, -1.0));
      }
      p.plant(
        -s,
        V(-s * 0.1, 0.0, -1.39 + 0.06 * math.sin(math.pi * d)),
        rise: 75.0,
        knee: V.down,
      );
      p.plant(
        s,
        V(s * 0.1, 0.12 * d, lerp(-1.39, -0.6, d)),
        rise: 75.0,
        knee: V.fwd,
      );
    },
  ),
  'jump_squat': _jumpSquat,
  'cossack_squat': () => sideToSide(const Tempo(1.4, 0.3, 1.2, 0.5), (p, d, s) {
    p.pelvis(
      V(s * 0.34 * d, lerp(stand - 0.08, 0.48, d), -0.08 * d),
      pitch: lerp(8.0, 34.0, d),
      yaw: s * 10.0 * d,
    );
    p.spine(waist: -6.0, chest: 4.0);
    p.head(nod: lerp(4.0, 10.0, d));
    p.plant(s, V(s * 0.48, 0.0, 0.05), out: lerp(20.0, 35.0, d));
    p.plant(-s, V(-s * 0.48, 0.155 * d, 0.05), out: 20.0, rise: -60.0 * d);
    for (final a in sides) {
      p.arm(
        a,
        raise: lerp(20.0, 80.0, d),
        plane: 85.0,
        elbow: 20.0,
        fist: true,
      );
    }
  }),
  'reverse_lunge': () => sideToSide(const Tempo(1.2, 0.3, 1.2, 0.5), (p, d, s) {
    final step = 1 - math.pow(1 - clampD(d, 0.0, 1.0), 3.0).toDouble();
    p.pelvis(
      V(0.0, lerp(stand - 0.01, 0.48, d), -0.35 * d),
      pitch: lerp(2.0, 8.0, d),
    );
    p.spine(waist: -4.0, chest: 3.0);
    p.head(nod: 4.0);
    p.plant(s, V(s * 0.1, 0.0, 0.1), out: 5.0);
    p.plant(
      -s,
      V(
        -s * 0.1,
        0.08 * math.sqrt(math.sin(math.pi * step)),
        lerp(0.1, -0.77, step),
      ),
      out: 5 * (1 - step),
      rise: 60.0 * step,
      knee: lerpV(V.fwd, V.down, step),
    );
    for (final a in sides) {
      p.arm(
        a,
        raise: 4.0,
        plane: 30.0,
        elbow: 5.0,
        fist: true,
        clear: p.hang(0.11),
      );
    }
    p.bells();
  }),
  'single_leg_glute_bridge': () => _gluteBridge(one: true),
  'crunch': () => _crunch(false),
  'sit_up': () => _crunch(true),
  'reverse_crunch': () => _legRaise(true),
  'lying_leg_raise': () => _legRaise(false),
  'bicycle_crunch': () =>
      sideToSide(const Tempo(0.6, 0.2, 0.6, 0.1), (p, d, s) {
        _onBack(p, -90.0, 28.0, 18.0);
        p.spine(waist: 28.0, chest: 18.0, twist: s * 28.0 * d);
        for (final a in sides) {
          final k = a == s ? d : -d;
          p.leg(
            a,
            raise: 60 + 40 * k,
            plane: 91.0,
            knee: 70 + 40 * k,
            ankle: -20.0,
          );
        }
        _behindHead(p);
      }),
  'dead_bug': () => sideToSide(const Tempo(1.0, 0.4, 1.0, 0.4), (p, d, s) {
    _onBack(p, -90.0, 0.0, 0.0);
    for (final a in sides) {
      p.arm(a, raise: a == s ? lerp(90.0, 170.0, d) : 90.0, plane: 90.0);
      final u = a == -s ? d : 0.0;
      p.leg(
        a,
        raise: lerp(90.0, 12.0, u),
        plane: 91.0,
        knee: lerp(90.0, 4.0, u),
        ankle: -20.0,
      );
    }
  }),
  'russian_twist': () => sideToSide(const Tempo(0.6, 0.2, 0.6, 0.1), (p, d, s) {
    p.pelvis(const V(0.0, 0.12, 0.0), pitch: -48.0);
    p.spine(waist: 14.0, chest: 6.0, twist: s * 46.0 * d);
    p.head(nod: 10.0, turn: s * 24.0 * d);
    p.rest(0.0);
    final c = p[Bone.chest];
    final at = lerpV(
      c.at(0.0, 0.08, 0.0) + c.z * 0.32,
      p.hip(s) + V(s * 0.2, 0.06, 0.14),
      0.75 * d,
    );
    for (final a in sides) {
      p.grip(
        a,
        at + c.x * (a * 0.04),
        c.x * a.toDouble() - c.y * 0.6,
        -c.x * a.toDouble(),
      );
      p.leg(a, raise: 82.0, plane: 91.0, knee: 75.0, ankle: -20.0);
    }
  }),
  'bird_dog': _birdDog,
  'reverse_plank': _reversePlank,
};
