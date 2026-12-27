import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/body.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';

import '../form/cases.dart' show loadBodies;
import '../looks.dart';

Scene drawn(String id, double d, double yaw) {
  final scene = Scene();
  _draw(scene, id, d, yaw);
  return scene;
}

void _draw(Scene scene, String id, double d, double yaw) {
  final rec = ui.PictureRecorder();
  scene.draw(
    ui.Canvas(rec),
    480,
    480,
    Motions.of(id),
    d,
    0.0,
    yaw,
    defaultPitch,
    Tones(darkLook),
    Worked.of(id),
    3.0,
  );
  rec.endRecording().dispose();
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
