import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/gallery.dart';
import 'package:repsilon/ui/theme.dart';

void main() {
  final shots = [
    ('dark-blue-360', Palettes.of(true, Tint.blue), 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.of(true, Tint.blue), 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    testWidgets('gallery $name', (tester) async {
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      tester.view
        ..devicePixelRatio = 2
        ..physicalSize = Size(width * 2, 6000 * 2);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        GalleryApp(palette: palette, width: width, textScale: scale),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(Gallery),
        matchesGoldenFile('goldens/gallery-$name.png'),
      );
    });
  }
}
