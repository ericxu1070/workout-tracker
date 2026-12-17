import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings_ui/appearance.dart';
import 'package:repsilon/settings_ui/settings_nav.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/theme.dart';

import 'fit_test.dart' show screens;
import 'harness.dart';

const _darkBlue = Appearance(Mode.dark, Tint.blue);
const _lightGraphite = Appearance(Mode.light, Tint.graphite);

final looks = [
  ('dark-blue-360', _darkBlue, 360.0, 1.0),
  ('light-graphite-360', _lightGraphite, 360.0, 1.0),
  ('dark-blue-320-200', _darkBlue, 320.0, 2.0),
  ('light-graphite-320-200', _lightGraphite, 320.0, 2.0),
];

Host _host(Appearance look) =>
    Host()..model.changeSettings((p) => saveAppearance(p, look));

Palette _palette(Appearance look) =>
    Palettes.of(look.mode == Mode.dark, look.tint);

String slug(String name) =>
    name.toLowerCase().replaceAll(RegExp('[^a-z]+'), '-');

/// A sheet opened by tapping [taps] in turn on the page [go] opens.
typedef SheetShot = ({
  Future<void> Function(BuildContext, SettingsNav) go,
  List<String> taps,
});

final Map<String, SheetShot> sheets = {
  'new-split': (
    go: (c, n) => n.page(c, SettingsPage.program),
    taps: ['New program'],
  ),
  'rename-split': (go: _split, taps: ['Name']),
  'add-day': (go: _split, taps: ['Add day']),
  'set-all': (go: _split, taps: ['Set all']),
  'delete-split': (go: _split, taps: ['Edit', 'Delete program']),
  'add-exercise': (go: _day, taps: ['Add exercise']),
  'split-wave': (go: _day, taps: ['Bench press']),
  'build-rule': (go: _guide, taps: ['Progression', 'Bench press']),
  'build-workout': (go: _scratch, taps: ['Next', 'Next', 'Rename']),
};

Future<void> _scratch(BuildContext c, SettingsNav n) => n.buildProgram(c);

Future<void> _guide(BuildContext c, SettingsNav n) =>
    n.editProgram(c, n.model.state.customPrograms.keys.single);

Future<void> _split(BuildContext c, SettingsNav n) =>
    n.split(c, n.model.state.customPrograms.keys.single);

Future<void> _day(BuildContext c, SettingsNav n) {
  final s = n.model.state.customPrograms.values.single;
  return n.splitDay(c, s.id, s.days.first.id);
}

void main() {
  for (final name in screens(Host()).keys.where((n) => !n.contains(','))) {
    for (final (look, appearance, width, scale) in looks) {
      testWidgets('${slug(name)} $look', (tester) async {
        final host = _host(appearance);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            host,
            width: width,
            scale: scale,
            palette: _palette(appearance),
            page: screens(host)[name],
          ),
        );
        await settle(tester);
        await whole(tester, width);
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/${slug(name)}-$look.png'),
        );
      });
    }
  }

  for (final MapEntry(key: name, value: shot) in sheets.entries) {
    for (final (look, appearance, width, scale) in looks) {
      testWidgets('sheet $name $look', (tester) async {
        final host = _host(appearance);
        await open(
          tester,
          host,
          shot.go,
          width: width,
          scale: scale,
          palette: _palette(appearance),
          height: 800,
        );
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 800);
        await settle(tester);
        for (final t in shot.taps) {
          await tapText(tester, t);
        }
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/sheet-$name-$look.png'),
        );
      });
    }
  }
}
