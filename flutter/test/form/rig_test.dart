import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/elbows.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/joints.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';

import 'cases.dart';

V _v(Object? x) {
  final l = (x! as List).cast<num>();
  return V(l[0].toDouble(), l[1].toDouble(), l[2].toDouble());
}

V? _vOrNull(Object? x) => x == null ? null : _v(x);

double _d(Object? x) => (x! as num).toDouble();

double? _dOrNull(Object? x) => x == null ? null : _d(x);

int _i(Object? x) => (x! as num).toInt();

Poser _seeded(Map<String, Object?> input) {
  final p = Poser();
  p.breath = _d(input['breath']);
  for (var k = 0; k < 2; k++) {
    p.swivel[k] = _d((input['swivel']! as List)[k]);
    p.spin[k] = _d((input['spin']! as List)[k]);
    p.twist[k] = _d((input['twist']! as List)[k]);
  }
  for (final c in (input['calls']! as List).cast<List<Object?>>()) {
    final a = c.sublist(1);
    switch (c[0]) {
      case 'pelvis':
        p.pelvis(_v(a[0]), pitch: _d(a[1]), yaw: _d(a[2]), roll: _d(a[3]));
      case 'spine':
        p.spine(
          waist: _d(a[0]),
          chest: _d(a[1]),
          side: _d(a[2]),
          twist: _d(a[3]),
        );
      case 'head':
        p.head(
          nod: _d(a[0]),
          turn: _d(a[1]),
          tilt: _d(a[2]),
          retract: _d(a[3]),
        );
      case 'shoulders':
        p.shoulders(up: _dOrNull(a[0]), fwd: _d(a[1]), side: _i(a[2]));
      case 'arm':
        p.arm(
          _i(a[0]),
          raise: _d(a[1]),
          plane: _d(a[2]),
          twist: _d(a[3]),
          elbow: _d(a[4]),
          pronate: _d(a[5]),
          wrist: _d(a[6]),
          fist: a[7]! as bool,
          clear: _dOrNull(a[8]),
        );
      case 'grip':
        p.grip(
          _i(a[0]),
          _v(a[1]),
          _v(a[2]),
          _v(a[3]),
          _vOrNull(a[4]),
          _i(a[5]),
        );
      case 'curl':
        p.curl(_i(a[0]), _d(a[1]));
      case 'palm':
        p.palm(_i(a[0]), _v(a[1]), _v(a[2]), _v(a[3]), _v(a[4]));
      case 'leg':
        p.leg(
          _i(a[0]),
          raise: _d(a[1]),
          plane: _d(a[2]),
          twist: _d(a[3]),
          knee: _d(a[4]),
          ankle: _d(a[5]),
          toes: _d(a[6]),
        );
      case 'plant':
        p.plant(
          _i(a[0]),
          _v(a[1]),
          out: _d(a[2]),
          rise: _d(a[3]),
          knee: _vOrNull(a[4]),
          ground: _v(a[5]),
          ahead: _v(a[6]),
          edge: a[7]! as bool,
        );
      case 'kneel':
        p.kneel(
          _i(a[0]),
          _v(a[1]),
          ahead: _v(a[2]),
          tuck: a[3]! as bool,
          floor: _d(a[4]),
        );
      default:
        throw ArgumentError(c[0]);
    }
  }
  p.finish();
  return p;
}

Map<String, Object?> _body(String body) => withBody(body, () {
  final mesh = Figure.mesh;
  final lead = Figure.lead;
  final p = Poser();
  return {
    'verts': mesh.verts,
    'tris': mesh.tris,
    'edges': mesh.edges.length,
    'lead': [
      for (final b in Bone.values) lead.where((it) => it == b.index).length,
    ],
    'pos': [
      for (final i in spread(mesh.verts))
        for (var k = 0; k < 3; k++) mesh.pos[i * 3 + k],
    ],
    'tri': [
      for (final t in spread(mesh.tris))
        for (var k = 0; k < 3; k++) mesh.tri[t * 3 + k],
    ],
    'edge': [
      for (final e in spread(mesh.edges.length ~/ 6))
        for (var k = 0; k < 6; k++) mesh.edges[e * 6 + k],
    ],
    'hang': [
      for (final out in [0.0, 0.035, 0.06, 0.072, 0.11]) p.hang(out),
    ],
    'rest': skinned(Figure.rest, normals: true),
  };
});

