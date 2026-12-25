import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/ui/theme.dart';

/// The tints the tests and goldens render in, by name; a change here renames
/// the goldens too.
const _dark = 'iris', _light = 'graphite';

final darkTint = Tint.values.byName(_dark);
final darkLook = Palettes.of(true, darkTint);
final lightLook = Palettes.of(false, Tint.values.byName(_light));

/// [darkLook] and [lightLook] as Settings stores them.
final darkTheme = (
  mode: prefs.Mode.dark,
  tint: prefs.Tint.values.byName(_dark),
);
final lightTheme = (
  mode: prefs.Mode.light,
  tint: prefs.Tint.values.byName(_light),
);

const darkName = 'dark-$_dark', lightName = 'light-$_light';

List<(String, T, double, double)> _sized<T>(T dark, T light) => [
  for (final (size, width, scale) in [
    ('360', 360.0, 1.0),
    ('320-200', 320.0, 2.0),
  ])
    for (final (name, look) in [(darkName, dark), (lightName, light)])
      ('$name-$size', look, width, scale),
];

/// Each golden's look: dark and light, at 360 dp and at 320 dp with 200% text.
final looks = _sized(darkLook, lightLook);
final themeLooks = _sized(darkTheme, lightTheme);
final appearanceLooks = _sized(
  Appearance(Mode.dark, darkTint),
  Appearance(Mode.light, Tint.values.byName(_light)),
);
