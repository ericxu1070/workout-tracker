import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/components.dart' show Segmented;
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import '../stretch_ui/harness.dart' show FakeCoach;
import 'harness.dart';

Finder text(String s) => find.text(s, findRichText: true);

/// The app over [host], as `main` runs it.
Future<void> launch(WidgetTester tester, Host host) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Repsilon(
      model: host.model,
      coachOf: (_) => FakeCoach(),
      celebrations: Celebrations(prefs.CelebrationPrefs(MemoryStore())),
    ),
  );
  await settle(tester);
}

Palette paletteAt(WidgetTester tester, Type screen) =>
    RepsilonTheme.of(tester.element(find.byType(screen, skipOffstage: false)));

void main() {
  group('In the app', () {
    testWidgets("Home's gear opens Settings; Back returns Home", (
      tester,
    ) async {
      await launch(tester, Host());
      await tapLabel(tester, 'Settings');
      expect(text('Advanced'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(text('Advanced'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a theme change repaints the app and survives a restart', (
      tester,
    ) async {
      final store = MemoryStore();
      await launch(tester, Host(prefStore: store));
      expect(paletteAt(tester, HomeScreen), Palettes.fallback);
      await tapLabel(tester, 'Settings');
      await tapText(tester, 'Appearance');
      await tapText(tester, 'Light');
      await tapLabel(tester, 'Graphite');
      final light = lightLook;
      expect(text('Light · Graphite').hitTestable(), findsNothing);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(text('Light · Graphite'), findsOneWidget);
      expect(paletteAt(tester, HomeScreen), light);

      await tester.pumpWidget(const SizedBox());
      final again = Host(prefStore: store);
      expect(again.model.prefs.theme.mode, prefs.Mode.light);
      await launch(tester, again);
      expect(paletteAt(tester, HomeScreen), light);
    });

    testWidgets('the Past year view chosen survives a restart and writes '
        'nothing to the log', (tester) async {
      final store = MemoryStore();
      final host = Host(prefStore: store);
      await launch(tester, host);
      final year = find.descendant(
        of: find.byType(YearChart),
        matching: find.byType(Segmented),
      );
      expect(tester.widget<Segmented>(year).selected, 0);
      final cardio = find
          .descendant(of: year, matching: find.text('Cardio'))
          .first;
      await Scrollable.ensureVisible(tester.element(cardio), alignment: 0.5);
      await tester.pump();
      await tester.tap(cardio);
      await settle(tester);
      expect(tester.widget<Segmented>(year).selected, 2);
      expect(host.written(), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await launch(tester, Host(prefStore: store));
      final again = tester.widget<Segmented>(year);
      expect(again.options[again.selected], 'Cardio');
    });
  });
}
