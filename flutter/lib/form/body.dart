import 'dart:math' as math;
import 'dart:typed_data';

import 'rig.dart';

/// A closed mesh in its part's frame: positions and unit normals (x, y, z per
/// vertex) and triangles wound counter-clockwise seen from outside.
final class Mesh {
  Mesh(this.pos, this.norm, this.tri, [Int32List? edges])
    : edges = edges ?? _welded(pos, tri);

  final Float32List pos;
  final Float32List norm;
  final Int32List tri;

  /// Each edge once as six ints: one side's two vertices and triangle, then
  /// the other side's (-1 for an open edge).
  final Int32List edges;

  int get verts => pos.length ~/ 3;
  int get tris => tri.length ~/ 3;

  static Int32List _welded(Float32List pos, Int32List tri) {
    final verts = pos.length ~/ 3;
    final weld = <int, int>{};
    int key(int i, int k) => (pos[i * 3 + k] * 1e4 + 0.5).floor();
    final id = List<int>.generate(verts, (i) {
      final k = key(i, 0) * 4000003 * 4000003 + key(i, 1) * 4000003 + key(i, 2);
      return weld.putIfAbsent(k, () => i);
    });
    final slot = <int, int>{};
    final out = <int>[];
    for (var t = 0; t < tri.length ~/ 3; t++) {
      for (var e = 0; e < 3; e++) {
        final a = tri[t * 3 + e];
        final b = tri[t * 3 + (e + 1) % 3];
        final int k =
            math.min<int>(id[a], id[b]) * verts + math.max<int>(id[a], id[b]);
        final s = slot[k];
        if (s == null) {
          slot[k] = out.length;
          out.addAll([a, b, t, -1, -1, -1]);
        } else {
          out[s + 3] = b;
          out[s + 4] = a;
          out[s + 5] = t;
        }
      }
    }
    return Int32List.fromList(out);
  }

  /// Every point of this mesh placed by [f] and the stretch, in world space.
  void each(
    Frame f,
    double sx,
    double sy,
    double sz,
    void Function(double x, double y, double z) block,
  ) {
    for (var i = 0; i < verts; i++) {
      final x = pos[i * 3] * sx;
      final y = pos[i * 3 + 1] * sy;
      final z = pos[i * 3 + 2] * sz;
      block(
        f.o.x + f.x.x * x + f.y.x * y + f.z.x * z,
        f.o.y + f.x.y * x + f.y.y * y + f.z.y * z,
        f.o.z + f.x.z * x + f.y.z * y + f.z.z * z,
      );
    }
  }
}

/// A cross-section at [y]: an ellipse [a] across and [b] deep, its centre
/// moved [cz] forward.
final class Ring {
  const Ring(this.y, this.a, this.b, [this.cz = 0.0]);

  final double y;
  final double a;
  final double b;
  final double cz;
}

final class _Builder {
  final _p = <double>[];
  final _t = <int>[];
  int get size => _p.length ~/ 3;

  int v(double x, double y, double z) {
    _p
      ..add(x)
      ..add(y)
      ..add(z);
    return size - 1;
  }

  void tri(int a, int b, int c) => _t
    ..add(a)
    ..add(b)
    ..add(c);

  Mesh build() {
    final p = _p;
    final t = _t;
    final n = Float64List(p.length);
    for (var i = 0; i < t.length; i += 3) {
      final a = t[i] * 3;
      final b = t[i + 1] * 3;
      final c = t[i + 2] * 3;
      final ux = p[b] - p[a];
      final uy = p[b + 1] - p[a + 1];
      final uz = p[b + 2] - p[a + 2];
      final vx = p[c] - p[a];
      final vy = p[c + 1] - p[a + 1];
      final vz = p[c + 2] - p[a + 2];
      final nx = uy * vz - uz * vy;
      final ny = uz * vx - ux * vz;
      final nz = ux * vy - uy * vx;
      for (final k in [a, b, c]) {
        n[k] += nx;
        n[k + 1] += ny;
        n[k + 2] += nz;
      }
    }
    final norm = Float32List(p.length);
    for (var i = 0; i < size; i++) {
      final l = atLeast(
        math.sqrt(
          n[i * 3] * n[i * 3] +
              n[i * 3 + 1] * n[i * 3 + 1] +
              n[i * 3 + 2] * n[i * 3 + 2],
        ),
        1e-12,
      );
      for (var k = 0; k < 3; k++) {
        norm[i * 3 + k] = n[i * 3 + k] / l;
      }
    }
    return Mesh(Float32List.fromList(p), norm, Int32List.fromList(t));
  }
}

