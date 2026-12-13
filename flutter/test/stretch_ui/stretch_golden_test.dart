import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/player_screen.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

/// Grows the surface to the page's whole height, so every row is on screen.
Future<void> whole(WidgetTester tester, double width) async {
  final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
  while (scroll.position.maxScrollExtent > 0) {
    tester.view.physicalSize = Size(
      width * 2,
      tester.view.physicalSize.height + scroll.position.maxScrollExtent * 2,
    );
    await tester.pump();
  }
}

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    testWidgets('stretching $name', (tester) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(
          StretchScreen(
            state: state,
            today: today,
            defaultId: StretchRoutines.idAfterWorkout,
            onStart: (_) {},
            onOpen: (_) {},
            onNewRoutine: (_) {},
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(StretchScreen),
        matchesGoldenFile('goldens/stretching-$name.png'),
      );
    });

    testWidgets('player $name', (tester) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(
          StretchPlayerScreen(
            routine: StretchRoutines.athleticsDynamic(),
            coach: FakeCoach(),
            now: () => now,
            onBack: () {},
            onFinish: (_) {},
            onLeave: (_) {},
          ),
          palette: palette,
          width: width,
          scale: scale,
        ),
      );
      await tester.pump();
      await run(tester, 10600);
      await whole(tester, width);
      await expectLater(
        find.byType(StretchPlayerScreen),
        matchesGoldenFile('goldens/player-$name.png'),
      );
    });
  }
}