Map<String, Object?> _posed(Map<String, Object?> input) =>
    withBody(input['body']! as String, () {
      final p = _seeded(input);
      final angles = p.angles();
      return {
        'strain': p.strain,
        'frames': [for (final b in Bone.values) frame(p[b])],
        'fist': [for (final s in sides) p.closed(s)],
        'hand': [for (final s in sides) v(p.hand(s))],
        'skin': skinned(p, normals: true),
        'lowest': [
          for (final bones in [
            Bone.values,
            Bone.trunk,
            [Bone.handL, Bone.footR],
            [Bone.armR, Bone.forearmR],
          ])
            p.lowest(bones),
        ],
        'com': v(p.com()),
        'angles': angles.keys.toList(),
        'degrees': angles.values.toList(),
        'buried': [for (final s in sides) p.buried(s)],
        'past': [for (final s in sides) p.past(s)],
        'cost': [for (final s in sides) p.cost(s)],
      };
    });

Tempo _tempo(List<Object?> t, Object? from) =>
    Tempo(_d(t[0]), _d(t[1]), _d(t[2]), _d(t[3]), _dOrNull(from));

Map<String, Object?> _curves(Map<String, Object?> input) {
  final xs = [for (var i = 0; i < 41; i++) -0.25 + i * 0.0375];
  final tempos = [
    for (final (i, t)
        in (input['tempos']! as List).cast<List<Object?>>().indexed)
      _tempo(t, (input['from']! as List)[i]),
  ];
  return {
    'jerk': [for (final x in xs) jerk(x)],
    'phase': [for (final x in xs) phase(x, 0.2, 0.7)],
    'spline': [
      for (final x in xs) spline(x, const [0.1, 0.9, -0.3, 0.45]),
    ],
    'at': [
      for (final t in tempos)
        [for (var i = 0; i < 37; i++) t.at(-3.0 + i * 0.83)],
    ],
  };
}

void main() {
  setUpAll(loadBodies);

  final changed = {
    for (final c in changedCases('figure_rig_changed', _solved)) caseKey(c): c,
  };
  final kotlin = cases('figure_rig');

  test('every rig case changed on purpose replaces a Kotlin one', () {
    expect(changed.keys, everyElement(isIn(kotlin.map(caseKey))));
  });

  for (final (i, c) in kotlin.indexed) {
    final input = c['in']! as Map<String, Object?>;
    final name = input.containsKey('calls')
        ? 'seeded pose #$i on ${input['body']}'
        : input.containsKey('body')
        ? 'the ${input['body']} mesh'
        : input.containsKey('keys')
        ? 'the curves'
        : 'resolving ids';
    final mine = changed[caseKey(c)];
    test('$name matches ${mine == null ? 'Kotlin' : 'its changed case'}', () {
      expect(differences(_solved(input), (mine ?? c)['out']).take(8), isEmpty);
    });
  }
}

Object? _solved(Map<String, Object?> input) => input.containsKey('calls')
    ? _posed(input)
    : input.containsKey('body')
    ? _body(input['body']! as String)
    : input.containsKey('keys')
    ? _curves(input)
    : _resolve(input);

Map<String, Object?> _resolve(Map<String, Object?> input) {
  final ids = (input['ids']! as List).cast<String>();
  return {
    'resolve': [for (final id in ids) Motions.resolve(id)],
    'known': [for (final id in ids) Motions.known(id)],
  };
}
