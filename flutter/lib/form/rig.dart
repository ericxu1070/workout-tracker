import 'dart:math' as math;
import 'dart:typed_data';

import 'body.dart';
import 'figure.dart';
import 'motion.dart';

const deg = math.pi / 180;

/// Kotlin's `coerceIn`: NaN stays NaN.
double clampD(double x, double lo, double hi) => x < lo
    ? lo
    : x > hi
    ? hi
    : x;

/// Kotlin's `coerceAtLeast`.
double atLeast(double x, double lo) => x < lo ? lo : x;

/// Kotlin's `coerceAtMost`.
double atMost(double x, double hi) => x > hi ? hi : x;

/// Kotlin's `round`: half to even.
double rint(double x) {
  if (!x.isFinite) return x;
  final f = x.floorToDouble();
  final diff = x - f;
  if (diff < 0.5) return f;
  if (diff > 0.5) return f + 1;
  return f.remainder(2) == 0 ? f : f + 1;
}

double sq(double x) => x * x;

final _f32 = Float32List(1);

/// [x] rounded to the nearest float, as Kotlin's `toFloat`.
double f32(double x) {
  _f32[0] = x;
  return _f32[0];
}

/// A point or direction in metres: y up, the figure faces +z, +x is the
/// figure's left.
final class V {
  const V(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  V operator +(V o) => V(x + o.x, y + o.y, z + o.z);
  V operator -(V o) => V(x - o.x, y - o.y, z - o.z);
  V operator *(double s) => V(x * s, y * s, z * s);
  V operator -() => V(-x, -y, -z);
  double dot(V o) => x * o.x + y * o.y + z * o.z;
  V cross(V o) => V(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get len => math.sqrt(dot(this));

  V unit([V fallback = up]) {
    final l = len;
    return l < 1e-9 ? fallback : this * (1 / l);
  }

  V across(V n) => this - n * dot(n);

  V turn(V k, double degrees) {
    final c = math.cos(degrees * deg);
    final s = math.sin(degrees * deg);
    return this * c + k.cross(this) * s + k * (k.dot(this) * (1 - c));
  }

  @override
  bool operator ==(Object other) =>
      other is V && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => 'V($x, $y, $z)';

  static const zero = V(0, 0, 0);
  static const up = V(0, 1, 0);
  static const down = V(0, -1, 0);
  static const fwd = V(0, 0, 1);
  static const back = V(0, 0, -1);
  static const left = V(1, 0, 0);
}

double lerp(double a, double b, double t) => a + (b - a) * t;
V lerpV(V a, V b, double t) => a + (b - a) * t;

/// An orthonormal frame at [o]: [y] runs along the part toward its far end,
/// [z] is its front, [x] = y × z.
final class Frame {
  const Frame(this.o, this.x, this.y, this.z);

  final V o;
  final V x;
  final V y;
  final V z;

  V at(double lx, double ly, double lz) => o + x * lx + y * ly + z * lz;
  V dir(double lx, double ly, double lz) => x * lx + y * ly + z * lz;
  Frame turn(V k, double degrees) =>
      Frame(o, x.turn(k, degrees), y.turn(k, degrees), z.turn(k, degrees));
  Frame bend(double degrees) => turn(x, degrees);
  Frame twist(double degrees) => turn(y, degrees);
  Frame tilt(double degrees) => turn(z, -degrees);
  Frame moved(V to) => Frame(to, x, y, z);

  static const world = Frame(V.zero, V.left, V.up, V.fwd);

  static Frame along(V o, V y, V front, [V fallback = V.fwd]) {
    final yy = y.unit();
    final f = front.across(yy);
    final z = f.len > 1e-6
        ? f.unit()
        : fallback
              .across(yy)
              .unit((yy.y.abs() < 0.9 ? V.up : V.fwd).across(yy).unit());
    return Frame(o, yy.cross(z), yy, z);
  }
}

const l = 1;
const r = -1;
const sides = [l, r];

/// The figure's parts, each posed as a [Frame]: origin at its joint, y toward
/// its far end, z its front (the top of the foot for a foot).
enum Bone {
  pelvis(0.142, 0.0),
  waist(0.139, 0.09),
  chest(0.216, 0.15),
  neck(0.0, 0.0),
  head(0.081, 0.08),
  armL(0.028, 0.13),
  forearmL(0.016, 0.11),
  handL(0.006, 0.06),
  armR(0.028, 0.13),
  forearmR(0.016, 0.11),
  handR(0.006, 0.06),
  thighL(0.1, 0.18),
  shinL(0.0465, 0.19),
  footL(0.0145, 0.04),
  toesL(0.0, 0.0),
  thighR(0.1, 0.18),
  shinR(0.0465, 0.19),
  footR(0.0145, 0.04),
  toesR(0.0, 0.0);

  const Bone(this.mass, this.comY);

  final double mass;
  final double comY;

  static const trunk = [pelvis, waist, chest, neck, head];
  static Bone arm(int s) => s == l ? armL : armR;
  static Bone forearm(int s) => s == l ? forearmL : forearmR;
  static Bone hand(int s) => s == l ? handL : handR;
  static Bone thigh(int s) => s == l ? thighL : thighR;
  static Bone shin(int s) => s == l ? shinL : shinR;
  static Bone foot(int s) => s == l ? footL : footR;
  static Bone toes(int s) => s == l ? toesL : toesR;

  /// The same bone on the other half of the body.
  Bone get mirrored => switch (this) {
    armL => armR,
    forearmL => forearmR,
    handL => handR,
    thighL => thighR,
    shinL => shinR,
    footL => footR,
    toesL => toesR,
    armR => armL,
    forearmR => forearmL,
    handR => handL,
    thighR => thighL,
    shinR => shinL,
    footR => footL,
    toesR => toesL,
    _ => this,
  };

  /// Its name as the Kotlin enum spells it.
  String get constant => switch (this) {
    armL => 'ARM_L',
    forearmL => 'FOREARM_L',
    handL => 'HAND_L',
    armR => 'ARM_R',
    forearmR => 'FOREARM_R',
    handR => 'HAND_R',
    thighL => 'THIGH_L',
    shinL => 'SHIN_L',
    footL => 'FOOT_L',
    toesL => 'TOES_L',
    thighR => 'THIGH_R',
    shinR => 'SHIN_R',
    footR => 'FOOT_R',
    toesR => 'TOES_R',
    _ => name.toUpperCase(),
  };
}

/// Proportions of a 1.75 m adult from Drillis and Contini's segment ratios,
/// in metres.
abstract final class Build {
  static const pelvis = 0.10;
  static const waist = 0.18;
  static const chest = 0.28;
  static const neck = 0.10;
  static const hip = 0.09;
  static const shoulder = 0.18;
  static const shoulderDrop = 0.05;
  static const upperArm = 0.30;
  static const forearm = 0.25;
  static const grip = 0.075;
  static const thigh = 0.43;
  static const shin = 0.43;
  static const ankle = 0.075;
  static const ball = 0.14;
  static const toe = 0.02;
  static const arm = upperArm + forearm + grip;
}

/// The ankle over a sole whose ball rests on [at], toes along [toes] on a
/// surface facing [n], the heel [rise] degrees up.
V ankle(V at, double rise, [V toes = V.fwd, V n = V.up]) {
  final foot = Frame(V.zero, toes.cross(n), toes, n).bend(-rise);
  return at +
      n * Build.toe -
      foot.y * Build.ball +
      foot.z * (Build.ankle - Build.toe);
}

/// The knee or elbow of a two-bone limb from [a] reaching for [t], bent
/// toward [pole]; a target out of reach leaves the limb straight.
V reach(V a, V t, double l1, double l2, V pole) {
  final to = t - a;
  final d = clampD(to.len, (l1 - l2).abs() + 1e-4, l1 + l2 - 1e-6);
  final u = to.unit(V.down);
  final along = (l1 * l1 - l2 * l2 + d * d) / (2 * d);
  final h = math.sqrt(math.max(0.0, l1 * l1 - along * along));
  final side = pole.across(u).unit(V.fwd.across(u).unit(V.left));
  return a + u * along + side * h;
}

const _torso = [Bone.pelvis, Bone.waist, Bone.chest, Bone.neck];

/// The shoulder joint's rise, in metres, under an arm straight overhead.
const _rise = 0.035;

final _hangs = <String, (double, double)>{};

abstract final class _Hang {
  static const hand = 0.62;
  static const _press = 0.03;

  static (double, double) of() {
    final p = Poser();
    p.pelvis(const V(0, stand, 0));
    p.spine(waist: -6.0, chest: 3.0);
    p.leg(l);
    final sh = p.shoulder(l);
    int slab(double y) => ((sh.y - y) / 0.03).toInt();
    final trunk = List<double>.filled(40, -1.0);
    p.skin([Bone.chest, Bone.waist, Bone.pelvis, Bone.thighL], (x, y, z) {
      final k = slab(y);
      if (y < sh.y && k < 40 && (z - sh.z).abs() < 0.1) {
        trunk[k] = math.max(trunk[k], x);
      }
    });
    var ribs = 0.0;
    for (var a = 0; a <= 40; a++) {
      p.arm(l, raise: a.toDouble(), plane: 0.0, clear: 0.0);
      final arm = List<double>.filled(40, 1.0);
      p.skin([Bone.armL], (x, y, z) {
        final k = slab(y);
        if (y < sh.y && k < 40) arm[k] = math.min(arm[k], x);
      });
      ribs = a.toDouble();
      var all = true;
      for (var i = 5; i < 12; i++) {
        if (!(trunk[i] - arm[i] <= _press)) {
          all = false;
          break;
        }
      }
      if (all) break;
    }
    var hips = -double.maxFinite;
    final from = slab(sh.y - hand + 0.1);
    final to = slab(sh.y - hand - 0.1);
    for (var i = from; i <= to; i++) {
      final v = trunk[i.clamp(0, 39)];
      hips = i == from ? v : math.max(hips, v);
    }
    return (ribs, hips - sh.x);
  }
}

/// Builds one frame of the figure. Call [pelvis] first (it sets a neutral
/// [spine] and [head]), then optionally [spine], [head] and [shoulders],
/// then place each arm ([grip], [palm], [arm]) and leg ([plant], [kneel],
/// [leg]). Positions are world metres; angles are degrees. Limbs left
/// unplaced hang relaxed.
final class Poser {
  final List<Frame?> f = List<Frame?>.filled(Bone.values.length, null);
  final List<Placed> gear = [];
  final List<bool> fist = [false, false];
  final _curl = Float64List(2);

  /// Added to the pelvis, so a balance or floor correction moves the body
  /// while planted feet stay put.
  V shift = V.zero;

  /// 0..1, how far into a breath: lifts the chest and shoulders a little.
  double breath = 0.0;

  /// The twist each of the [Figure]'s twisting joints takes nearest.
  final twist = Float64List(2);

  /// [Figure.pose]'s scratch: each bone's map from the rest mesh to this pose.
  late final Float32List blend = Float32List(Figure.blends * 12);

  double load = 0.0;
  V loadAt = V.zero;
  V stance = V.zero;
  int planted = 0;

  double _strain = 0.0;

  /// The worst distance a limb fell short of its target, in metres.
  double get strain => _strain;

  final _up = Float64List(2);
  final _fwd = Float64List(2);
  final _shrugged = [false, false];

  /// How far, in degrees, each elbow turns about the line from its shoulder
  /// to its hand, away from where the pose points it.
  final swivel = Float64List(2);

  /// How far, in degrees, each hand [palm] lays flat turns on its surface.
  final spin = Float64List(2);

  /// Whether [grip] or [palm] placed each arm.
  final reached = [false, false];

  Frame operator [](Bone b) => f[b.index]!;
  bool has(Bone b) => f[b.index] != null;
  void _put(Bone b, Frame fr) => f[b.index] = fr;
  static int _i(int s) => s == l ? 0 : 1;
  bool closed(int s) => fist[_i(s)];

  /// How far the [s] open hand's fingers curl: 0 flat, 1 as closed as a fist.
  double curled(int s) => _curl[_i(s)];

  void curl(int s, double by) => _curl[_i(s)] = by;

  void reset() {
    f.fillRange(0, f.length, null);
    gear.clear();
    fist[0] = false;
    fist[1] = false;
    _up.fillRange(0, 2, 0.0);
    _fwd.fillRange(0, 2, 0.0);
    _shrugged[0] = false;
    _shrugged[1] = false;
    reached[0] = false;
    reached[1] = false;
    _curl.fillRange(0, 2, 0.0);
    load = 0.0;
    loadAt = V.zero;
    stance = V.zero;
    planted = 0;
    _strain = 0.0;
  }

  /// Places the pelvis between the hip joints at [at]: [pitch] tips the
  /// trunk forward, [yaw] turns it left, [roll] tips it toward its left side.
  void pelvis(
    V at, {
    double pitch = 0.0,
    double yaw = 0.0,
    double roll = 0.0,
  }) => pelvisOn(Frame.world.moved(at).twist(yaw).bend(pitch).tilt(roll));

  /// Places the pelvis on [fr].
  void pelvisOn(Frame fr) {
    _put(Bone.pelvis, fr.moved(fr.o + shift));
    spine();
  }

  void spine({
    double waist = 0.0,
    double chest = 0.0,
    double side = 0.0,
    double twist = 0.0,
  }) {
    final p = this[Bone.pelvis];
    final w = p
        .moved(p.at(0.0, Build.pelvis, -0.01))
        .bend(waist)
        .tilt(side * 0.4)
        .twist(twist * 0.4);
    _put(Bone.waist, w);
    _put(
      Bone.chest,
      w
          .moved(w.at(0.0, Build.waist, 0.0))
          .bend(chest - breath * 2)
          .tilt(side * 0.6)
          .twist(twist * 0.6),
    );
    head();
  }

  void head({
    double nod = 0.0,
    double turn = 0.0,
    double tilt = 0.0,
    double retract = 0.0,
  }) {
    final c = this[Bone.chest];
    final n = c
        .moved(c.at(0.0, Build.chest, 0.0))
        .bend(15 + nod * 0.5 - retract)
        .twist(turn * 0.5)
        .tilt(tilt * 0.5);
    _put(Bone.neck, n);
    _put(
      Bone.head,
      n
          .moved(n.at(0.0, Build.neck, 0.0))
          .bend(-15 + nod * 0.5 + retract + breath * 1.5)
          .twist(turn * 0.5)
          .tilt(tilt * 0.5),
    );
  }

  /// Lifts the shoulder blades [up] (metres) and slides them forward [fwd].
  void shoulders({double? up, double fwd = 0.0, int side = 0}) {
    for (final s in sides) {
      if (side == 0 || side == s) {
        _up[_i(s)] = up ?? 0.0;
        _shrugged[_i(s)] = up != null;
        _fwd[_i(s)] = fwd;
      }
    }
  }

  /// How far, in metres, a shoulder joint rises under an arm lifted [raise].
  double rise(double raise) => _rise * jerk((raise - 70) / 100);

  /// Moves the trunk and head by [by]; call it before placing the limbs.
  void nudge(V by) {
    for (final b in Bone.trunk) {
      if (has(b)) _put(b, this[b].moved(this[b].o + by));
    }
  }

  V shoulder(int s) => this[Bone.chest].at(
    s * Build.shoulder,
    Build.chest - Build.shoulderDrop + _up[_i(s)] + breath * 0.004,
    0.02 + _fwd[_i(s)],
  );

  V get shouldersAt => (shoulder(l) + shoulder(r)) * 0.5;
  V hip(int s) => this[Bone.pelvis].at(s * Build.hip, 0.0, 0.0);

  /// The middle of the [s] fist, or of the palm of a flat hand.
  V hand(int s) {
    final h = this[Bone.hand(s)];
    return closed(s) ? h.at(0.0, Build.grip, 0.0) : h.at(0.0, 0.075, 0.022);
  }

  void _strainTo(V target, V got) {
    _strain = math.max(_strain, (target - got).len);
  }

  V _pole(int s, V to, V elbow) {
    final it = swivel[_i(s)];
    return it == 0.0 ? elbow : elbow.turn(to.unit(), s * it);
  }

  /// Closes the [s] hand around [at] with the palm facing [palm]; the elbow
  /// points toward [elbow]. Around a [bar], the fist's width runs along it.
  void grip(int s, V at, V elbow, V palm, [V? bar, int round = 0]) {
    final sh = shoulder(s);
    final bend = _pole(s, at - sh, elbow);
    final el = reach(sh, at, Build.upperArm, Build.forearm + Build.grip, bend);
    _strainTo(at, el + (at - el).unit() * (Build.forearm + Build.grip));
    _put(Bone.arm(s), Frame.along(sh, el - sh, at - sh, -bend));
    final V face;
    if (bar == null) {
      face = palm;
    } else {
      final it = bar.cross(at - el);
      face = (round < 0 || (round == 0 && it.dot(palm) < 0)) ? -it : it;
    }
    final fore = Frame.along(el, at - el, face, this[Bone.arm(s)].z);
    _put(Bone.forearm(s), fore);
    _put(Bone.hand(s), fore.moved(fore.at(0.0, Build.forearm, 0.0)));
    fist[_i(s)] = true;
    reached[_i(s)] = true;
  }

  /// Lays the [s] hand flat with its palm on [at], fingers toward [fingers],
  /// on a surface facing [ground]; the elbow points toward [elbow].
  void palm(int s, V at, V fingers, V elbow, [V ground = V.up]) {
    final n = ground.unit();
    var y = fingers.across(n).unit();
    if (spin[_i(s)] != 0.0) y = y.turn(n, s * spin[_i(s)]);
    final wrist = at - y * 0.075 + n * 0.022;
    final sh = shoulder(s);
    final bend = _pole(s, wrist - sh, elbow);
    final el = reach(sh, wrist, Build.upperArm, Build.forearm, bend);
    _strainTo(wrist, el + (wrist - el).unit() * Build.forearm);
    _put(Bone.arm(s), Frame.along(sh, el - sh, wrist - sh, -bend));
    final hand = Frame(wrist, y.cross(-n), y, -n);
    _put(
      Bone.forearm(s),
      Frame.along(el, wrist - el, hand.x.cross(wrist - el), -n),
    );
    _put(Bone.hand(s), hand);
    fist[_i(s)] = false;
    reached[_i(s)] = true;
  }

  /// Swings the [s] arm out of a relaxed hang.
  void arm(
    int s, {
    double raise = 0.0,
    double plane = 90.0,
    double twist = 0.0,
    double elbow = 0.0,
    double pronate = 90.0,
    double wrist = 0.0,
    bool fist = false,
    double? clear,
  }) {
    var lift = raise;
    var around = plane;
    final side = math.sin(raise * deg) * math.cos(plane * deg);
    final hold = 1 - jerk((raise - 30) / 50);
    if (hold > 0) {
      final c = clear ?? hang();
      if (side < math.sin(c * deg)) {
        final least = lerp(side, math.sin(c * deg), hold);
        final ahead = math.sin(raise * deg) * math.sin(plane * deg);
        lift =
            math.asin(atMost(math.sqrt(least * least + ahead * ahead), 1.0)) /
            deg;
        around = math.atan2(ahead, least) / deg;
      }
    }
    if (!_shrugged[_i(s)]) _up[_i(s)] = rise(lift);
    final upper = _swing(this[Bone.chest], shoulder(s), s, lift, around, twist);
    _put(Bone.arm(s), upper);
    final fore = upper
        .moved(upper.at(0.0, Build.upperArm, 0.0))
        .bend(elbow)
        .twist(s * pronate);
    _put(Bone.forearm(s), fore);
    _put(
      Bone.hand(s),
      fore.moved(fore.at(0.0, Build.forearm, 0.0)).bend(wrist),
    );
    this.fist[_i(s)] = fist;
  }

  /// Stands the [s] foot with the ball of the foot on [at].
  void plant(
    int s,
    V at, {
    double out = 0.0,
    double rise = 0.0,
    V? knee,
    V ground = V.up,
    V ahead = V.fwd,
    bool edge = false,
  }) {
    final n = ground.unit();
    final toes = ahead.across(n).unit().turn(n, s * out);
    final flat = Frame(V.zero, toes.cross(n), toes, n);
    final ank = ankle(at, rise, toes, n);
    _put(Bone.foot(s), flat.bend(-rise).moved(ank));
    _put(
      Bone.toes(s),
      flat.bend(-2 * atLeast(rise - 90, 0.0)).moved(at + n * Build.toe),
    );
    final h = hip(s);
    final pole = knee ?? (toes + flat.x * (-s * 0.12));
    final kn = reach(h, ank, Build.thigh, Build.shin, pole);
    _strainTo(ank, kn + (ank - kn).unit() * Build.shin);
    final thigh = Frame.along(h, kn - h, -(ank - h), pole);
    _put(Bone.thigh(s), thigh);
    _put(Bone.shin(s), Frame.along(kn, ank - kn, thigh.y, thigh.z));
    if (n.y > 0.7) {
      stance =
          stance +
          (edge
              ? at
              : lerpV(at - toes * 0.09, at, clampD(rise / 40, 0.0, 1.0)));
      planted++;
    }
  }

  /// Kneels the [s] leg with the knee toward [knee].
  void kneel(
    int s,
    V knee, {
    V ahead = V.fwd,
    bool tuck = false,
    double floor = 0.0,
  }) {
    final h = hip(s);
    final kn = h + (knee - h).unit() * Build.thigh;
    _strainTo(knee, kn);
    final fwd = ahead.across(V.up).unit();
    final back = -fwd;
    final rise = floor + (tuck ? 0.15 : 0.045) - kn.y;
    final ank =
        kn +
        back * math.sqrt(Build.shin * Build.shin - rise * rise) +
        V.up * rise;
    final thigh = Frame.along(h, kn - h, fwd);
    _put(Bone.thigh(s), thigh);
    _put(Bone.shin(s), Frame.along(kn, ank - kn, V.down, back));
    final foot = tuck
        ? Frame.along(ank, V.down * 0.96 + fwd * 0.28, fwd)
        : Frame.along(ank, back * 0.95 + V.down * 0.31, V.down);
    _put(Bone.foot(s), foot);
    final ball = foot.at(0.0, Build.ball, -Build.ankle);
    _put(
      Bone.toes(s),
      tuck
          ? Frame.along(ball + V.up * 0.02, fwd, V.up)
          : foot.moved(foot.at(0.0, Build.ball, 0.02 - Build.ankle)),
    );
  }

  /// Swings the [s] leg like [arm], then bends the knee, ankle and toes.
  void leg(
    int s, {
    double raise = 0.0,
    double plane = 90.0,
    double twist = 0.0,
    double knee = 0.0,
    double ankle = 0.0,
    double toes = 0.0,
  }) {
    final thigh = _swing(this[Bone.pelvis], hip(s), s, raise, plane, twist);
    _put(Bone.thigh(s), thigh);
    final shin = thigh.moved(thigh.at(0.0, Build.thigh, 0.0)).bend(-knee);
    _put(Bone.shin(s), shin);
    final foot = shin.moved(shin.at(0.0, Build.shin, 0.0)).bend(90 + ankle);
    _put(Bone.foot(s), foot);
    _put(
      Bone.toes(s),
      foot.moved(foot.at(0.0, Build.ball, 0.02 - Build.ankle)).bend(toes),
    );
  }

  Frame _swing(
    Frame body,
    V root,
    int s,
    double raise,
    double plane,
    double twist,
  ) {
    final e = raise * deg;
    final p = plane * deg;
    final d = body.dir(
      s * math.sin(e) * math.cos(p),
      -math.cos(e),
      math.sin(e) * math.sin(p),
    );
    final axis = (-body.y)
        .cross(body.dir(s * math.cos(p), 0.0, math.sin(p)))
        .unit(body.x);
    final z = body.z.turn(axis, raise).turn(d, -s * twist);
    return Frame.along(root, d, z);
  }

  /// Carries a load of [share] times body weight at [at], for balance.
  void carry(double share, V at) {
    load = share;
    loadAt = at;
  }

  /// Relaxed arms and straight legs for any the pose left out.
  void finish() {
    for (final s in sides) {
      if (!has(Bone.thigh(s))) leg(s);
    }
    for (final s in sides) {
      if (!has(Bone.arm(s))) {
        arm(
          s,
          raise: 3.0,
          plane: 90.0,
          elbow: 16.0,
          pronate: 100.0,
          wrist: 6.0,
        );
      }
    }
  }

  /// How many degrees out from the body's side an arm hangs.
  double hang([double out = 0.035]) {
    final (ribs, hips) = _hangs.putIfAbsent(Figure.shape, _Hang.of);
    return math.max(
      ribs,
      math.asin(clampD((hips + out) / _Hang.hand, 0.0, 0.7)) / deg,
    );
  }

  /// The centre of mass of the body and whatever it carries.
  V com() {
    var m = 0.0;
    var c = V.zero;
    for (final b in Bone.values) {
      if (b.mass > 0) {
        final fr = this[b];
        final p = (b == Bone.footL || b == Bone.footR)
            ? fr.at(0.0, 0.04, -0.04)
            : fr.at(0.0, b.comY, 0.0);
        c = c + p * b.mass;
        m += b.mass;
      }
    }
    if (load > 0) {
      c = c + loadAt * load;
      m += load;
    }
    return c * (1 / m);
  }

  /// The [Figure] posed, for [skin].
  late final Float32List posed = Float32List(Figure.mesh.verts * 3);

  /// Every point of the skin of [bones] in world space.
  void skin(
    List<Bone> bones,
    void Function(double x, double y, double z) block, {
    bool height = false,
  }) {
    final p = posed;
    Figure.pose(this, p, only: bones, height: height);
    final wanted = List<bool>.filled(Bone.values.length, false);
    for (final b in bones) {
      wanted[b.index] = true;
    }
    final lead = Figure.lead;
    final n = Figure.mesh.verts;
    for (var i = 0; i < n; i++) {
      if (wanted[lead[i]] && !p[i * 3].isNaN) {
        block(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]);
      }
    }
  }

  /// The lowest point of the skin of [bones].
  double lowest([List<Bone> bones = Bone.values]) {
    var lo = double.maxFinite;
    skin(bones, (_, y, _) => lo = math.min(lo, y), height: true);
    return lo;
  }
}

/// The torso's bones, for the pieces the mesh replaced.
List<Bone> get torsoBones => _torso;