/// A smooth closed shape through [rings] (bottom to top), domed [base] metres
/// below the first and [tip] above the last.
Mesh loft(int sides, double base, double tip, List<Ring> rings) {
  const m = 3;
  final first = rings.first;
  final last = rings.last;
  final all = <Ring>[];
  for (var k = m; k >= 1; k--) {
    final f = k * math.pi / (2 * m + 2);
    all.add(
      Ring(
        first.y - base * math.sin(f),
        first.a * math.cos(f),
        first.b * math.cos(f),
        first.cz,
      ),
    );
  }
  all.addAll(rings);
  for (var k = 1; k <= m; k++) {
    final f = k * math.pi / (2 * m + 2);
    all.add(
      Ring(
        last.y + tip * math.sin(f),
        last.a * math.cos(f),
        last.b * math.cos(f),
        last.cz,
      ),
    );
  }
  final b = _Builder();
  final bottom = b.v(0.0, first.y - base, first.cz);
  for (final r in all) {
    for (var k = 0; k < sides; k++) {
      final th = 2 * math.pi * k / sides;
      b.v(r.a * math.cos(th), r.y, r.cz + r.b * math.sin(th));
    }
  }
  final top = b.v(0.0, last.y + tip, last.cz);
  int at(int i, int k) => 1 + i * sides + k % sides;
  for (var k = 0; k < sides; k++) {
    b.tri(bottom, at(0, k), at(0, k + 1));
  }
  for (var i = 0; i < all.length - 1; i++) {
    for (var k = 0; k < sides; k++) {
      b.tri(at(i, k), at(i + 1, k), at(i, k + 1));
      b.tri(at(i, k + 1), at(i + 1, k), at(i + 1, k + 1));
    }
  }
  for (var k = 0; k < sides; k++) {
    b.tri(top, at(all.length - 1, k + 1), at(all.length - 1, k));
  }
  return b.build();
}

/// The gear's shapes: a rod, a box and a ball.
abstract final class Body {
  /// A rod of radius 1 from y = 0 to y = 1 with flat ends.
  static final Mesh rod = () {
    final b = _Builder();
    const n = 16;
    List<int> ring(double y) => [
      for (var i = 0; i < n; i++)
        b.v(math.cos(2 * math.pi * i / n), y, math.sin(2 * math.pi * i / n)),
    ];
    final lo = ring(0.0);
    final hi = ring(1.0);
    for (var k = 0; k < n; k++) {
      final j = (k + 1) % n;
      b.tri(lo[k], hi[k], lo[j]);
      b.tri(lo[j], hi[k], hi[j]);
    }
    final bottom = b.v(0.0, 0.0, 0.0);
    final capLo = ring(0.0);
    final top = b.v(0.0, 1.0, 0.0);
    final capHi = ring(1.0);
    for (var k = 0; k < n; k++) {
      final j = (k + 1) % n;
      b.tri(bottom, capLo[k], capLo[j]);
      b.tri(top, capHi[j], capHi[k]);
    }
    return b.build();
  }();

