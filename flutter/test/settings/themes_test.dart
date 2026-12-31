import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/carryover.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/theme.dart';

void main() {
  const moved = {
    null: Tint.iris,
    'Iris': Tint.iris,
    'Graphite': Tint.graphite,
    'Pine': Tint.pine,
    'Blue': Tint.iris,
    'Purple': Tint.iris,
    'Pink': Tint.iris,
    'Orange': Tint.pine,
    'Green': Tint.pine,
    'Teal': Tint.pine,
    'Chalk': Tint.iris,
  };

  test('a saved theme that is gone moves, and the mode stays', () async {
    for (final mode in Mode.values) {
      for (final MapEntry(key: saved, value: tint) in moved.entries) {
        final store = MemoryStore();
        await store.put('mode', mode.id);
        await store.put('tint', saved);
        expect(Prefs(store).theme, Appearance(mode, tint), reason: '$saved');
      }
    }
  });

  test('Azure is still saved as Graphite, the only name an older version '
      'knows', () async {
    final store = MemoryStore();
    Prefs(store).theme = Appearance(Mode.dark, Tint.graphite);
    expect(store['tint'], 'Graphite');
    expect(Tint.graphite.label, 'Azure');
  });

  test('the Laptop accent lands as the hue it had would have moved', () {
    expect(nearestTint(0x71AAFF), Tint.iris);
    expect(nearestTint(0xC678DD), Tint.iris);
    expect(nearestTint(0xFF6FA8), Tint.iris);
    expect(nearestTint(0xE5974A), Tint.pine);
    expect(nearestTint(0x50C878), Tint.pine);
    expect(nearestTint(0x2FBFC4), Tint.pine);
    expect(nearestTint(0x808080), Tint.graphite);
  });

  test('every two swatches are told apart, in both modes', () {
    for (final dark in [true, false]) {
      final dots = [for (final t in Tint.values) Palettes.of(dark, t).accent];
      for (var i = 0; i < dots.length; i++) {
        for (var j = i + 1; j < dots.length; j++) {
          final d = oklabDistance(dots[i], dots[j]);
          debugPrint(
            'dark $dark ${Tint.values[i].label}/'
            '${Tint.values[j].label} ${d.toStringAsFixed(3)}',
          );
          expect(d, greaterThanOrEqualTo(0.1));
        }
      }
    }
  });

  testWidgets('three named swatches share a row at every width', (t) async {
    for (var width = 320.0; width <= 440; width += 1) {
      for (final scale in [1.0, 2.0]) {
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 900),
                textScaler: TextScaler.linear(scale),
              ),
              child: RepsilonTheme(
                palette: Palettes.fallback,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ThemeControls(
                      theme: Appearance.fallback,
                      onMode: (_) {},
                      onTint: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), null);
        final ys = {
          for (final x in Tint.values)
            t
                .getTopLeft(
                  find.ancestor(
                    of: find.text(x.label),
                    matching: find.byType(FittedBox),
                  ),
                )
                .dy,
        };
        expect(ys.length, 1, reason: '$width $scale');
      }
    }
    addTearDown(t.view.reset);
  });
}
