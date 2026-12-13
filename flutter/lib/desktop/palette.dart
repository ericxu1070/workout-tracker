import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ui/theme.dart' show contrast, least, over, withAlpha;

const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF000000);
const _clearestBar = 30;
const _clearestChrome = 82;
const _sheen = 0.10;

Color _lerp(Color a, Color b, double t) {
  int mix(double x, double y) => (x * 255 + (y * 255 - x * 255) * t).round();
  return Color.fromARGB(255, mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b));
}

List<Color> _flatSurfaces(Color bg, Color elevated, Color fg) {
  final fill = withAlpha(fg, 0.07);
  return [bg, elevated, over(fill, bg), over(fill, elevated)];
}

bool _reads(Color c, List<Color> on) => on.every((s) => contrast(c, s) >= 4.5);

Color _readable(Color c, List<Color> on, Color toward, {bool dimmest = false}) {
  if (!dimmest && _reads(c, on)) return c;
  for (var i = 0; i <= 100; i++) {
    final step = _lerp(c, toward, (dimmest ? 100 - i : i) / 100);
    if (_reads(step, on)) return step;
  }
  return c;
}

List<Color> _glowsFor(Color accent, double strength) {
  final hsv = HSVColor.fromColor(accent);
  final s = hsv.saturation >= 0.15
      ? math.max(hsv.saturation, 0.82)
      : hsv.saturation;
  return [
    for (final (turn, peak) in const [(0.0, 0.18), (50.0, 0.14), (-40.0, 0.10)])
      HSVColor.fromAHSV(
        peak * strength,
        ((hsv.hue + turn) % 360 + 360) % 360,
        s,
        hsv.value,
      ).toColor(),
  ];
}

/// The phone's palette rules applied to an Omarchy theme, flat or in Liquid
/// Glass ([glassed]): a glass palette adds the wallpaper [glows], a bar
/// [chromeAlpha] and the held thumb's [thumb], and lifts text until it
/// reads on every surface the glass can put under it.
final class DeskPalette {
  const DeskPalette({
    required this.dark,
    required this.bg,
    required this.elevated,
    required this.fg,
    required this.fg2,
    required this.accent,
    required this.onAccent,
    required this.red,
    required this.thumb,
    this.glows = const [],
    this.chromeAlpha = 1,
  });

  final bool dark;
  final Color bg;
  final Color elevated;
  final Color fg;
  final Color fg2;
  final Color accent;
  final Color onAccent;
  final Color red;
  final List<Color> glows;
  final double chromeAlpha;
  final Color thumb;

  bool get glass => glows.isNotEmpty;
  Color get separator => withAlpha(fg, 0.10);
  Color get fill => withAlpha(fg, 0.07);
  Color get fillPressed => withAlpha(fg, 0.14);
  Color get card => glass ? withAlpha(elevated, 0.6) : elevated;
  Color get clear => withAlpha(_white, dark ? 0.14 : 0.6);

  DeskPalette _with({
    Color? fg,
    Color? fg2,
    Color? accent,
    Color? onAccent,
    Color? red,
    List<Color>? glows,
    double? chromeAlpha,
    Color? thumb,
  }) => DeskPalette(
    dark: dark,
    bg: bg,
    elevated: elevated,
    fg: fg ?? this.fg,
    fg2: fg2 ?? this.fg2,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    red: red ?? this.red,
    glows: glows ?? this.glows,
    chromeAlpha: chromeAlpha ?? this.chromeAlpha,
    thumb: thumb ?? this.thumb,
  );

  Color get fg3 {
    final on = surfaces;
    bool ok(int a) =>
        on.every((s) => contrast(over(withAlpha(fg, a / 100), s), s) >= 4.5);
    return ok(100) ? withAlpha(fg, least(42, 100, ok) / 100) : fg;
  }

  Color get pill {
    final on = surfaces;
    for (var a = 12; a >= 6; a--) {
      final t = withAlpha(fg, a / 100);
      if (on.every((s) => contrast(fg, over(t, s)) >= 4.5)) return t;
    }
    return withAlpha(fg, 0.06);
  }

  List<Color> get _panes {
    final walls = [bg];
    var all = bg;
    for (final g in glows) {
      walls.add(over(g, bg));
      all = over(g, all);
    }
    if (glows.isNotEmpty) walls.add(all);
    return [...walls, for (final w in walls) over(card, w)];
  }

  List<Color> get surfaces {
    if (!glass) return _flatSurfaces(bg, elevated, fg);
    final chrome = withAlpha(bg, chromeAlpha);
    final panes = _panes;
    final bars = [
      for (final u in [...panes, accent, red, _white, _black]) over(chrome, u),
    ];
    final all = [...panes, ...bars, for (final b in bars) over(card, b)];
    return [...all, for (final s in all) over(fill, s)];
  }

  Color get bar {
    final sheen = withAlpha(_white, _sheen);
    final pillColor = pill;
    final under = _panes;
    bool ok(int a) {
      for (final u in under) {
        final s0 = over(withAlpha(bg, a / 100), u);
        for (final s in [s0, over(sheen, s0)]) {
          final track = over(fill, s);
          if (contrast(fg2, s) < 4.5 ||
              contrast(fg, over(pillColor, s)) < 4.5 ||
              contrast(fg, track) < 4.5 ||
              contrast(fg, over(pillColor, track)) < 4.5) {
            return false;
          }
        }
      }
      return true;
    }

    return withAlpha(bg, ok(100) ? least(_clearestBar, 100, ok) / 100 : 1);
  }

