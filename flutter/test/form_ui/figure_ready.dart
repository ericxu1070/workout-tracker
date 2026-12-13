import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';

import '../form/cases.dart' show loadBodies;

/// Waits, in real time, until the body the figure wears is read and [id]'s
/// motion on it is solved in the background, then draws a frame.
Future<void> figureReady(WidgetTester tester, String id) async {
  await tester.runAsync(() async {
    await loadFigure();
    await Motions.solved(id);
  });
  await tester.pump();
}

/// Reads every body and solves [ids] on them here, so a figure of any of
/// them draws in its first frame.
void solvedHere(Iterable<String> ids) {
  loadBodies();
  for (final id in ids) {
    Motions.of(id).solve();
  }
}
