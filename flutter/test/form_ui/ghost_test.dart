import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/body.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/fit.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';

import '../form/cases.dart' show loadBodies;
import '../looks.dart';

Scene drawn(String id, double d, double yaw) {
  final scene = Scene();
  _draw(scene, id, d, yaw);
  return scene;
}

void _draw(Scene scene, String id, double d, double yaw) =>
    _picture(scene, Motions.of(id), Worked.of(id), d, yaw).dispose();

ui.Picture _picture(Scene scene, Motion m, Focus? focus, double d, double yaw) {
  final rec = ui.PictureRecorder();
  scene.draw(
    ui.Canvas(rec),
    480,
    480,
    m,
    d,
    0.0,
    yaw,
    defaultPitch,
    Tones(lightLook),
    focus,
    3.0,
  );
  return rec.endRecording();
}

/// How red [picture], which [scene] just drew, is at a point in the room.
Future<int Function(V)> _pixels(
  WidgetTester t,
  Scene scene,
  ui.Picture picture,
) async {
  final data = await t.runAsync(
    () async => (await picture.toImage(480, 480)).toByteData(),
  );
  return (p) {
    scene.pr.project(p.x, p.y, p.z);
    final x = scene.pr.sx.round(), y = scene.pr.sy.round();
    return data!.getUint8((y * 480 + x) * 4);
  };
}

