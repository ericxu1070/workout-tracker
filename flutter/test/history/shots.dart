import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import 'fixtures.dart';

/// Each golden's look: Dark+Blue and Light+Graphite, at 360 dp and at
/// 320 dp with 200% text.
final shots = [
  ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
  ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
  ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
  ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
];

/// A golden of [screen], grown to show all of it unless not [grow], after
/// [prepare], for
/// each of [shots], under goldens/[name]-SHOT.png.
void golden(
  String name,
  Widget Function() screen, {
  Future<void> Function(WidgetTester tester)? prepare,
  bool grow = true,
}) {
  for (final (shot, palette, width, scale) in shots) {
    testWidgets('$name $shot', (tester) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(screen(), palette: palette, width: width, scale: scale),
      );
      await tester.pumpAndSettle();
      if (grow) await whole(tester);
      await prepare?.call(tester);
      await tester.pumpAndSettle();
      if (grow) await whole(tester);
      await expectLater(
        find.byType(Live),
        matchesGoldenFile('goldens/$name-$shot.png'),
      );
    });
  }
}
