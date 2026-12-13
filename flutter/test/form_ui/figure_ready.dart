import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/form_ui/stills.dart';

/// Waits, in real time, until the body the figure wears is read and [id]'s
/// motion on it is solved in the background, then draws a frame, and the
/// next for a kept still drawn after it ([Stills]).
Future<void> figureReady(WidgetTester tester, String id) async {
  await tester.runAsync(() async {
    await loadFigure();
    await Motions.solved(id);
  });
  await tester.pump();
  await tester.pump();
}

/// Reads the default body from its file and has every figure solve its move
/// in its first frame, so a test draws the same frames every run.
void figuresHere() {
  Figure.load(
    Figure.shape,
    ByteData.sublistView(
      File('assets/form/figure-${Figure.shape}.bin').readAsBytesSync(),
    ),
  );
  Motions.apart = false;
}

/// Lets figures solve their moves in the background, as the app does, for
/// this test file.
void solvedApart() {
  setUp(() => Motions.apart = true);
  tearDown(() => Motions.apart = false);
}
