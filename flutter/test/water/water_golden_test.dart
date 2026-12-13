import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'recorder.dart';

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    testWidgets('water $name', (tester) async {
      surface(tester, width, 1100);
      final log = Recorder(() => now, waterSeed);
      await tester.pumpWidget(
        app(
          WaterScreen(
            state: log.state,
            day: today,
            today: today,
            now: () => now,
            apply: log.apply,
            goalMl: 2600,
            onBack: () {},
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(WaterScreen),
        matchesGoldenFile('goldens/water-$name.png'),
      );
    });
  }
}
