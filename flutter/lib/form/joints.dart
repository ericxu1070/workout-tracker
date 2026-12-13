import 'dart:math' as math;

import 'rig.dart';

double _deg(double r) => r / deg;

double _between(V a, V b) => _deg(math.acos(clampD(a.dot(b), -1.0, 1.0)));

double _twist(V py, V pz, Frame child) {
  final k = py.cross(child.y);
  final z = k.len < 1e-9 ? pz : pz.turn(k.unit(), _between(py, child.y));
  return _deg(math.atan2(z.cross(child.z).dot(child.y), z.dot(child.z)));
}

double _asin(double x) => _deg(math.asin(clampD(x, -1.0, 1.0)));

/// Each joint's range in degrees, as [Angles.angles] measures it.
const range = {
  'neck bend': (0.0, 70.0),
  'neck turn': (-85.0, 85.0),
  'spine bend': (0.0, 95.0),
  'spine turn': (-60.0, 60.0),
  'elbow': (-5.0, 155.0),
  'forearm': (-15.0, 195.0),
  'wrist': (-80.0, 95.0),
  'wrist side': (-35.0, 35.0),
  'arm behind': (-90.0, 70.0),
  'arm across': (-90.0, 75.0),
  'arm turn': (-180.0, 180.0),
  'knee': (-5.0, 160.0),
  'hip raise': (0.0, 140.0),
  'hip behind': (-90.0, 35.0),
  'hip across': (-90.0, 35.0),
  'hip turn': (-180.0, 180.0),
  'ankle': (-75.0, 48.0),
  'ankle side': (-40.0, 40.0),
  'toes': (-45.0, 95.0),
};

extension Angles on Poser {
  /// Each joint's angles in degrees, by name, sides " L" and " R".
  Map<String, double> angles() {
    final out = <String, double>{};
    final chest = this[Bone.chest];
    final pelvis = this[Bone.pelvis];
    final head = this[Bone.head];
    out['neck bend'] = _between(chest.y, head.y);
    out['neck turn'] = _twist(chest.y, chest.z, head);
    out['spine bend'] = _between(pelvis.y, chest.y);
    out['spine turn'] = _twist(pelvis.y, pelvis.z, chest);
    for (final s in sides) {
      final n = s == l ? ' L' : ' R';
      final a = this[Bone.arm(s)];
      final f = this[Bone.forearm(s)];
      final h = this[Bone.hand(s)];
      out['elbow$n'] = _deg(math.atan2(f.y.dot(a.z), f.y.dot(a.y)));
      final zc = a.x.cross(f.y).unit(a.z);
      final fore = s * _deg(math.atan2(zc.cross(f.z).dot(f.y), zc.dot(f.z)));
      out['forearm$n'] = fore <= -90 ? fore + 360 : fore;
      out['wrist$n'] = _deg(math.atan2(-h.y.dot(f.z), h.y.dot(f.y)));
      out['wrist side$n'] = _asin(h.y.dot(f.x));
      final dir = a.y;
      out['arm behind$n'] = _asin(-dir.dot(chest.z));
      out['arm across$n'] = _asin(-s * dir.dot(chest.x));
      out['arm turn$n'] = s * _twist(-chest.y, chest.z, a);
      final t = this[Bone.thigh(s)];
      final sh = this[Bone.shin(s)];
      final ft = this[Bone.foot(s)];
      final toes = this[Bone.toes(s)];
      out['knee$n'] = _deg(math.atan2(-sh.y.dot(t.z), sh.y.dot(t.y)));
      out['hip raise$n'] = _between(-pelvis.y, t.y);
      out['hip behind$n'] = _asin(-t.y.dot(pelvis.z));
      out['hip across$n'] = _asin(-s * t.y.dot(pelvis.x));
      out['hip turn$n'] = s * _twist(-pelvis.y, pelvis.z, t);
      out['ankle$n'] = _deg(math.atan2(-ft.y.dot(sh.y), ft.y.dot(sh.z)));
      out['ankle side$n'] = _asin(ft.y.dot(sh.x));
      out['toes$n'] = _deg(math.atan2(toes.y.dot(ft.z), toes.y.dot(ft.y)));
    }
    return out;
  }
}
