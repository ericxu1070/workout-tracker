import '../settings/prefs.dart' as prefs;
import '../ui/theme.dart';

/// The theme saved in [p], as the palette reads it.
Appearance appearanceOf(prefs.Prefs p) {
  final t = p.theme;
  return Appearance(
    Mode.values.byName(t.mode.name),
    Tint.values.byName(t.tint.name),
  );
}

/// Saves [a] as the theme in [p].
void saveAppearance(prefs.Prefs p, Appearance a) => p.theme = (
  mode: prefs.Mode.values.byName(a.mode.name),
  tint: prefs.Tint.values.byName(a.tint.name),
);