  /// A cube of side 1 centred on its frame, each face with its own corners.
  static final Mesh box = () {
    final b = _Builder();
    const faces = [
      [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0],
      [-1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0],
      [0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0],
      [0.0, -1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0],
      [0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
      [0.0, 0.0, -1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
    ];
    for (final f in faces) {
      final c = [
        for (var k = 0; k < 4; k++)
          () {
            final su = (k == 1 || k == 2) ? 0.5 : -0.5;
            final sv = k >= 2 ? 0.5 : -0.5;
            return b.v(
              f[0] / 2 + f[3] * su + f[6] * sv,
              f[1] / 2 + f[4] * su + f[7] * sv,
              f[2] / 2 + f[5] * su + f[8] * sv,
            );
          }(),
      ];
      b.tri(c[0], c[1], c[2]);
      b.tri(c[0], c[2], c[3]);
    }
    return b.build();
  }();

  /// A ball of radius 1.
  static final Mesh ball = loft(12, 1.0, 1.0, const [Ring(0.0, 1.0, 1.0)]);
}

/// What a piece of equipment is made of, which sets its shade.
enum Tone { metal, rubber, pad }

/// A piece of equipment: [mesh] stretched by [sx], [sy], [sz] along [frame]'s
/// axes; [held] when the figure lifts it, [seen] when the camera keeps it in
/// view though it stands.
final class Placed {
  Placed(this.mesh, this.frame, this.sx, this.sy, this.sz, this.tone);

  final Mesh mesh;
  final Frame frame;
  final double sx;
  final double sy;
  final double sz;
  final Tone tone;
  bool held = false;
  bool seen = false;

  /// Which length of its item this is, from 0.
  int piece = 0;
}

const _piece = 0.42;

extension Gear on Poser {
  void _held(void Function() place) {
    final from = gear.length;
    place();
    for (var i = from; i < gear.length; i++) {
      gear[i].held = true;
    }
  }

  /// Marks the gear [place] adds as [Placed.seen].
  void seen(void Function() place) {
    final from = gear.length;
    place();
    for (var i = from; i < gear.length; i++) {
      gear[i].seen = true;
    }
  }

  /// A rod of radius [r] from [a] to [b].
  void rod(V a, V b, double r, [Tone tone = Tone.metal]) {
    final len = (b - a).len;
    final n = math.max(1, (len / _piece).ceil());
    final f = Frame.along(a, b - a, V.fwd, V.up);
    for (var i = 0; i < n; i++) {
      gear.add(
        Placed(Body.rod, f.moved(lerpV(a, b, i / n)), r, len / n, r, tone)
          ..piece = i,
      );
    }
  }

  /// A disc of radius [r] and [thick]ness centred on [c], facing [axis].
  void disc(V c, V axis, double r, double thick, [Tone tone = Tone.rubber]) {
    final u = axis.unit();
    gear.add(
      Placed(
        Body.rod,
        Frame.along(c - u * (thick / 2), u, V.fwd, V.up),
        r,
        thick,
        r,
        tone,
      ),
    );
  }

  /// A box [w] by [h] by [d] along [f]'s axes, centred on [f]'s origin.
  void block(Frame f, double w, double h, double d, [Tone tone = Tone.pad]) {
    final most = math.max(math.max(w, h), d);
    final n = math.max(1, (most / _piece).ceil());
    final (V axis, double len) = most == w
        ? (f.x, w)
        : most == h
        ? (f.y, h)
        : (f.z, d);
    for (var i = 0; i < n; i++) {
      final c = f.o + axis * (len * ((i + 0.5) / n - 0.5));
      gear.add(
        Placed(
          Body.box,
          f.moved(c),
          axis == f.x ? w / n : w,
          axis == f.y ? h / n : h,
          axis == f.z ? d / n : d,
          tone,
        )..piece = i,
      );
    }
  }

  /// An upright box on the floor, its top centre at ([x], [h], [z]).
  void blockAt(
    double x,
    double z,
    double w,
    double h,
    double d, [
    Tone tone = Tone.pad,
  ]) => block(Frame.world.moved(V(x, h / 2, z)), w, h, d, tone);

  void ball(V c, double r, [Tone tone = Tone.metal]) =>
      gear.add(Placed(Body.ball, Frame.world.moved(c), r, r, r, tone));

  /// A barbell level across the figure centred on [mid].
  void barbell(
    V mid, {
    double plate = 0.225,
    double half = 0.655,
    double sleeve = 0.445,
  }) => _held(() {
    rod(mid + V(-half, 0.0, 0.0), mid + V(half, 0.0, 0.0), 0.014);
    for (final s in sides) {
      final o = mid + V(s * half, 0.0, 0.0);
      disc(o + V(s * 0.012, 0.0, 0.0), V.left, 0.032, 0.024, Tone.metal);
      rod(o, o + V(s * sleeve, 0.0, 0.0), 0.025);
      disc(o + V(s * 0.075, 0.0, 0.0), V.left, plate, 0.09);
      disc(o + V(s * 0.135, 0.0, 0.0), V.left, 0.035, 0.03, Tone.metal);
    }
  });

  /// A hex bar around the figure, its handles level with [mid].
  void hexBar(V mid) => _held(() {
    final at = [
      for (final (x, z) in const [(0.28, 0.32), (0.46, 0.0), (0.28, -0.32)])
        for (final s in sides) mid + V(s * x, 0.0, z),
    ];
    for (final (a, b) in const [(0, 2), (2, 4), (4, 5), (5, 3), (3, 1)]) {
      rod(at[a], at[b], 0.016);
    }
    for (final s in sides) {
      rod(at[s == l ? 0 : 1], at[s == l ? 4 : 5], 0.018);
      final o = mid + V(s * 0.46, 0.0, 0.0);
      rod(o, o + V(s * 0.36, 0.0, 0.0), 0.025);
      disc(o + V(s * 0.16, 0.0, 0.0), V.left, 0.225, 0.09);
    }
  });

  /// A kettlebell hanging from its handle at [c] along [down].
  void kettlebell(V c, V down) => _held(() {
    final u = down.unit();
    final b = c + u * 0.17;
    rod(c - V.left * 0.06, c + V.left * 0.06, 0.012);
    for (final s in sides) {
      rod(
        c + V(s * 0.06, 0.0, 0.0),
        b - u * 0.07 + V(s * 0.05, 0.0, 0.0),
        0.012,
      );
    }
    ball(b, 0.1);
  });

  /// A dumbbell whose handle runs through [c] along [axis].
  void dumbbell(V c, V axis, [double head = 0.058]) => _held(() {
    final u = axis.unit();
    rod(c - u * 0.07, c + u * 0.07, 0.016);
    disc(c + u * 0.105, u, head, 0.07);
    disc(c - u * 0.105, u, head, 0.07);
  });

  /// A cable from [a] to [b].
  void cable(V a, V b) => rod(a, b, 0.005);
}
