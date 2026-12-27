import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../log/kotlin.dart' show toFloat;

import 'body.dart';
import 'motion.dart';
import 'rig.dart';

/// How far (degrees) a twisting joint's child has turned about its own length
/// [a] since rest; [at] is the joint at rest.
final class Twist {
  const Twist(this.a, this.twist, this.at);

  final V a;
  final double twist;
  final V at;
}

/// The figure as one continuous mesh skinned to the 19 bones: MakeHuman's
/// base mesh with hair of our own, baked per body into `figure-<body>.bin`
/// (see NOTICE). Each frame every vertex follows its bones (up to four) by
/// linear blend skinning in float arithmetic, as the Kotlin app does, and a
/// closed hand swaps in a fist. Bodies are read from bytes with [load].
abstract final class Figure {
  static const version = 2;
  static const twistSteps = 32;

  static const bodies = [
    'male',
    'female',
    'male-bodybuilder',
    'male-normal',
    'female-bodybuilder',
    'female-normal',
  ];

  /// The body for a sex and build ("athletic", "bodybuilder" or "normal").
  static String body(bool female, String build) =>
      (female ? 'female' : 'male') + (build == 'athletic' ? '' : '-$build');

  /// The body the figure wears, one of [bodies].
  static String shape = 'male';

  static final _data = <String, FigureData>{};

  /// Reads the body [name] from its baked file's [bytes].
  static void load(String name, ByteData bytes) =>
      _data[name] ??= FigureData._(name, bytes);

  static bool loaded(String name) => _data.containsKey(name);

  /// Runs [work] in a background isolate wearing the [shape] the figure
  /// wears now, whose body must be loaded, and returns what it made.
  static Future<T> apart<T>(T Function() work) {
    final body = shape;
    final data = current;
    return Isolate.run(() {
      _data[body] = data;
      shape = body;
      return work();
    });
  }

  /// Starts [work] in the root zone, so callers in any zone can share it,
  /// and hands back what it made as a function that returns it or throws
  /// its failure, for each caller to call in its own zone: a future's error
  /// never reaches a listener in another error zone.
  static Future<T Function()> shared<T>(Future<T> Function() work) =>
      Zone.root.run(
        () => Future.sync(work).then<T Function()>(
          (made) =>
              () => made,
          onError: (Object e, StackTrace s) =>
              () => Error.throwWithStackTrace(e, s),
        ),
      );

  /// Runs [work] with [body] as the [shape], then puts the shape back.
  static T wearing<T>(String body, T Function() work) {
    final was = shape;
    shape = body;
    try {
      return work();
    } finally {
      shape = was;
    }
  }

  static FigureData get current =>
      _data[shape] ??
      (throw StateError('figure-$shape.bin is not loaded; call Figure.load'));

  static Mesh get mesh => current.mesh;
  static Int32List get lead => current.lead;

  /// The shoulders, whose twist runs down the upper arm.
  static final joints = [for (final s in sides) (Bone.chest, Bone.arm(s))];

  /// The elbows, whose twist runs down the forearm up to [hingeFull].
  static final hinges = [for (final s in sides) (Bone.arm(s), Bone.forearm(s))];

  static const hingeFull = 120.0;

  static final twisting = [...joints, ...hinges];

  /// The rig's bind pose as Poser angles.
  static final Poser rest = () {
    final p = Poser();
    p.pelvis(const V(0.0, stand, 0.0));
    for (final s in sides) {
      p.arm(
        s,
        raise: 39.6,
        plane: 0.0,
        twist: 8.6,
        elbow: 46.9,
        pronate: 96.4,
        wrist: 14.0,
        clear: 0.0,
      );
      p.leg(s, raise: 7.0, plane: 22.5, knee: 8.1);
    }
    return p;
  }();

  /// How long each bone is in Poser, from its joint to the next.
  static double length(Bone b) => switch (b) {
    Bone.pelvis => Build.pelvis,
    Bone.waist => Build.waist,
    Bone.chest => Build.chest,
    Bone.neck => Build.neck,
    Bone.armL || Bone.armR => Build.upperArm,
    Bone.forearmL || Bone.forearmR => Build.forearm,
    Bone.thighL || Bone.thighR => Build.thigh,
    Bone.shinL || Bone.shinR => Build.shin,
    _ => 0.0,
  };

  static Twist? twist(Poser p, int j) => current.twist(p, j);
  static Twist? hinge(Poser p, int j) => current.hinge(p, j);

  /// How far the skin that follows [b] most reaches from it at rest.
  static double reach(Bone b) => current.reach[b.index];

  static int get blends =>
      Bone.values.length + twisting.length * (twistSteps + 1);

