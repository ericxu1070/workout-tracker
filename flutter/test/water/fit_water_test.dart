import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/sweep.dart';
import 'fixtures.dart';
import 'recorder.dart';

void main() {
  testWidgets('the water tracker fits every width and text size', (
    tester,
  ) async {
    final log = Recorder(() => now, waterSeed);
    await sweep(
      tester,
      Live(
        log,
        (state) => WaterScreen(
          state: state,
          day: today,
          today: today,
          now: () => now,
          apply: log.apply,
          goalMl: 2600,
          onBack: () {},
        ),
      ),
    );
  });
}
