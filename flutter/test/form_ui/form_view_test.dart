import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/ui/theme.dart';

import 'figure_ready.dart';

Widget host(Widget child, {bool still = false}) => WidgetsApp(
  color: const Color(0xFF000000),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: RepsilonTheme(palette: Palettes.darkBlue, child: child),
  ),
);

void main() {
  setUpAll(() => solvedHere(['squat']));

  testWidgets('a vertical drag on the figure tilts it and leaves the list '
      'where it was', (tester) async {
    final orbit = Orbit();
    final list = ScrollController();
    addTearDown(list.dispose);
    await tester.pumpWidget(
      host(
        ListView(
          controller: list,
          children: [
            SizedBox(height: 300, child: FormView('squat', orbit: orbit)),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.drag(find.byType(FormView), const Offset(0, 60));
    await tester.pump();
    expect(orbit.pitch, greaterThan(defaultPitch + 20));
    expect(list.offset, 0);
    expect(orbit.held, isFalse);
    await tester.pump(const Duration(milliseconds: 400));
  });

  for (final mirror in [false, true]) {
    testWidgets('a drag right turns the ${mirror ? 'mirrored ' : ''}figure '
        'under the finger, and a double tap sets it back', (tester) async {
      final orbit = Orbit();
      await tester.pumpWidget(
        host(FormView('squat', orbit: orbit, mirror: mirror), still: true),
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.drag(find.byType(FormView), const Offset(50, 0));
      await tester.pump();
      expect(
        orbit.yaw,
        mirror ? greaterThan(defaultYaw) : lessThan(defaultYaw),
      );

      final at = tester.getCenter(find.byType(FormView));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 400));
      expect((orbit.yaw, orbit.pitch), (defaultYaw, defaultPitch));
    });
  }

  testWidgets('a playing figure circles while no finger holds it', (
    tester,
  ) async {
    final orbit = Orbit();
    await tester.pumpWidget(host(FormView('squat', orbit: orbit)));
    await tester.pump(const Duration(seconds: 1));
    expect(orbit.yaw, closeTo(defaultYaw + 12, 1e-9));
  });
}