  /// Bends the mesh to [p]: each vertex's world position into [pos] and,
  /// when given, its normal into [norm]. Only the vertices that follow
  /// [only] most, and are among [verts] when given, are written.
  static void pose(
    Poser p,
    Float32List pos, {
    Float32List? norm,
    List<Bone> only = Bone.values,
    bool height = false,
    Int32List? verts,
  }) => current.pose(p, pos, norm, only, height, verts);
}

final class _Reader {
  _Reader(this.b);

  final ByteData b;
  int at = 0;

  int int32() => b.getInt32((at += 4) - 4, Endian.little);

  Float32List floats(int n) {
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = b.getFloat32(at + i * 4, Endian.little);
    }
    at += 4 * n;
    return out;
  }

  Int32List shorts(int n, {bool unsigned = false}) {
    final out = Int32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = unsigned
          ? b.getUint16(at + i * 2, Endian.little)
          : b.getInt16(at + i * 2, Endian.little);
    }
    at += 2 * n;
    return out;
  }

  Int32List bytes(int n, {bool unsigned = false}) {
    final out = Int32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = unsigned ? b.getUint8(at + i) : b.getInt8(at + i);
    }
    at += n;
    return out;
  }

  Float64List doubles(int n) {
    final out = Float64List(n);
    for (var i = 0; i < n; i++) {
      out[i] = b.getFloat64(at + i * 8, Endian.little);
    }
    at += 8 * n;
    return out;
  }
}

/// A body's mesh and how it bends, from its baked file.
final class FigureData {
  FigureData._(String name, ByteData bytes) {
    final r = _Reader(bytes);
    if (r.int32() != Figure.version) throw StateError('figure-$name version');
    final nv = r.int32();
    final nt = r.int32();
    final nh = r.int32();
    final ne = r.int32();
    final ns = r.int32();
    if (Bone.values.length + ns != Figure.blends) {
      throw StateError('figure-$name twist steps');
    }
    final pos = r.floats(nv * 3);
    final norm = r.floats(nv * 3);
    final tri = r.shorts(nt * 3);
    final edges = r.shorts(ne);
    mesh = Mesh(pos, norm, tri, edges);
    lead = r.bytes(nv);
    _bones = r.bytes(nv * 4, unsigned: true);
    stepJoint = r.bytes(ns);
    _stepAlong = r.floats(ns);
    final w = r.bytes(nv * 4, unsigned: true);
    _weights = Float32List(nv * 4);
    for (var i = 0; i < w.length; i++) {
      _weights[i] = w[i] / 255;
    }
    reach = r.doubles(Bone.values.length);
    final hand = r.shorts(nh, unsigned: true);
    _slot = Int32List(nv)..fillRange(0, nv, -1);
    for (var k = 0; k < nh; k++) {
      _slot[hand[k]] = k;
    }
    _left = r.bytes(nh);
    _fist = r.floats(nh * 3);
    _fistNorm = r.floats(nh * 3);
    _byBone = [
      for (var b = 0; b < Bone.values.length; b++)
        Int32List.fromList([
          for (var i = 0; i < nv; i++)
            if (lead[i] == b) i,
        ]),
    ];
    _stepsOf = [
      for (var b = 0; b < Bone.values.length; b++)
        Int32List.fromList(
          ({
            for (final i in _byBone[b])
              for (var k = 0; k < 4; k++)
                if (_weights[i * 4 + k] != 0 &&
                    _bones[i * 4 + k] - Bone.values.length >= 0)
                  _bones[i * 4 + k] - Bone.values.length,
          }.toList()..sort()),
        ),
    ];
  }

  late final Mesh mesh;
  late final Int32List lead;
  late final Float64List reach;
  late final Int32List _bones;
  late final Float32List _weights;
  late final Int32List stepJoint;
  late final Float32List _stepAlong;
  late final Int32List _slot;
  late final Int32List _left;
  late final Float32List _fist;
  late final Float32List _fistNorm;
  late final List<Int32List> _byBone;
  late final List<Int32List> _stepsOf;

  Frame _bind(Bone b) => Figure.rest[b];

  Twist? twist(Poser p, int j) {
    final (parent, child) = Figure.joints[j];
    if (!p.has(child) || !p.has(parent)) return null;
    final c = p[parent];
    final cb = _bind(parent);
    final f = p[child];
    final fb = _bind(child);
    V q(V v) {
      final w = f.dir(v.dot(fb.x), v.dot(fb.y), v.dot(fb.z));
      return cb.dir(w.dot(c.x), w.dot(c.y), w.dot(c.z));
    }

    final a = fb.y;
    final b = q(a);
    final swing = math.acos(clampD(a.dot(b), -1.0, 1.0)) / deg;
    final k = a.cross(b).unit(fb.x);
    final u = fb.x;
    final tu = q(u).turn(k, -swing);
    final turn = math.atan2(a.dot(u.cross(tu)), u.dot(tu)) / deg;
    final tw = turn + 360 * rint((p.twist[j] - turn) / 360);
    return Twist(a, tw, fb.o);
  }

