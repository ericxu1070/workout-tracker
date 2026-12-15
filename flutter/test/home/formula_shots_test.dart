import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' as stretch;
import 'harness.dart';

final _dir = Platform.environment['PR_SHOTS'];

Future<void> _shot(WidgetTester tester, Finder of, String name) async {
  final image = await captureImage(tester.element(of));
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

void main() {
  final skip = _dir == null;
  for (final (name, palette, width, scale) in [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ]) {
    for (final view in [MuscleView.sets, MuscleView.recovery]) {
      testWidgets('muscles ${view.name} $name', skip: skip, (tester) async {
        await pumpWhole(
          tester,
          home(demo, view: view, palette: palette, width: width, scale: scale),
          width,
        );
        await _shot(
          tester,
          find.byType(MusclesCard),
          'muscles-${view.name}-$name',
        );
      });
    }

    testWidgets('routine $name', skip: skip, (tester) async {
      stretch.surface(tester, width, 2400);
      await tester.pumpWidget(
        stretch.app(
          StretchRoutineScreen(
            routine: StretchRoutines.athleticsStatic(),
            onBack: () {},
            onStart: () {},
            onDuplicate: () {},
            onEdit: (_) {},
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await _shot(tester, find.byType(StretchRoutineScreen), 'routine-$name');
    });
  }
}
