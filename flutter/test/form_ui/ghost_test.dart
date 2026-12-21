import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/ui/theme.dart' show Palettes;

import '../form/cases.dart' show loadBodies;

Scene drawn(String id, double d, double yaw) {
  final scene = Scene();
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
    Tones(Palettes.darkBlue),
    Worked.of(id),
    3.0,
  );
  rec.endRecording().dispose();
  return scene;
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
}