  Twist? hinge(Poser p, int j) {
    final (parent, child) = Figure.twisting[j];
    if (!p.has(child) || !p.has(parent)) return null;
    double turned(Frame a, Frame f) {
      final u = a.x.across(f.y);
      return math.atan2(u.cross(f.x).dot(f.y), u.dot(f.x)) / deg;
    }

    final fb = _bind(child);
    final raw = turned(p[parent], p[child]) - turned(_bind(parent), fb);
    final t = raw - 360 * rint(raw / 360);
    final run = clampD((180 - t.abs()) / (180 - Figure.hingeFull), 0.0, 1.0);
    return Twist(fb.y, t * run * run * (3 - 2 * run), fb.o);
  }

  final _r1 = Float32List(9);
  final _r = Float32List(9);
  Float32x4List _cols = Float32x4List(0);

  void _turn(V k, double degrees, Float32List out) {
    final c = math.cos(degrees * deg);
    final sn = math.sin(degrees * deg);
    final t = 1 - c;
    out[0] = c + t * k.x * k.x;
    out[1] = t * k.x * k.y - sn * k.z;
    out[2] = t * k.x * k.z + sn * k.y;
    out[3] = t * k.x * k.y + sn * k.z;
    out[4] = c + t * k.y * k.y;
    out[5] = t * k.y * k.z - sn * k.x;
    out[6] = t * k.x * k.z - sn * k.y;
    out[7] = t * k.y * k.z + sn * k.x;
    out[8] = c + t * k.z * k.z;
  }

