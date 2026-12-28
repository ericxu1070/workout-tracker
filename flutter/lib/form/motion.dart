import 'dart:math' as math;
import 'dart:typed_data';

import '../log/kotlin.dart' show toFloat;

import 'elbows.dart';
import 'figure.dart';
import 'body.dart' show Tone;
import 'fit.dart';
import 'rig.dart';

/// One rep's timing in seconds: [out] to the far end, a [pause] there,
/// [back] again, then [rest] at the start. A flow ([from] set) runs straight
/// through and never retraces.
final class Tempo {
  const Tempo(this.out, this.pause, this.back, this.rest, [this.from]);

  final double out;
  final double pause;
  final double back;
  final double rest;
  final double? from;

  double get period => out + pause + back + rest;
  bool get flows => from != null;

  /// How far through the movement (0 start, 1 far end) at [t] seconds.
  double at(double t) {
    final f = from;
    if (f != null) {
      return ((t / period + f).remainder(1) + 1).remainder(1);
    }
    var s = (t.remainder(period) + period).remainder(period);
    if (s < out) return jerk(s / out);
    s -= out;
    if (s < pause) return 1.0;
    s -= pause;
    return s < back ? 1 - jerk(s / back) : 0.0;
  }
}

/// The minimum-jerk curve: smooth to start and stop; flat outside 0..1.
double jerk(double x) {
  final t = clampD(x, 0.0, 1.0);
  return t * t * t * (10 - 15 * t + 6 * t * t);
}

/// [jerk] over the part of the movement from [a] to [b].
double phase(double d, double a, double b) => jerk((d - a) / (b - a));