void main() {
  setUpAll(loadBodies);

  test('the leg press foot plate fades where it hides the calves from '
      'behind it', () {
    final scene = drawn('leg_press_calf_raise', 1.0, 0);
    final gear = scene.pose.gear;
    var plate = 0;
    for (var k = 1; k < gear.length; k++) {
      if (gear[k].sx * gear[k].sy > gear[plate].sx * gear[plate].sy) {
        plate = k;
      }
    }
    expect(scene.seeThrough(plate), isTrue);
  });

  for (final id in [
    'assisted_push_up',
    'bench',
    'calf_raise',
    'rope_pushdown',
    'chest_fly',
    'hack_squat',
    'incline_push_up',
    'lat_pulldown',
    'pull_up',
    't_bar_row',
    'upper_back_foam_roll',
  ]) {
    test('the same gear of $id fades on every body', () {
      addTearDown(() => Figure.shape = Figure.bodies.first);
      for (final d in [0.0, 0.5, 1.0]) {
        final faded = {
          for (final body in Figure.bodies) body: _faded(id, body, d),
        };
        for (final body in Figure.bodies) {
          expect(faded[body], faded[Figure.bodies.first], reason: '$body $d');
        }
      }
    });
  }

  test('the machine row lever fades where it crosses the face', () {
    addTearDown(() => Figure.shape = Figure.bodies.first);
    for (final body in Figure.bodies) {
      Figure.shape = body;
      Motions.of('machine_row').solve();
      final scene = drawn('machine_row', 1, defaultYaw);
      expect(scene.seeThrough(5), isTrue, reason: body);
    }
  });

  for (final (id, from, to) in [
    ('seated_leg_curl', 8.3, 9.4),
    ('hack_squat', 12.6, 13.6),
    ('ring_dip', 4.5, 5.5),
  ]) {
    test('the gear of $id does not blink while the camera turns', () {
      final m = Motions.of(id)..solve();
      final scene = Scene();
      final last = <int, (bool, double)>{};
      for (var t = from; t < to; t += 1 / 30) {
        _draw(scene, id, m.tempo.at(t), (m.yaw ?? defaultYaw) + 12 * t);
        for (var k = 0; k < scene.pose.gear.length; k++) {
          final now = scene.seeThrough(k);
          final (was, since) = last[k] ?? (now, -1.0);
          if (now != was) expect(t - since, greaterThan(0.5), reason: '$k $t');
          last[k] = (now, now == was ? since : t);
        }
      }
    });
  }

  test('the wall of a handstand turns solid again on every body', () {
    addTearDown(() => Figure.shape = Figure.bodies.first);
    for (final body in Figure.bodies) {
      Figure.shape = body;
      final m = Motions.of('wall_handstand_hold')..solve();
      final scene = Scene();
      final seen = <bool>[];
      for (var t = 0.0; t < 15; t += 1 / 30) {
        _draw(
          scene,
          'wall_handstand_hold',
          m.tempo.at(t),
          (m.yaw ?? defaultYaw) + 12 * t,
        );
        seen.add(scene.seeThrough(0));
      }
      expect(seen.first, isTrue, reason: body);
      expect(seen.last, isFalse, reason: body);
    }
  });

  testWidgets('a wall made of lengths shows no line where they meet', (
    t,
  ) async {
    final m = Motion(const Tempo(1, 1, 1, 1), (p, d) {
      p.trunk(const V(0, 0.9, 0), const V(0, 1.4, 0));
      for (final s in sides) {
        p.leg(s, raise: 0, plane: 0);
      }
      p.block(Frame.world.moved(const V(0.9, 1.1, 0)), 1.0, 2.2, 0.1);
    });
    final scene = Scene();
    for (final yaw in [-50.0, -30.0, 0.0, 30.0, 50.0]) {
      final at = await _pixels(t, scene, _picture(scene, m, null, 0, yaw));
      final wall = at(const V(0.8, 1.05, 0.05));
      for (var y = 0.3; y < 1.25; y += 0.004) {
        for (final x in [0.6, 0.7, 0.8]) {
          expect(at(V(x, y, 0.05)), closeTo(wall, 3), reason: '$yaw $x $y');
        }
      }
    }
  });

  for (final id in [
    'hamstrings_legs_up_wall',
    'wall_handstand_hold',
    'wall_handstand_push_up',
  ]) {
    testWidgets('the wall of $id cuts no limb', (t) async {
      final scene = Scene();
      final m = Motions.of(id);
      for (var yaw = 0.0; yaw < 360; yaw += 20) {
        final at = await _pixels(t, scene, _picture(scene, m, null, 0.5, yaw));
        final wall = scene.pose.gear.last.frame.o;
        final z = (scene.pose[Bone.pelvis].o.z - wall.z).sign;
        if (math.cos(yaw * deg) * z < 0.5) continue;
        final plain = at(wall + V(0.45, 0.1, z * 0.05));
        for (final b in [Bone.shinL, Bone.shinR]) {
          var cut = 0;
          for (var y = 0.02; y < 0.4; y += 0.02) {
            final here = at(scene.pose[b].at(0, y, 0));
            if ((here - plain).abs() < 12) cut++;
          }
          expect(cut, lessThan(2), reason: '$yaw $b');
        }
      }
    });
  }

  testWidgets('the hack squat plate covers no foot', (t) async {
    addTearDown(() => Figure.shape = Figure.bodies.first);
    final scene = Scene(), m = Motions.of('hack_squat');
    for (final body in Figure.bodies) {
      Figure.shape = body;
      final n = Figure.mesh.verts;
      final pos = Float32List(n * 3), norm = Float32List(n * 3);
      var most = 0;
      for (var yaw = 0.0; yaw < 360; yaw += 30) {
        final at = await _pixels(t, scene, _picture(scene, m, null, 0.5, yaw));
        Figure.pose(scene.pose, pos, norm: norm);
        final plate = at(const V(0, 0.06, 0.5));
        var covered = 0;
        for (var v = 0; v < n; v++) {
          final q = V(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
          final up = V(norm[v * 3], norm[v * 3 + 1], norm[v * 3 + 2]).unit().y;
          if (up < 0.5 || q.y < 0.07 || q.y > 0.14) continue;
          if ((at(q) - plate).abs() < 4) covered++;
        }
        most = math.max(most, covered);
      }
      expect(most, lessThan(15), reason: body);
    }
  });

  testWidgets('a see-through wall veils the whole back', (t) async {
    final scene = Scene(), m = Motions.of('wall_sit');
    final picture = _picture(scene, m, null, 0.5, 150);
    final at = await _pixels(t, scene, picture);
    expect(scene.seeThrough(0), isTrue);
    final chest = scene.pose[Bone.chest];
    for (var y = 0.0; y < 0.26; y += 0.02) {
      for (final x in [-0.12, -0.06, 0.06, 0.12]) {
        expect(at(chest.at(x, y, 0)), lessThan(200), reason: '$x $y');
      }
    }
  });

  test('a still does not depend on the one drawn before it', () {
    final m = Motions.of('hack_squat')..solve();
    List<bool> at(Scene scene, double t) {
      _draw(scene, 'hack_squat', m.tempo.at(t), (m.yaw ?? defaultYaw) + 12 * t);
      return [
        for (var k = 0; k < scene.pose.gear.length; k++) scene.seeThrough(k),
      ];
    }

    final scene = Scene(still: true);
    for (var t = 0.0; t < 15; t += 0.5) {
      expect(at(scene, t), at(Scene(), t), reason: '$t');
    }
  });

  test('a cable, a band, a ring or a rope never fades', () {
    for (final id in [
      'assisted_pull_up',
      'cable_curl',
      'chest_fly',
      'ring_dip',
      'rope_pushdown',
    ]) {
      final scene = drawn(id, 1, Motions.of(id).yaw ?? defaultYaw);
      for (final (k, g) in scene.pose.gear.indexed) {
        if (identical(g.mesh, Body.rod) && g.sx <= 0.012) {
          expect(scene.seeThrough(k), isFalse, reason: '$id $k');
        }
      }
    }
  });
}

/// Whether each item of gear is see-through when [id] is drawn on [body].
List<bool> _faded(String id, String body, double d) {
  Figure.shape = body;
  Motions.of(id).solve();
  final scene = drawn(id, d, Motions.of(id).yaw ?? defaultYaw);
  return [
    for (final (k, g) in scene.pose.gear.indexed)
      if (g.piece == 0) scene.seeThrough(k),
  ];
}