  void _times(Float32List x, int xo, Float32List y, Float32List out) {
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        out[i * 3 + j] = toFloat(
          toFloat(
                toFloat(x[xo + i * 4] * y[j]) +
                    toFloat(x[xo + i * 4 + 1] * y[3 + j]),
              ) +
              toFloat(x[xo + i * 4 + 2] * y[6 + j]),
        );
      }
    }
  }

  void pose(
    Poser p,
    Float32List pos,
    Float32List? norm,
    List<Bone> only,
    bool height,
    Int32List? verts,
  ) {
    final nb = Bone.values.length;
    final m = p.blend;
    final count = m.length ~/ 12;
    final placed = List<bool>.filled(count, false);
    for (final b in Bone.values) {
      if (!p.has(b)) continue;
      placed[b.index] = true;
      final f = p[b];
      final rb = _bind(b);
      final o = b.index * 12;
      final fx = [f.x.x, f.x.y, f.x.z];
      final fy = [f.y.x, f.y.y, f.y.z];
      final fz = [f.z.x, f.z.y, f.z.z];
      final rx = [rb.x.x, rb.x.y, rb.x.z];
      final ry = [rb.y.x, rb.y.y, rb.y.z];
      final rz = [rb.z.x, rb.z.y, rb.z.z];
      final ro = [rb.o.x, rb.o.y, rb.o.z];
      final fo = [f.o.x, f.o.y, f.o.z];
      for (var i = 0; i < 3; i++) {
        var t = fo[i];
        for (var j = 0; j < 3; j++) {
          final e = fx[i] * rx[j] + fy[i] * ry[j] + fz[i] * rz[j];
          m[o + i * 4 + j] = e;
          t -= e * ro[j];
        }
        m[o + i * 4 + 3] = t;
      }
    }
    final twists = [
      for (var j = 0; j < Figure.twisting.length; j++)
        j < Figure.joints.length ? twist(p, j) : hinge(p, j),
    ];
    final wanted = List<bool>.filled(nb, false);
    for (final b in only) {
      wanted[b.index] = true;
    }
    final needed = List<bool>.filled(stepJoint.length, false);
    for (var b = 0; b < nb; b++) {
      if (wanted[b]) {
        for (final s in _stepsOf[b]) {
          needed[s] = true;
        }
      }
    }
    final r1 = _r1;
    final rr = _r;
    for (var s = 0; s < stepJoint.length; s++) {
      final j = stepJoint[s];
      final c = Figure.twisting[j].$2.index * 12;
      final o = (nb + s) * 12;
      placed[nb + s] = placed[c ~/ 12];
      if (!placed[c ~/ 12] || !needed[s]) continue;
      final tw = twists[j];
      if (tw == null) {
        m.setRange(o, o + 12, m, c);
        continue;
      }
      _turn(tw.a, -tw.twist * toFloat(1 - _stepAlong[s]), r1);
      _times(m, c, r1, rr);
      final ax = tw.at.x;
      final ay = tw.at.y;
      final az = tw.at.z;
      final qx = toFloat(
        toFloat(ax) - toFloat(r1[0] * ax + r1[1] * ay + r1[2] * az),
      );
      final qy = toFloat(
        toFloat(ay) - toFloat(r1[3] * ax + r1[4] * ay + r1[5] * az),
      );
      final qz = toFloat(
        toFloat(az) - toFloat(r1[6] * ax + r1[7] * ay + r1[8] * az),
      );
      for (var row = 0; row < 3; row++) {
        m[o + row * 4] = rr[row * 3];
        m[o + row * 4 + 1] = rr[row * 3 + 1];
        m[o + row * 4 + 2] = rr[row * 3 + 2];
        m[o + row * 4 + 3] = toFloat(
          toFloat(
                toFloat(
                      toFloat(m[c + row * 4] * qx) +
                          toFloat(m[c + row * 4 + 1] * qy),
                    ) +
                    toFloat(m[c + row * 4 + 2] * qz),
              ) +
              m[c + row * 4 + 3],
        );
      }
    }
    if (_cols.length < count * 4) _cols = Float32x4List(count * 4);
    final cols = _cols;
    for (var b = 0; b < count; b++) {
      if (!placed[b]) continue;
      final o = b * 12;
      for (var k = 0; k < 4; k++) {
        cols[b * 4 + k] = Float32x4(m[o + k], m[o + 4 + k], m[o + 8 + k], 0);
      }
    }
    final closedL = p.closed(l);
    final closedR = p.closed(r);
    final curlL = toFloat(p.curled(l));
    final curlR = toFloat(p.curled(r));
    final rest = mesh.pos;
    final restNorm = mesh.norm;
    final weights = _weights;
    final bones = _bones;
    final slot = _slot;
    final left = _left;
    final fistPos = _fist;
    final fistNorm = _fistNorm;
    final zero = Float32x4.zero();
    void vertex(int i) {
      var a0 = zero, a1 = zero, a2 = zero, a3 = zero;
      var sum = 0.0;
      for (var k = 0; k < 4; k++) {
        final w = weights[i * 4 + k];
        final b = bones[i * 4 + k];
        if (w == 0 || !placed[b]) continue;
        sum = toFloat(sum + w);
        final ws = Float32x4.splat(w);
        a0 += cols[b * 4] * ws;
        a1 += cols[b * 4 + 1] * ws;
        a2 += cols[b * 4 + 2] * ws;
        a3 += cols[b * 4 + 3] * ws;
      }
      if (sum < toFloat(0.999)) {
        final d = Float32x4.splat(sum);
        a0 /= d;
        a1 /= d;
        a2 /= d;
        a3 /= d;
      }
      final h = slot[i];
      final fisted = h >= 0 && (left[h] != 0 ? closedL : closedR);
      final vs = fisted ? fistPos : rest;
      final at = fisted ? h * 3 : i * 3;
      var v = Float32x4(vs[at], vs[at + 1], vs[at + 2], 0);
      final c = (h < 0 || fisted) ? 0.0 : (left[h] != 0 ? curlL : curlR);
      if (c > 0) {
        final to = Float32x4(
          fistPos[h * 3],
          fistPos[h * 3 + 1],
          fistPos[h * 3 + 2],
          0,
        );
        v += (to - v) * Float32x4.splat(c);
      }
      final out =
          a0 * Float32x4.splat(v.x) +
          a1 * Float32x4.splat(v.y) +
          a2 * Float32x4.splat(v.z) +
          a3;
      if (height) {
        pos[i * 3 + 1] = out.y;
        pos[i * 3] = sum == 0 ? double.nan : 0.0;
        return;
      }
      pos[i * 3] = out.x;
      pos[i * 3 + 1] = out.y;
      pos[i * 3 + 2] = out.z;
      if (norm == null) return;
      final ns = fisted ? fistNorm : restNorm;
      var n = Float32x4(ns[at], ns[at + 1], ns[at + 2], 0);
      if (c > 0) {
        final to = Float32x4(
          fistNorm[h * 3],
          fistNorm[h * 3 + 1],
          fistNorm[h * 3 + 2],
          0,
        );
        n += (to - n) * Float32x4.splat(c);
      }
      final turned =
          a0 * Float32x4.splat(n.x) +
          a1 * Float32x4.splat(n.y) +
          a2 * Float32x4.splat(n.z);
      norm[i * 3] = turned.x;
      norm[i * 3 + 1] = turned.y;
      norm[i * 3 + 2] = turned.z;
    }

    if (verts != null) {
      for (final i in verts) {
        if (wanted[lead[i]]) vertex(i);
      }
    } else {
      for (var b = 0; b < nb; b++) {
        if (!wanted[b]) continue;
        for (final i in _byBone[b]) {
          vertex(i);
        }
      }
    }
  }
}