/// A Catmull-Rom curve through [keys] spaced evenly over d = 0..1.
double spline(double d, List<double> keys) {
  final n = keys.length - 1;
  final x = clampD(d, 0.0, 1.0) * n;
  final i = math.min(x.toInt(), n - 1);
  final t = x - i;
  final p0 = keys[math.max(i - 1, 0)];
  final p1 = keys[i];
  final p2 = keys[i + 1];
  final p3 = keys[math.min(i + 2, n)];
  return 0.5 *
      (2 * p1 +
          (p2 - p0) * t +
          (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
          (3 * p1 - p0 - 3 * p2 + p3) * t * t * t);
}

/// The hip height standing tall with the knees just short of locked.
const stand = 0.93;

const _steps = 32;
const _turn = 12.0;

typedef PoseAt = void Function(Poser p, double d);

/// One exercise or stretch, solved once: [build] poses the figure at a
/// progress d from 0 to 1, [tempo] times a rep, [balance] keeps the centre
/// of mass over the feet, [ground] rests the lowest point on the floor.
final class Motion {
  Motion(
    this.tempo,
    this._build, {
    this.balance = false,
    this.ground = false,
    this.yaw,
    this.side = 0,
  }) : steps = tempo.flows ? math.max(_steps, tempo.period ~/ 0.75) : _steps;

  final String _body = Figure.shape;
  bool _solved = false;

  /// Whether [solve] has run.
  bool get solved => _solved;

  /// Solves the move, once, on the body [Figure.shape] named when it was
  /// made: the poses and the view read what this works out, and call it on
  /// first use.
  void solve() {
    if (_solved) return;
    _solved = true;
    Figure.wearing(_body, _solveSteps);
  }

  void _solveSteps() {
    _twists = [
      for (var k = 0; k <= steps; k++) Float64List(Figure.joints.length),
    ];
    _swivels = [Float64List(steps + 1), Float64List(steps + 1)];
    _spins = [Float64List(steps + 1), Float64List(steps + 1)];
    final p = Poser();
    final fixes = <V>[];
    for (var k = 0; k <= steps; k++) {
      final it = _solve(p, k / steps);
      _elbows(p, k / steps, it, k == 0 ? 0.0 : _turn);
      for (var side = 0; side < 2; side++) {
        _swivels[side][k] = p.swivel[side];
        _spins[side][k] = p.spin[side];
      }
      fixes.add(it);
    }
    final laps = tempo.flows ? 2 : 1;
    for (final a in [..._swivels, ..._spins]) {
      if (tempo.flows) a[steps] = a[0];
      for (var lap = 0; lap < laps; lap++) {
        for (var k = 1; k <= steps; k++) {
          a[k] = clampD(a[k], a[k - 1] - _turn, a[k - 1] + _turn);
        }
        if (tempo.flows) a[0] = a[steps];
      }
      for (var lap = 0; lap < laps; lap++) {
        for (var k = steps - 1; k >= 0; k--) {
          a[k] = clampD(a[k], a[k + 1] - _turn, a[k + 1] + _turn);
        }
        if (tempo.flows) a[steps] = a[0];
      }
    }
    for (var k = 0; k <= steps; k++) {
      for (var side = 0; side < 2; side++) {
        p.swivel[side] = _swivels[side][k];
        p.spin[side] = _spins[side][k];
      }
      p.breath = 0.0;
      p.shift = fixes[k];
      p.reset();
      _build(p, k / steps);
      p.finish();
      for (var j = 0; j < p.twist.length; j++) {
        _twists[k][j] = Figure.twist(p, j)?.twist ?? 0.0;
      }
    }
    _fix = [
      Float64List.fromList([for (final f in fixes) f.x]),
      Float64List.fromList([for (final f in fixes) f.y]),
      Float64List.fromList([for (final f in fixes) f.z]),
    ];
    for (var j = 0; j < p.twist.length; j++) {
      for (var k = 1; k <= steps; k++) {
        _twists[k][j] += 360 * rint((_twists[k - 1][j] - _twists[k][j]) / 360);
      }
      var lo = _twists[0][j];
      var hi = _twists[0][j];
      for (final t in _twists) {
        lo = math.min(lo, t[j]);
        hi = math.max(hi, t[j]);
      }
      final mid = (lo + hi) / 2;
      for (final t in _twists) {
        t[j] -= 360 * rint(mid / 360);
      }
    }
    final views = tempo.flows ? math.max(4, tempo.period ~/ 0.5) : 4;
    final seen = [
      for (var k = 0; k <= 2 * views; k++) _seen(p, k / (2 * views)),
    ];
    _radius = _frame([for (var k = 0; k <= views; k++) seen[2 * k]]);
    final sight = Sight(_center, _radius * eyeAt);
    for (final at in seen) {
      _each(at, sight.add);
    }
    _turning = sight.around(tilted: false);
    _tilting = sight.around(tilted: true);
    _resting = sight.from(
      yaw ?? defaultYaw,
      (point) => p.framed(point, pads: true),
    );
  }

  final Tempo tempo;
  final PoseAt _build;
  final bool balance;
  final bool ground;

  /// The camera bearing to open on when gear or the head would hide the body.
  final double? yaw;

  /// The side that works in a move done one side at a time; 0 for both.
  final int side;

  final int steps;
  late final List<Float64List> _fix;
  late final List<Float64List> _twists;
  late final List<Float64List> _swivels;
  late final List<Float64List> _spins;

  final _center = Float32List(3);
  late final double _radius;

  /// Where the camera looks.
  Float32List get center {
    solve();
    return _center;
  }

  /// How far out the camera sits to see every pose.
  double get radius {
    solve();
    return _radius;
  }

  late final Framed _resting;
  late final Framed _turning;
  late final Framed _tilting;

  /// What holds the far end of the rep from the bearing it opens on.
  Framed get resting {
    solve();
    return _resting;
  }

  /// What holds the whole rep from every side.
  Framed get turning {
    solve();
    return _turning;
  }

  /// What holds the whole rep from every side and height.
  Framed get tilting {
    solve();
    return _tilting;
  }

  /// Where a still at [d], seen from [yaw], sits in a view [w] by [h]: as in
  /// its row, in the square in the middle, and as [open] goes to 1 where
  /// [turning] has it. In between it passes poses [resting] has no room for,
  /// so there the view gives way to the pose, set on [p].
  (double, double, double) opening(
    Poser p,
    double open,
    double d,
    double yaw,
    double w,
    double h,
  ) {
    final side = math.min(w, h);
    final (f, x, y) = resting.fill(side, side);
    final (f1, x1, y1) = turning.fill(w, h);
    double go(double from, double to) => from + (to - from) * open;
    final view = (
      go(f, f1),
      go(x + (w - side) / 2, x1),
      go(y + (h - side) / 2, y1),
    );
    if (open <= 0 || open >= 1) return view;
    pose(p, d);
    return Sight(_center, _radius * eyeAt).from(yaw, p.framed).keep(view, w, h);
  }

  /// Poses [p] at progress [d]; [breath] (0..1) lifts the chest a little.
  void pose(Poser p, double d, [double breath = 0.0]) {
    solve();
    final x = clampD(d, 0.0, 1.0) * steps;
    final i = math.min(x.toInt(), steps - 1);
    p.breath = breath;
    p.shift = V(spline(d, _fix[0]), spline(d, _fix[1]), spline(d, _fix[2]));
    for (var j = 0; j < p.twist.length; j++) {
      p.twist[j] = lerp(_twists[i][j], _twists[i + 1][j], x - i);
    }
    p.reset();
    for (var k = 0; k < 2; k++) {
      p.swivel[k] = spline(d, _swivels[k]);
      p.spin[k] = spline(d, _spins[k]);
    }
    _build(p, d);
    p.finish();
  }

  void _at(Poser p, double d, V shift) {
    p.breath = 0.0;
    p.shift = shift;
    p.reset();
    _build(p, d);
    p.finish();
  }

  void _elbows(Poser p, double d, V shift, double bound) {
    for (var side = 0; side < 2; side++) {
      final s = side == 0 ? l : r;
      _at(p, d, shift);
      if (!p.reached[side]) {
        p.swivel[side] = 0.0;
        p.spin[side] = 0.0;
        continue;
      }
      final was = [p.swivel[side], p.spin[side]];
      final flat = !p.closed(s);
      double get(int j) => j == 0 ? p.swivel[side] : p.spin[side];
      void put(int j, double v) =>
          j == 0 ? p.swivel[side] = v : p.spin[side] = v;
      double turns() {
        var sum = 0.0;
        for (var j = 0; j < 2; j++) {
          final v = get(j);
          sum += 0.05 * v.abs() + 0.1 * (v - was[j]).abs();
        }
        return sum;
      }

      double cost() => p.cost(s) + turns() + 1e5 * p.strain;
      final clear = p.cost(s) <= 1.0;
      var low = cost();
      if (clear && was[0] == 0.0 && was[1] == 0.0) continue;
      void tryAt(int j, double to) {
        final v = bound > 0 ? clampD(to, was[j] - bound, was[j] + bound) : to;
        final keep = get(j);
        if (v == keep) return;
        put(j, v);
        _at(p, d, shift);
        final c = cost();
        if (c < low) {
          low = c;
        } else {
          put(j, keep);
        }
      }

      if (clear && bound > 0) {
        tryAt(0, 0.0);
        tryAt(1, 0.0);
        continue;
      }
      void search(int j, double wide) {
        final from = get(j);
        if (bound > 0) {
          var step = bound;
          for (var n = 0; n < 3; n++) {
            final b = get(j);
            tryAt(j, b - step);
            tryAt(j, b + step);
            step /= 2;
          }
          return;
        }
        if (from == 0.0 && wide > 0) {
          for (var k = 1; k <= 6; k++) {
            tryAt(j, -k * wide / 6);
            tryAt(j, k * wide / 6);
          }
        } else {
          tryAt(j, 0.0);
          tryAt(j, from - 20);
          tryAt(j, from + 20);
        }
        var step = 10.0;
        for (var n = 0; n < 3; n++) {
          final b = get(j);
          tryAt(j, b - step);
          tryAt(j, b + step);
          step /= 2;
        }
      }

      search(0, 120.0);
      if (flat) {
        final spun = p.spin[side];
        search(1, 30.0);
        if (p.spin[side] != spun) search(0, 0.0);
      }
    }
    _at(p, d, shift);
  }

  V _solve(Poser p, double d) {
    var shift = V.zero;
    _at(p, d, shift);
    if (balance) {
      for (var n = 0; n < 8; n++) {
        final over = p._support();
        if (over == null) continue;
        final c = p.com();
        shift = shift + V(over.x - c.x, 0.0, over.z - c.z);
        _at(p, d, shift);
      }
    }
    if (ground) shift = shift + V(0.0, -p.lowest(), 0.0);
    if (!ground) {
      for (var k = 0; k < 2; k++) {
        final near = [
          for (final b in _settles)
            if (p._near(b)) b,
        ];
        if (near.isEmpty) break;
        final sink = -p.lowest(near);
        if (sink <= 0.001) break;
        final held = p.strain;
        _at(p, d, shift + V(0.0, sink, 0.0));
        if (p.strain > held + 0.001) {
          _at(p, d, shift);
          break;
        }
        shift = shift + V(0.0, sink, 0.0);
      }
    }
    return shift;
  }

  /// Where every point the camera keeps in view is at [d]: x, y and z in turn.
  Float64List _seen(Poser p, double d) {
    pose(p, d);
    var most = Figure.mesh.verts;
    for (final g in p.gear) {
      most += g.mesh.verts;
    }
    final at = Float64List(3 * most);
    var n = 0;
    p.framed((x, y, z) {
      at[n] = x;
      at[n + 1] = y;
      at[n + 2] = z;
      n += 3;
    });
    return Float64List.sublistView(at, 0, n);
  }

  static void _each(
    Float64List at,
    void Function(double x, double y, double z) block,
  ) {
    for (var i = 0; i < at.length; i += 3) {
      block(at[i], at[i + 1], at[i + 2]);
    }
  }

  double _frame(List<Float64List> seen) {
    final lo = Float64List(3)..fillRange(0, 3, double.maxFinite);
    final hi = Float64List(3)..fillRange(0, 3, -double.maxFinite);
    for (final at in seen) {
      _each(at, (x, y, z) {
        lo[0] = math.min(lo[0], x);
        hi[0] = math.max(hi[0], x);
        lo[1] = math.min(lo[1], y);
        hi[1] = math.max(hi[1], y);
        lo[2] = math.min(lo[2], z);
        hi[2] = math.max(hi[2], z);
      });
    }
    for (var k = 0; k < 3; k++) {
      _center[k] = (lo[k] + hi[k]) / 2;
    }
    var far = 0.0;
    for (final at in seen) {
      _each(at, (x, y, z) {
        far = math.max(
          far,
          math.sqrt(
            sq(x - _center[0]) + sq(y - _center[1]) + sq(z - _center[2]),
          ),
        );
      });
    }
    return toFloat(far + 0.04);
  }
}

final _settles = [
  for (final b in Bone.values)
    if (!sides.any(
      (s) => b == Bone.hand(s) || b == Bone.foot(s) || b == Bone.toes(s),
    ))
      b,
];

extension Moves on Poser {
  /// Every point the camera keeps in view: the skin and the gear it lifts or
  /// marks seen, and with [pads] what it lies, sits or leans on.
  void framed(
    void Function(double x, double y, double z) block, {
    bool pads = false,
  }) {
    skin(Bone.values, block);
    for (final g in gear) {
      if (g.held || g.seen || pads && g.tone == Tone.pad) {
        g.mesh.each(g.frame, g.sx, g.sy, g.sz, block);
      }
    }
  }

  V? _support() {
    if (planted > 0) return stance * (1.0 / planted);
    if (closed(l) && closed(r)) return (hand(l) + hand(r)) * 0.5;
    return null;
  }

  bool _near(Bone b) {
    if (!has(b)) return false;
    final f = this[b];
    return math.min(f.o.y, f.at(0.0, Figure.length(b), 0.0).y) <
        Figure.reach(b) + 0.05;
  }

  /// Both feet flat, the balls [width] apart and [ahead] of the hips.
  void feet({
    double width = 0.26,
    double ahead = 0.1,
    double out = 8.0,
    double rise = 0.0,
  }) {
    for (final s in sides) {
      plant(s, V(s * width / 2, 0.0, ahead), out: out, rise: rise);
    }
  }

  /// A bar level across the body at [bar], held [width] apart.
  void hold(
    V bar,
    double width,
    V palm,
    V elbow, {
    bool across = true,
    int round = 0,
  }) {
    for (final s in sides) {
      grip(
        s,
        bar + V(s * width / 2, 0.0, 0.0),
        V(s * elbow.x, elbow.y, elbow.z),
        V(s * palm.x, palm.y, palm.z),
        across ? V.left : null,
        round,
      );
    }
  }

  /// Pitches the trunk, turned [yaw] degrees to its left, so that, with the
  /// hips at [hip], the shoulders land on [sh].
  void trunk(
    V hip,
    V sh, {
    double waist = 0.0,
    double chest = 0.0,
    double side = 0.0,
    double twist = 0.0,
    double yaw = 0.0,
  }) {
    pelvis(hip, yaw: yaw);
    spine(waist: waist, chest: chest, side: side, twist: twist);
    final q = (shouldersAt - this[Bone.pelvis].o).turn(V.up, -yaw);
    final w = (sh - hip).turn(V.up, -yaw);
    pelvis(
      hip,
      pitch: (math.atan2(w.z, w.y) - math.atan2(q.z, q.y)) / deg,
      yaw: yaw,
    );
    spine(waist: waist, chest: chest, side: side, twist: twist);
    nudge(sh + shift - shouldersAt);
  }

  /// How far the hips sit from the shoulders with the spine bent as given.
  double trunkLength({double waist = 0.0, double chest = 0.0}) {
    pelvis(V.zero);
    spine(waist: waist, chest: chest);
    return (shouldersAt - this[Bone.pelvis].o).len;
  }

  /// Rests the lowest point of [bones] at height [y].
  void rest(double y, [List<Bone> bones = Bone.trunk]) =>
      nudge(V(0.0, y + shift.y - lowest(bones), 0.0));

  /// How far the skin of [bones] stands out along [n] from [at], under a
  /// flat tip of radius [r]; negative infinity when no skin is near.
  double proud(List<Bone> bones, V at, V n, {double r = 0.03, V? across}) {
    var far = double.negativeInfinity;
    skin(bones, (x, y, z) {
      final dx = x - at.x;
      final dy = y - at.y;
      final dz = z - at.z;
      final along = dx * n.x + dy * n.y + dz * n.z;
      var ox = dx - n.x * along;
      var oy = dy - n.y * along;
      var oz = dz - n.z * along;
      if (across != null) {
        final a = ox * across.x + oy * across.y + oz * across.z;
        ox -= across.x * a;
        oy -= across.y * a;
        oz -= across.z * a;
      }
      final off = ox * ox + oy * oy + oz * oz;
      if (off < (r + 0.15) * (r + 0.15)) {
        far = math.max(far, along - atLeast(math.sqrt(off) - r, 0.0));
      }
    });
    return far;
  }

  /// How far the skin of [bones] must back off along -[n] to clear a rod of
  /// radius [r] through [c] lying along [across].
  double sunk(List<Bone> bones, V c, V n, double r, V across) {
    final wide = r + 0.008;
    var deep = 0.0;
    skin(bones, (x, y, z) {
      final dx = x - c.x;
      final dy = y - c.y;
      final dz = z - c.z;
      final along = dx * n.x + dy * n.y + dz * n.z;
      final a = dx * across.x + dy * across.y + dz * across.z;
      final ox = dx - n.x * along - across.x * a;
      final oy = dy - n.y * along - across.y * a;
      final oz = dz - n.z * along - across.z * a;
      final off = math.sqrt(ox * ox + oy * oy + oz * oz);
      if (off < wide) {
        deep = math.max(
          deep,
          atMost((wide - off) / (wide - r), 1.0) *
              (along + math.sqrt(wide * wide - off * off)),
        );
      }
    });
    return deep;
  }

  /// Moves the trunk and head back until none of their skin is inside a bar
  /// of radius [r] across the body through [bar].
  void behind(V bar, double r) {
    final over = sunk(Bone.trunk, bar, V.fwd, r, V.left);
    if (over > 0) nudge(V(0.0, 0.0, -over));
  }

  /// Lays the [s] palm on the skin of [b], [down] metres along it and [out]
  /// degrees round from its front toward its outside.
  void palmOn(int s, Bone b, double down, V elbow, [double out = 0.0]) {
    final f = this[b];
    final n = f.z.turn(f.y, b.constant.endsWith('_L') ? -out : out);
    V on(double t) {
      final it = f.at(0.0, t, 0.0);
      return it + n * atLeast(proud([b], it, n, r: 0.08), 0.03);
    }

    final back = f.y.across(n).unit() * 0.075 - n * 0.022;
    bool short(V at) =>
        (at - back - shoulder(s)).len > Build.upperArm + Build.forearm;
    var at = on(down);
    if (short(at)) {
      var lo = 0.0;
      var hi = down;
      for (var k = 0; k < 10; k++) {
        final t = (lo + hi) / 2;
        if (short(on(t))) {
          hi = t;
        } else {
          lo = t;
        }
      }
      at = on(lo);
    }
    palm(s, at, f.y, elbow, n);
  }

  /// Lays the [s] palm on the back of the other hand.
  void palmOnHand(
    int s,
    V elbow, {
    List<Bone> under = const [],
    bool crossed = false,
  }) {
    final b = Bone.hand(-s);
    final f = this[b];
    final c = f.at(0.0, 0.075, 0.0);
    palm(
      s,
      c - f.z * atLeast(proud([...under, b], c, -f.z, r: 0.06), 0.02),
      crossed ? -f.y : c - shoulder(s),
      elbow,
      -f.z,
    );
  }

  /// The lowest of the skin of [bones] between [back] and [front] along z.
  double under(List<Bone> bones, double back, double front) {
    var low = double.maxFinite;
    skin(bones, (_, y, z) {
      if (z >= back && z <= front && y < low) low = y;
    });
    return low;
  }

  /// Lifts the trunk until the thighs rest on a seat at [y], from [back] to
  /// [front], and places the legs again with [legs].
  void sitOn(double y, double back, double front, void Function() legs) {
    legs();
    for (var k = 0; k < 3; k++) {
      final low = under([Bone.thighL, Bone.thighR], back, front);
      if (low < y - 0.001) {
        nudge(V(0.0, y - low, 0.0));
        legs();
      }
    }
  }

  /// How far behind the spine a back pad's face lies on the back's skin.
  double backOf(V at, V front, [double r = 0.3]) => atLeast(
    proud([Bone.pelvis, Bone.waist, Bone.chest], at, -front, r: r),
    0.08,
  );
}

/// How far below the shoulders straight arms hold a bar [width] wide that
/// sits [ahead] of them.
double drop(double width, [double ahead = 0.0]) {
  final out = width / 2 - Build.shoulder;
  return math.sqrt(Build.arm * Build.arm - out * out - ahead * ahead) - 0.003;
}

/// The first of [options] with the least [cost], each costed once in order,
/// as Kotlin's `minBy` picks.
double argMin(Iterable<double> options, double Function(double) cost) {
  final it = options.iterator..moveNext();
  var best = it.current;
  var least = cost(best);
  while (it.moveNext()) {
    final c = cost(it.current);
    if (c < least) {
      best = it.current;
      least = c;
    }
  }
  return best;
}

/// A move done to each side in turn, a [rep] over the left arm and then one
/// over the right; d = 0 is the far end over the left.
Motion sideToSide(
  Tempo rep,
  void Function(Poser p, double d, int side) pose, {
  double? yaw,
}) => Motion(Tempo(rep.period, 0.0, rep.period, 0.0, 0.0), yaw: yaw, (p, d) {
  final t = 2 * rep.period * d;
  final turn = rep.pause + rep.back + rep.rest / 2;
  pose(
    p,
    rep.at(rep.out + t),
    (t - turn) % (2 * rep.period) < rep.period ? r : l,
  );
});
