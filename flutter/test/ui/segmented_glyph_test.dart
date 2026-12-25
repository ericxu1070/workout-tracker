import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';

import 'controls_test.dart' show host, size;

Widget _modes(double width, double scale) => host(
  SizedBox(
    width: width - 32,
    child: Segmented(
      const ['Light', 'Dark', 'System'],
      1,
      (_) {},
      glyphs: const [Glyph.sun, Glyph.moon, Glyph.contrast],
    ),
  ),
  scale: scale,
);

void main() {
  testWidgets('a segment shows its glyph beside its label where both fit, '
      'its glyph alone where they do not, and TalkBack reads the label '
      'either way, at 320 to 440 dp and 100% to 200% text', (tester) async {
    for (final scale in const [1.0, 1.2, 1.4, 1.6, 1.8, 2.0]) {
      for (var width = 320.0; width <= 440; width++) {
        await size(tester, width, 200);
        await tester.pumpWidget(_modes(width, scale));
        expect(tester.takeException(), isNull, reason: '$width dp, $scale');
        expect(find.byType(GlyphIcon), findsWidgets);
        for (final label in ['Light', 'Dark', 'System']) {
          expect(
            find.bySemanticsLabel(label),
            findsOneWidget,
            reason: '$label at $width dp, $scale',
          );
        }
      }
    }
    await size(tester, 360, 200);
    await tester.pumpWidget(_modes(360, 1));
    expect(find.text('System'), findsWidgets);
    await size(tester, 320, 200);
    await tester.pumpWidget(_modes(320, 2));
    expect(find.text('System'), findsNothing);
  });
}
