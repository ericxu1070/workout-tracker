import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/lifting.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show scrollOf, weighed;

const statusBar = 24.0;

/// The app's color at [at], in dp.
Future<Color> pixel(WidgetTester tester, Offset at) async {
  final image = await captureImage(find.byType(Repsilon).evaluate().single);
  final dpr = tester.view.devicePixelRatio;
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final i = ((at.dy * dpr).round() * image.width + (at.dx * dpr).round()) * 4;
  image.dispose();
  return Color.fromARGB(
    bytes.getUint8(i + 3),
    bytes.getUint8(i),
    bytes.getUint8(i + 1),
    bytes.getUint8(i + 2),
  );
}

/// Scrolls [screen]'s first card 50 dp past the top of the screen, so it
/// lies under the status bar, and checks the status bar shows the page
/// color over it.
Future<void> cardUnderClock(WidgetTester tester, Type screen) async {
  final card = find.descendant(
    of: find.byType(screen),
    matching: find.byType(Group),
  );
  final scroll = tester.state<ScrollableState>(scrollOf(screen));
  final top = tester.getRect(card.first).top;
  scroll.position.jumpTo(scroll.position.pixels + top + 50);
  await tester.pump();
  expect(tester.getRect(card.first).top, -50);
  final p = RepsilonTheme.of(tester.element(card.first));
  final x = tester.getRect(card.first).center.dx;
  expect(await pixel(tester, Offset(x, statusBar / 2)), p.bg);
  expect(await pixel(tester, Offset(x, statusBar + Space.lg + 4)), isNot(p.bg));
}

void main() {
  testWidgets('R2: rows scroll under the clock on Home and the workout page '
      'into the page color, fading out below it', (tester) async {
    tester.view.padding = const FakeViewPadding(top: statusBar * 2);
    addTearDown(tester.view.resetPadding);
    await launch(tester, weighed());
    await cardUnderClock(tester, HomeScreen);
    await tapText(tester, 'Start workout');
    expect(find.byType(LiftingScreen), findsOneWidget);
    await cardUnderClock(tester, LiftingScreen);
  });
}