  bool get textReads {
    final sheen = withAlpha(_white, _sheen);
    final tertiary = fg3;
    for (final s in surfaces) {
      for (final c in [fg, fg2, tertiary, accent, red]) {
        if (contrast(over(c, s), s) < 4.5) return false;
      }
      if (glass &&
          (contrast(fg, over(sheen, s)) < 4.5 ||
              contrast(fg, over(sheen, over(thumb, s))) < 4.5)) {
        return false;
      }
    }
    return true;
  }

  DeskPalette glassed() {
    if (glass) return this;
    final toward = dark ? _white : _black;
    final sheen = withAlpha(_white, _sheen);
    final clearGlass = clear;
    Color? lift(Color c, bool Function(Color) ok) {
      Color at(int i) => _lerp(c, toward, i / 100);
      if (!ok(at(100))) return null;
      return at(least(0, 100, (i) => ok(at(i))));
    }

    DeskPalette? attempt(int k, int a) {
      final lit = _with(
        glows: _glowsFor(accent, k / 10),
        chromeAlpha: a / 100,
        thumb: clearGlass,
      );
      final tertiary = math.max(lit.fg3.a, 0.75);
      final f = lift(fg, (c) {
        for (final s in lit._with(fg: c).surfaces) {
          if (contrast(c, over(sheen, s)) < 4.5 ||
              contrast(c, over(sheen, over(clearGlass, s))) < 4.5 ||
              contrast(over(withAlpha(c, tertiary), s), s) < 4.5) {
            return false;
          }
        }
        return true;
      });
      if (f == null) return null;
      final q = lit._with(fg: f);
      final on = q.surfaces;
      bool onAll(Color c) => _reads(c, on);
      final f2 = lift(fg2, onAll);
      final ac = lift(accent, onAll);
      final r = lift(red, onAll);
      if (f2 == null || ac == null || r == null) return null;
      final out = q._with(
        fg2: f2,
        accent: ac,
        red: r,
        onAccent: contrast(_black, ac) >= contrast(_white, ac)
            ? _black
            : _white,
      );
      return out.textReads ? out : null;
    }

    if (attempt(0, 100) == null) {
      return _with(glows: _glowsFor(accent, 0), thumb: clearGlass);
    }
    final k = 10 - least(0, 10, (i) => attempt(10 - i, 100) != null);
    return attempt(
      k,
      least(_clearestChrome, 100, (a) => attempt(k, a) != null),
    )!;
  }

  static final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

  /// The theme's [colors] as the phone's palette, or null without a
  /// background and a foreground.
  static DeskPalette? parse(Map<String, String> colors) {
    Color? color(List<String> keys) {
      for (final k in keys) {
        final v = colors[k];
        if (v != null && _hex.hasMatch(v)) {
          return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
        }
      }
      return null;
    }

    final bg = color(['background', 'bg', 'color0']);
    final fg = color(['foreground', 'fg', 'color7']);
    if (bg == null || fg == null) return null;
    final accent = color(['text_accent', 'accent', 'blue', 'color4']) ?? fg;
    final lighter = color(['lighter_background', 'lighter_bg']);
    final elevated = lighter == null || lighter == bg
        ? _lerp(bg, fg, 0.08)
        : lighter;
    final fg2 = color(['dark_foreground', 'dark_fg', 'color8']);
    final mode = colors['mode'] ?? colors['theme_type'];
    final dark = mode == 'light'
        ? false
        : mode == 'dark'
        ? true
        : ((bg.r + bg.g + bg.b) * 255).round() <= 382;
    final on = _flatSurfaces(bg, elevated, fg);
    final toward = dark ? _white : _black;
    final ac = _readable(accent, on, toward);
    return DeskPalette(
      dark: dark,
      bg: bg,
      elevated: elevated,
      fg: fg,
      fg2: fg2 != null && fg2 != fg
          ? _readable(fg2, on, fg)
          : _readable(fg, on, bg, dimmest: true),
      accent: ac,
      onAccent: contrast(_black, ac) >= contrast(_white, ac) ? _black : _white,
      red: _readable(
        color(['red', 'color1']) ?? const Color(0xFFE5484D),
        on,
        toward,
      ),
      thumb: ac,
    );
  }
}

/// The colors an Omarchy `colors.toml` names, by key.
Map<String, String> readColors(String toml) => {
  for (final m in RegExp(
    r'''^\s*([a-z_]+)\s*=\s*["'](#[0-9a-fA-F]{6}|light|dark)["']''',
    multiLine: true,
  ).allMatches(toml))
    m[1]!: m[2]!,
};

/// A theme as the dashboard draws it: its flat and glass palettes, and the
/// named colors charts pick lift hues from.
final class DeskTheme {
  DeskTheme._(this.colors, this.light, this.flat) : glass = flat.glassed();

  factory DeskTheme.of(Map<String, String> colors) {
    final named = {...colors};
    final light = named.remove('mode') == 'light';
    final flat =
        DeskPalette.parse(colors) ??
        DeskPalette.parse({
          'background': '#1c1c1e',
          'lighter_background': '#2c2c2e',
          'foreground': '#f5f5f7',
          'dark_foreground': '#a1a1a6',
          'accent': colors['accent'] ?? '#FFD60A',
          'red': '#ff453a',
        })!;
    return DeskTheme._(named, light, flat);
  }

  final Map<String, String> colors;
  final bool light;
  final DeskPalette flat;
  final DeskPalette glass;
}
