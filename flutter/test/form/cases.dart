import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:repsilon/form/body.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/rig.dart';

/// How far, in metres (or degrees, or millimetres buried), a Dart number may
/// sit from its Kotlin case. Kotlin writes each to 1e-9. Positions are float
/// sums, about 6e-8 m apart at a metre, and the only arithmetic that is not
/// the same operation for operation is libm (sin, cos, atan2, acos, asin),
/// whose last-bit differences can move a float sum one step.
const tolerance = 1e-6;

void loadBodies() {
  for (final b in Figure.bodies) {
    Figure.load(
      b,
      ByteData.sublistView(File('assets/form/figure-$b.bin').readAsBytesSync()),
    );
  }
}

List<Map<String, Object?>> cases(String name) => (jsonDecode(
  File('../oracle/cases/$name.json').readAsStringSync(),
) as List<Object?>).cast<Map<String, Object?>>();

T withBody<T>(String body, T Function() run) {
  final was = Figure.shape;
  Figure.shape = body;
  try {
    return run();
  } finally {
    Figure.shape = was;
  }
}

/// The largest gap any replay found between a Dart number and its case.
var widest = 0.0;

/// Where [got] and [want] differ by more than [tolerance], as paths.
List<String> differences(Object? got, Object? want, [String at = '']) {
  final out = <String>[];
  void walk(Object? g, Object? w, String path) {
    if (g is Map<String, Object?> && w is Map<String, Object?>) {
      if (g.keys.toSet().difference(w.keys.toSet()).isNotEmpty ||
          g.length != w.length) {
        out.add('$path keys ${g.keys} != ${w.keys}');
        return;
      }
      for (final k in w.keys) {
        walk(g[k], w[k], '$path.$k');
      }
    } else if (g is List && w is List) {
      if (g.length != w.length) {
        out.add('$path length ${g.length} != ${w.length}');
        return;
      }
      for (var i = 0; i < g.length; i++) {
        walk(g[i], w[i], '$path[$i]');
      }
    } else if (g is double && (w is num || w is String)) {
      final want = w is String ? double.parse(w) : (w as num).toDouble();
      if (g.isNaN && want.isNaN || g == want) return;
      final gap = (g - want).abs();
      if (gap.isFinite) widest = math.max(widest, gap);
      if (!(gap <= tolerance)) out.add('$path $g != $want');
    } else if (g != w) {
      out.add('$path $g != $w');
    }
  }

  walk(got, want, at);
  return out;
}

List<int> spread(int n, [int count = 60]) => [
  for (var i = 0; i < count; i++) (i * n) ~/ count + (i * 7) % 13,
];

List<double> v(V x) => [x.x, x.y, x.z];

List<double> frame(Frame f) => [...v(f.o), ...v(f.x), ...v(f.y), ...v(f.z)];

List<double> skinned(Poser p, {required bool normals}) {
  final nv = Figure.mesh.verts;
  final pos = Float32List(nv * 3);
  final norm = Float32List(nv * 3);
  Figure.pose(p, pos, norm: normals ? norm : null);
  return [
    for (final i in spread(nv)) ...[
      for (var k = 0; k < 3; k++) pos[i * 3 + k],
      if (normals)
        for (var k = 0; k < 3; k++) norm[i * 3 + k],
    ],
  ];
}

String _kind(Mesh m) => identical(m, Body.rod)
    ? 'rod'
    : identical(m, Body.ball)
    ? 'ball'
    : identical(m, Body.box)
    ? 'box'
    : '?';

List<Object?> gear(Poser p) => [
  for (final g in p.gear)
    [
      _kind(g.mesh),
      g.tone.name.toUpperCase(),
      g.held,
      g.seen,
      g.piece,
      g.sx,
      g.sy,
      g.sz,
      ...frame(g.frame),
    ],
];

Map<String, Object?> pose(Poser p) => {
  'shift': v(p.shift),
  'swivel': p.swivel.toList(),
  'spin': p.spin.toList(),
  'twist': p.twist.toList(),
  'strain': p.strain,
  'fist': [for (final s in sides) p.closed(s)],
  'curl': [for (final s in sides) p.curled(s)],
  'frames': [for (final b in Bone.values) frame(p[b])],
  'gear': gear(p),
  'skin': skinned(p, normals: false),
};

List<Object?> tempo(Tempo t) => [
  t.out,
  t.pause,
  t.back,
  t.rest,
  t.flows,
  t.period,
];

const ds = [0.0, 0.41, 0.77, 1.0];

/// A move's case output, solved on the body the figure wears.
Map<String, Object?> motion(Motion m) {
  final p = Poser();
  final t = m.tempo;
  return {
    'tempo': tempo(t),
    'at': [
      for (final x in [0.0, 0.37, 1.9, t.period * 0.61, t.period * 1.27, -0.45])
        t.at(x),
    ],
    'balance': m.balance,
    'ground': m.ground,
    'yaw': m.yaw,
    'side': m.side,
    'center': m.center.toList(),
    'radius': m.radius,
    'still': [
      for (final d in ds)
        if (m.still(d) case (final c, final r)) [...c, r],
    ],
    'poses': [
      for (final d in ds)
        () {
          m.pose(p, d);
          return pose(p);
        }(),
    ],
  };
}

Object? _rounded(Object? x) => switch (x) {
  final double d when !d.isFinite => '$d',
  final double d => double.parse(d.toStringAsFixed(9)),
  final List<Object?> l => [for (final e in l) _rounded(e)],
  final Map<String, Object?> m => {
    for (final e in m.entries) e.key: _rounded(e.value),
  },
  _ => x,
};

/// The cases in [name] that override Kotlin's where Eric changed the figure
/// on purpose (2026-12-13). With CHANGED_CASES=write in the environment each
/// one's output is first written again from Dart.
List<Map<String, Object?>> changedCases(
  String name,
  Object? Function(Map<String, Object?> input) out,
) {
  if (Platform.environment['CHANGED_CASES'] == 'write') {
    loadBodies();
    final lines = [
      for (final c in cases(name))
        jsonEncode({
          'in': c['in'],
          'out': _rounded(out(c['in']! as Map<String, Object?>)),
        }),
    ];
    File('../oracle/cases/$name.json')
        .writeAsStringSync('[\n${lines.join(',\n')}\n]\n');
  }
  return cases(name);
}

/// Which Kotlin case [c] is: its input without anything but these [keys].
String caseKey(
  Map<String, Object?> c, [
  List<String> keys = const ['id', 'body'],
]) {
  final input = c['in']! as Map<String, Object?>;
  return [for (final k in keys) input[k]].join(' ');
}
