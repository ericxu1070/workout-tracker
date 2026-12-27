import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/accessories.dart';
import 'package:repsilon/form/bodyweight.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/gym.dart';
import 'package:repsilon/form/holds.dart';
import 'package:repsilon/form/lifts.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/one_sided.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/ui/muscle_map.dart';

import 'cases.dart';

double _angle(V a, V b) =>
    math.acos(clampD(a.unit().dot(b.unit()), -1.0, 1.0)) / deg;

double _bend(Poser p, int s) {
  final sh = p.shoulder(s);
  final el = p[Bone.forearm(s)].o;
  return _angle(el - sh, p[Bone.hand(s)].o - el);
}

/// The most and least the shoulders sit toward the left hand, across a rep,
/// with each arm's bend there.
({double left, double right, List<double> atLeft, List<double> atRight})
_overArms(String id) {
  final m = Motions.of(id);
  final p = Poser();
  var left = -1.0, right = 1.0;
  var atLeft = <double>[], atRight = <double>[];
  for (var i = 0; i <= 200; i++) {
    m.pose(p, i / 200);
    final mid = (p.hand(l).x + p.hand(r).x) / 2;
    final over = p.shouldersAt.x - mid;
    final bends = [_bend(p, l), _bend(p, r)];
    if (over > left) (left, atLeft) = (over, bends);
    if (over < right) (right, atRight) = (over, bends);
  }
  return (left: left, right: -right, atLeft: atLeft, atRight: atRight);
}

/// The most a move's worked muscles light any vertex out past [x] metres on
/// the figure's left and on its right, at rest.
(double, double) _lit(String id, [double x = 0.15]) {
  final shares = Worked.of(id)!.figure;
  final rest = Figure.mesh.pos;
  var left = 0.0, right = 0.0;
  for (var i = 0; i < shares.length; i++) {
    final at = rest[i * 3];
    if (at > x) left = math.max(left, shares[i]);
    if (at < -x) right = math.max(right, shares[i]);
  }
  return (left, right);
}

void main() {
  setUpAll(loadBodies);

  test('the front squat holds the bar in a front rack', () {
    final m = Motions.of('front_squat');
    final p = Poser();
    for (final d in const [0.0, 0.5, 1.0]) {
      m.pose(p, d);
      expect(p.strain, lessThan(1e-6), reason: 'd $d');
      final c = p[Bone.chest];
      for (final s in sides) {
        final sh = p.shoulder(s);
        final up = (p[Bone.forearm(s)].o - sh).unit();
        expect(math.asin(up.y).abs() / deg, lessThan(25.0), reason: 'd $d');
        expect((p[Bone.forearm(s)].o - sh).dot(c.z), greaterThan(0.2));
        expect((p.hand(s) - sh).len, lessThan(0.16), reason: 'd $d');
      }
    }
  });

  for (final id in ['archer_push_up', 'archer_pull_up']) {
    test('the $id goes clearly over each arm in turn, the other straight', () {
      final o = _overArms(id);
      expect(o.left, greaterThan(0.24));
      expect(o.right, greaterThan(0.24));
      expect(o.atLeft[1], lessThan(10.0));
      expect(o.atLeft[0], greaterThan(120.0));
      expect(o.atRight[0], lessThan(10.0));
      expect(o.atRight[1], greaterThan(120.0));
    });

    test('the $id moves smoothly through each switch of side and its loop', () {
      final m = Motions.of(id);
      final p = Poser();
      List<V> at(double d) {
        m.pose(p, d);
        return [p.shouldersAt, p.hand(l), p.hand(r)];
      }

      var was = at(0.0);
      for (var i = 1; i <= 400; i++) {
        final now = at(i / 400);
        for (var k = 0; k < 3; k++) {
          expect((now[k] - was[k]).len, lessThan(0.03), reason: 'd ${i / 400}');
        }
        was = now;
      }
      final first = at(0.0);
      for (var k = 0; k < 3; k++) {
        expect((was[k] - first[k]).len, lessThan(1e-6));
      }
    });
  }

  test('a move done one side at a time lights only the side it works', () {
    for (final id in ['dumbbell_row', 'cable_lateral_raise']) {
      expect(Worked.sideOf(id), l, reason: id);
      final (left, right) = _lit(id);
      expect(left, greaterThan(0.5), reason: id);
      expect(right, lessThan(0.02), reason: id);
    }
    for (final id in ['barbell_row', 'archer_pull_up', 'archer_push_up']) {
      expect(Worked.sideOf(id), 0, reason: id);
      final (left, right) = _lit(id);
      expect(right, closeTo(left, 1e-3), reason: id);
    }
  });

  test('the dumbbell row pulls with the left arm, the side it lights', () {
    final m = Motions.of('dumbbell_row');
    final p = Poser();
    m.pose(p, 0.0);
    final low = p.hand(l).y;
    final rest = p.hand(r);
    m.pose(p, 1.0);
    expect(p.hand(l).y - low, greaterThan(0.2));
    expect((p.hand(r) - rest).len, lessThan(1e-9));
  });

  test('the map draws each muscle as a left and a right region', () {
    for (final MapEntry(key: id, value: v) in bodyViews.entries) {
      final count = <(Muscle, int), int>{};
      for (final (i, (m, path)) in v.parts.indexed) {
        if (m == null) continue;
        count.update((m, v.sides[i]), (n) => n + 1, ifAbsent: () => 1);
        final x = path.getBounds().center.dx - v.box.center.dx;
        if (!Worked.midline.contains(m)) {
          expect(x.abs(), greaterThan(4.0), reason: '$id $m');
        }
      }
      for (final m in Muscle.values) {
        if (Worked.midline.contains(m)) continue;
        expect(count[(m, l)] ?? 0, count[(m, r)] ?? 0, reason: '$id $m');
      }
    }
  });

  test('a move posed one side at a time says which side it works', () {
    const both = {
      'archer_pull_up': 'goes over each arm in turn',
      'archer_push_up': 'goes over each arm in turn',
      'lunge': 'works the front and the back leg',
      'chest_fly': 'only its stance is staggered',
      'cable_overhead_tricep_extension': 'only its stance is staggered',
      'cable_rear_delt_fly': 'crosses one arm over the other',
      'farmers_carry': 'walks, one foot ahead of the other',
      'mountain_climber': 'drives each knee in turn',
      'cossack_squat': 'squats over each leg in turn',
      'reverse_lunge': 'steps back with each leg in turn',
      'bicycle_crunch': 'brings each knee in in turn',
      'dead_bug': 'reaches with each arm and leg in turn',
      'bird_dog': 'reaches with each arm and leg in turn',
      'russian_twist': 'turns to each side in turn',
    };
    V mirrored(V v) => V(-v.x, v.y, v.z);
    final p = Poser();
    final lopsided = <String>{};
    for (final defs in [lifts, accessories, gym, bodyweight, holds, oneSided]) {
      for (final id in defs.keys) {
        final m = Motions.of(id);
        if (m.side != 0 || Worked.of(id) == null) continue;
        for (final d in const [0.0, 0.41, 0.77, 1.0]) {
          m.pose(p, d);
          for (final (a, b) in const [
            (Bone.handL, Bone.handR),
            (Bone.forearmL, Bone.forearmR),
            (Bone.footL, Bone.footR),
            (Bone.shinL, Bone.shinR),
          ]) {
            if ((p[a].o - mirrored(p[b].o)).len > 0.04) lopsided.add(id);
          }
        }
      }
    }
    expect(lopsided, both.keys.toSet());
  });
}
