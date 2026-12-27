import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/ui/theme.dart' hide Motion;

import '../stretch_ui/harness.dart' show app;
import 'figure_ready.dart';

/// Squats side by side, each [size] dp square, on [palette].
Widget squats(Palette palette, {int count = 1, double size = 96}) => app(
  Row(
    children: [
      for (var i = 0; i < count; i++)
        SizedBox.square(
          dimension: size,
          child: FormView(
            'squat',
            still: 1,
            keep: true,
            focus: () => Worked.of('squat'),
          ),
        ),
    ],
  ),
  palette: palette,
);

/// Draws a frame, and the next for a kept still.
Future<void> frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Lets the engine finish the sheets it was asked for: [count] of them.
Future<void> painted(int count) async {
  while (Tones.painted.value < count) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// How much accent there is in a lateral raise drawn with [look]: how far from grey
/// its pixels are, added up.
Future<int> lit(Palette look, Motion raise) async {
  final rec = ui.PictureRecorder();
  Scene().draw(
    ui.Canvas(rec),
    240,
    240,
    raise,
    1,
    0,
    35,
    15,
    Tones(look),
    Worked.of('lateral_raise'),
    1,
  );
  final image = await rec.endRecording().toImage(240, 240);
  final rgba = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  var n = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    final c = [rgba[i], rgba[i + 1], rgba[i + 2]]..sort();
    if (rgba[i + 3] > 200 && c.last - c.first > 30) n += c.last - c.first;
  }
  return n;
}

void main() {
  solvedApart();

  test('a raise lights before its sheet is painted as much as after', () async {
    await loadFigure();
    final raise = await Motions.solved('lateral_raise');
    final was = Tones.painted.value;
    final look = Palettes.of(true, Tint.values[0]);
    final before = lit(look, raise);
    expect(Tones(look).muscles, isNull);
    await painted(was + 1);
    final after = await lit(look, raise);
    expect(after, greaterThan(10000));
    expect(await before / after, inInclusiveRange(0.9, 1.1));
  });

  testWidgets('two kept figures share one sheet, are drawn once it is '
      'painted and not before, and keep it when their page opens again', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await loadFigure();
      await Motions.solved('squat');
    });
    final was = Tones.painted.value;
    final look = Palettes.of(true, Tint.values[1]);
    final drawn = Stills.drawn;
    await tester.pumpWidget(squats(look, count: 2));
    await frames(tester);
    expect(Stills.drawn, drawn);
    await tester.runAsync(() => painted(was + 1));
    await frames(tester);
    final sheet = Tones(look).muscles;
    expect(sheet, isNotNull);
    expect(Stills.drawn, drawn + 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(squats(look));
    await frames(tester);
    expect(Tones(look).muscles, same(sheet));
    expect(Tones.painted.value, was + 1);
    expect(Stills.drawn, drawn + 1);
  });

  testWidgets('a theme that changes, and a page that goes, while a sheet is '
      'being painted leave each palette with one', (tester) async {
    await tester.runAsync(() async {
      await loadFigure();
      await Motions.solved('squat');
    });
    final was = Tones.painted.value;
    final looks = [
      for (final dark in [true, false]) Palettes.of(dark, Tint.values[2]),
    ];
    for (final look in [...looks, ...looks]) {
      await tester.pumpWidget(squats(look));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => painted(was + 2));
    await tester.pump();
    expect(looks.map((p) => Tones(p).muscles), everyElement(isNotNull));
    expect(Tones.painted.value, was + 2);
  });

  testWidgets('a stretch asks for no sheet', (tester) async {
    final was = Tones.painted.value;
    await tester.pumpWidget(
      app(
        FormView(
          'hips_pigeon',
          still: 1,
          focus: () => stretchFocus['hips_pigeon'],
        ),
        palette: Palettes.of(false, Tint.values[0]),
      ),
    );
    await figureReady(tester, 'hips_pigeon');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(Tones.painted.value, was);
  });
}
