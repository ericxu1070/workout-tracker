import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/ui/theme.dart';

import '../form/cases.dart' show loadBodies;

void main() {
  test('one frame of a figure records in under 8 ms', () {
    loadBodies();
    final tones = Tones(Palettes.darkBlue);
    final ms = <double>[];
    for (final (id, Focus? focus) in [
      ('squat', Worked.of('squat')),
      ('bench', Worked.of('bench')),
      ('hamstrings_standing_fold', stretchFocus['hamstrings_standing_fold']),
    ]) {
      final motion = Motions.of(id);
      final scene = Scene();
      void frame(int k) {
        final rec = ui.PictureRecorder();
        scene.draw(
          ui.Canvas(rec),
          960,
          630,
          motion,
          k / 59,
          0.5,
          35 + k * 3.0,
          15,
          tones,
          focus,
          3.9,
        );
        rec.endRecording().dispose();
      }

      for (var k = 0; k < 60; k++) {
        frame(k);
      }
      for (var k = 0; k < 60; k++) {
        final sw = Stopwatch()..start();
        frame(k);
        ms.add(sw.elapsedMicroseconds / 1000);
      }
    }
    ms.sort();
    final median = ms[ms.length ~/ 2];
    debugPrint('figure frame: median $median ms, worst ${ms.last} ms');
    expect(median, lessThan(8));
  }, skip: Platform.environment['CI'] == null ? 'timed on CI only' : null);
}
