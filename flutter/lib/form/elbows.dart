import 'dart:math' as math;
import 'dart:typed_data';

import 'body.dart';
import 'figure.dart';
import 'joints.dart';
import 'rig.dart';

const _slice = 0.02;

/// Each part of a body's skin at rest as a stack of ellipses across its
/// bone: rough, but quick to ask how deep a point lies in it.
final class Hull {
  Hull._() {
    final mesh = Figure.mesh;
    final lead = Figure.lead;
    final pos = mesh.pos;
    for (final b in Bone.values) {
      final r = Figure.rest[b];
      final pts = <List<double>>[];
      for (var i = 0; i < mesh.verts; i++) {
        if (lead[i] != b.index) continue;
        final v = V(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]) - r.o;
        pts.add([v.dot(r.x), v.dot(r.y), v.dot(r.z)]);
      }
      if (pts.isEmpty) continue;
      final ends = [
        for (var a = 0; a < 3; a++)
          (
            pts.map((q) => q[a]).reduce(math.min),
            pts.map((q) => q[a]).reduce(math.max),
          ),
      ];
      final lo = ends[1].$1;
      final n = ((ends[1].$2 - lo) / _slice).floor() + 1;
      final box = [
        for (var k = 0; k < n; k++) [1e9, -1e9, 1e9, -1e9],
      ];
      for (final q in pts) {
        final c = box[((q[1] - lo) / _slice).toInt()];
        c[0] = math.min(c[0], q[0]);
        c[1] = math.max(c[1], q[0]);
        c[2] = math.min(c[2], q[2]);
        c[3] = math.max(c[3], q[2]);
      }
      for (var k = 1; k < n; k++) {
        if (box[k][0] > box[k][1]) box[k] = box[k - 1];
      }
      for (var k = n - 2; k >= 0; k--) {
        if (box[k][0] > box[k][1]) box[k] = box[k + 1];
      }
      _from[b.index] = lo;
      for (var a = 0; a < 3; a++) {
        _ball[b.index * 4 + a] = (ends[a].$1 + ends[a].$2) / 2;
      }
      var sum = 0.0;
      for (final e in ends) {
        sum += sq((e.$2 - e.$1) / 2 + 0.005);
      }
      _ball[b.index * 4 + 3] = math.sqrt(sum);
      final s = Float64List(n * 4);
      for (var k = 0; k < n; k++) {
        final c = box[k];
        s[k * 4] = (c[0] + c[1]) / 2;
        s[k * 4 + 1] = math.max((c[1] - c[0]) / 2, 0.005);
        s[k * 4 + 2] = (c[2] + c[3]) / 2;
        s[k * 4 + 3] = math.max((c[3] - c[2]) / 2, 0.005);
      }
      _slices[b.index] = s;
    }
    for (var k = 0; k < 2; k++) {
      final s = sides[k];
      final parts = [
        Bone.arm(s).index,
        Bone.forearm(s).index,
        Bone.hand(s).index,
      ];
      final verts = <int>[];
      for (var i = 0; i < mesh.verts; i += 2) {
        if (parts.contains(lead[i])) verts.add(i);
      }
      arm.add(Int32List.fromList(verts));
      part.add(
        Int32List.fromList([for (final i in verts) parts.indexOf(lead[i])]),
      );
    }
  }

  final _from = Float64List(Bone.values.length);
  final _slices = List<Float64List?>.filled(Bone.values.length, null);
  final _ball = Float64List(Bone.values.length * 4);

  /// Per side, every other vertex of the arm, and which of its three parts
  /// (upper arm, forearm, hand) it follows.
  final arm = <Int32List>[];
  final part = <Int32List>[];

  static final _hulls = <String, Hull>{};
  static Hull of() => _hulls.putIfAbsent(Figure.shape, Hull._);

  bool near(int b, Frame f, Float64List lo, Float64List hi) {
    if (_slices[b] == null) return false;
    final c = f.at(_ball[b * 4], _ball[b * 4 + 1], _ball[b * 4 + 2]);
    final out =
        sq(math.max(0.0, math.max(lo[0] - c.x, c.x - hi[0]))) +
        sq(math.max(0.0, math.max(lo[1] - c.y, c.y - hi[1]))) +
        sq(math.max(0.0, math.max(lo[2] - c.z, c.z - hi[2])));
    return out < sq(_ball[b * 4 + 3]);
  }

  double depth(int b, Frame f, double x, double y, double z) {
    final s = _slices[b];
    if (s == null) return 0.0;
    final dx = x - f.o.x;
    final dy = y - f.o.y;
    final dz = z - f.o.z;
    final k = ((dx * f.y.x + dy * f.y.y + dz * f.y.z - _from[b]) / _slice)
        .floor();
    if (k < 0 || k * 4 >= s.length) return 0.0;
    final u = (dx * f.x.x + dy * f.x.y + dz * f.x.z - s[k * 4]) / s[k * 4 + 1];
    final w =
        (dx * f.z.x + dy * f.z.y + dz * f.z.z - s[k * 4 + 2]) / s[k * 4 + 3];
    final r = math.sqrt(u * u + w * w);
    return r >= 1 ? 0.0 : (1 - r) * math.min(s[k * 4 + 1], s[k * 4 + 3]);
  }
}

