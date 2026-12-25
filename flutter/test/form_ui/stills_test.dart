import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../stretch_ui/harness.dart' show app;
import 'figure_ready.dart';

const ids = ['squat', 'bench', 'deadlift', 'ohp'];

/// A column of [ids] as kept stills, each [size] dp square.
Widget column(double size, {Palette? palette}) => app(
  Column(
    children: [
      for (final id in ids)
        SizedBox.square(
          dimension: size,
          child: FormView(id, still: 1, keep: true),
        ),
    ],
  ),
  palette: palette,
);

/// How many stills each of [frames] frames drew, the first being [first].
Future<List<int>> perFrame(
  WidgetTester tester,
  Future<void> Function() first, {
  int frames = 6,
}) async {
  final out = <int>[];
  for (var i = 0; i < frames; i++) {
    final was = Stills.drawn;
    await (i == 0 ? first() : tester.pump());
    out.add(Stills.drawn - was);
  }
  return out;
}

Future<void> solve(WidgetTester tester) => tester.runAsync(() async {
  await loadFigure();
  for (final id in ids) {
    await Motions.solved(id);
  }
});

void main() {
  solvedApart();
  tearDown(() => Figure.shape = 'male');

  testWidgets('a list of stills draws one a frame, after the frame that '
      'asks, and none when it shows again', (tester) async {
    await solve(tester);
    expect(await perFrame(tester, () => tester.pumpWidget(column(50))), [
      1,
      1,
      1,
      1,
      0,
      0,
    ]);
    await tester.pumpWidget(const SizedBox());
    expect(await perFrame(tester, () => tester.pumpWidget(column(50))), [
      0,
      0,
      0,
      0,
      0,
      0,
    ]);
  });

  testWidgets('a new palette or body draws each still again, one a frame', (
    tester,
  ) async {
    await solve(tester);
    await tester.pumpWidget(column(52));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(
      await perFrame(
        tester,
        () => tester.pumpWidget(
          column(52, palette: Palettes.of(false, darkTint)),
        ),
      ),
      [1, 1, 1, 1, 0, 0],
    );
    await tester.runAsync(() => loadFigure('female'));
    Figure.shape = 'female';
    await solve(tester);
    expect(
      await perFrame(
        tester,
        () => tester.pumpWidget(
          column(52, palette: Palettes.of(false, darkTint)),
        ),
      ),
      [1, 1, 1, 1, 0, 0],
    );
  });

  test('a view shows its last still until a new one is drawn', () {
    ui.Image image() {
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawPaint(ui.Paint());
      final picture = rec.endRecording();
      final made = picture.toImageSync(4, 4);
      picture.dispose();
      return made;
    }

    final shown = Shown();
    final (a, b) = (image(), image());
    expect(shown.show(null), isNull);
    expect(shown.show(a)!.isCloneOf(a), isTrue);
    a.dispose();
    expect(shown.show(null)!.isCloneOf(b), isFalse);
    expect(shown.show(null)!.width, 4);
    expect(shown.show(b)!.isCloneOf(b), isTrue);
    shown.dispose();
    expect(shown.show(null), isNull);
    b.dispose();
  });
}