final _into = [
  for (final s in sides)
    () {
      final own = {
        Bone.arm(s),
        Bone.forearm(s),
        Bone.hand(s),
        Bone.handL,
        Bone.handR,
      };
      return [
            {...own, Bone.chest, Bone.neck},
            own,
            own,
          ]
          .map(
            (skip) => [
              for (final b in Bone.values)
                if (!skip.contains(b)) b,
            ],
          )
          .toList();
    }(),
];

double _deep(Placed g, double x, double y, double z) {
  final f = g.frame;
  final dx = x - f.o.x;
  final dy = y - f.o.y;
  final dz = z - f.o.z;
  final lx = dx * f.x.x + dy * f.x.y + dz * f.x.z;
  final ly = dx * f.y.x + dy * f.y.y + dz * f.y.z;
  final lz = dx * f.z.x + dy * f.z.y + dz * f.z.z;
  if (identical(g.mesh, Body.rod)) {
    return math.min(
      math.min(g.sx - math.sqrt(lx * lx + lz * lz), ly),
      g.sy - ly,
    );
  }
  if (identical(g.mesh, Body.ball)) {
    return g.sx - math.sqrt(dx * dx + dy * dy + dz * dz);
  }
  return math.min(
    math.min(g.sx / 2 - lx.abs(), g.sy / 2 - ly.abs()),
    g.sz / 2 - lz.abs(),
  );
}

const _armJoints = [
  'elbow',
  'forearm',
  'wrist',
  'wrist side',
  'arm behind',
  'arm across',
];

extension Elbows on Poser {
  /// How deep the [s] arm's skin lies in the rest of the body, its gear and
  /// the floor: the deepest point of each of its three parts, in mm, summed.
  double buried(int s) {
    final h = Hull.of();
    final k = s == l ? 0 : 1;
    final p = posed;
    Figure.pose(
      this,
      p,
      only: [Bone.arm(s), Bone.forearm(s), Bone.hand(s)],
      verts: h.arm[k],
    );
    final worst = Float64List(3);
    final into = _into[k];
    final frames = [for (final b in Bone.values) this[b]];
    final verts = h.arm[k];
    final part = h.part[k];
    final fist = closed(s);
    final lo = [
      for (var i = 0; i < 3; i++)
        Float64List(3)..fillRange(0, 3, double.maxFinite),
    ];
    final hi = [
      for (var i = 0; i < 3; i++)
        Float64List(3)..fillRange(0, 3, -double.maxFinite),
    ];
    for (var j = 0; j < verts.length; j++) {
      for (var a = 0; a < 3; a++) {
        final c = p[verts[j] * 3 + a];
        lo[part[j]][a] = math.min(lo[part[j]][a], c);
        hi[part[j]][a] = math.max(hi[part[j]][a], c);
      }
    }
    final near = [
      for (var k = 0; k < 3; k++)
        [
          for (final b in into[k])
            if (h.near(b.index, frames[b.index], lo[k], hi[k])) b,
        ],
    ];
    for (var j = 0; j < verts.length; j++) {
      final v = verts[j];
      final x = p[v * 3];
      final y = p[v * 3 + 1];
      final z = p[v * 3 + 2];
      var d = math.max(0.0, -y);
      for (final b in near[part[j]]) {
        d = math.max(d, h.depth(b.index, frames[b.index], x, y, z));
      }
      if (part[j] < 2 || !fist) {
        for (final g in gear) {
          d = math.max(d, _deep(g, x, y, z));
        }
      }
      worst[part[j]] = math.max(worst[part[j]], d);
    }
    return (worst[0] + worst[1] + worst[2]) * 1000;
  }

  /// How many degrees past what a person can do the [s] arm's joints are bent.
  double past(int s) {
    final a = angles();
    final n = s == l ? ' L' : ' R';
    var sum = 0.0;
    for (final j in _armJoints) {
      final (lo, hi) = range[j]!;
      final v = a[j + n]!;
      sum += math.max(0.0, math.max(lo - v, v - hi));
    }
    return sum;
  }

  /// What the [s] arm costs the pose: buried mm plus 25 per degree past range.
  double cost(int s) => buried(s) + 25 * past(s);
}
