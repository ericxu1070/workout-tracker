import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../log/kotlin.dart' show toFloat;

/// Every color, type style, space, radius, elevation and motion value a
/// widget may use. Colors are computed as the Kotlin app's `ui/Theme.kt`
/// computes them, with Compose's arithmetic: 8-bit sRGB channels, float32
/// math, and Oklab blends stored at half precision, so each token has the
/// same ARGB as Kotlin's.
final class Palette {
  Palette._(
    this.id,
    this.name,
    this.dark,
    this.bg,
    this.elevated,
    this.fg,
    this.fg2,
    this.accent,
    this.onAccent,
    this.red,
  );

  final String id;
  final String name;
  final bool dark;
  Brightness get brightness => dark ? Brightness.dark : Brightness.light;
  final Color bg;
  final Color elevated;
  final Color fg;
  final Color fg2;
  final Color accent;
  final Color onAccent;
  final Color red;

  late final List<Color> surfaces = surfacesOf(bg, elevated, fg);
  late final List<double> _surfaceLums = [for (final s in surfaces) lum(s)];

  late final Color fg3 = () {
    bool reads(int a) {
      final c = withAlpha(fg, a / 100);
      return surfaces.every((s) => contrast(over(c, s), s) >= 4.5);
    }

    return reads(100) ? withAlpha(fg, least(42, 100, reads) / 100) : fg;
  }();

  late final Color muscle = !dark
      ? oklabLerp(bg, fg, 0.12)
      : oklabLerp(
          bg,
          fg,
          least(16, 100, (i) => contrast(oklabLerp(bg, fg, i / 100), bg) >= 3) /
              100,
        );

  late final KindColors kinds = kindColors(bg, elevated, fg);

  /// The muscle map's Recovery and Untrained scale, fresh to spent: green,
  /// yellow, orange and red.
  late final List<Color> heat = heatColors(bg, elevated, dark);

  /// The year chart's shades for each view, faint to deep: see [yearShades].
  late final YearShades year = yearShades(over(fill, elevated), accent);

  late final Color stepPill = () {
    for (var a = 18; a >= 6; a--) {
      final tint = withAlpha(accent, a / 100);
      if (surfaces.every((s) {
        final on = over(tint, s);
        return contrast(fg, on) >= 4.5 && contrast(accent, on) >= 3;
      })) {
        return tint;
      }
    }
    return fill;
  }();

  Color get onRed => dark ? bg : elevated;
  Color get separator => withAlpha(fg, 0.10);
  Color get fill => withAlpha(fg, 0.07);
  Color get fillPressed => withAlpha(fg, 0.14);

  /// The outline of a field or a chip: the faintest [fg] that reads at 3:1 on
  /// every surface, the current set's row on a page or a sheet among them.
  late final Color edge = () {
    final under = [...surfaces, over(stepPill, bg), over(stepPill, elevated)];
    return withAlpha(
      fg,
      least(
            10,
            100,
            (a) => under.every(
              (s) => contrast(over(withAlpha(fg, a / 100), s), s) >= 3,
            ),
          ) /
          100,
    );
  }();

  late final Color pill = () {
    for (var a = 12; a >= 6; a--) {
      final t = withAlpha(fg, a / 100);
      if (surfaces.every((s) => contrast(fg, over(t, s)) >= 4.5)) return t;
    }
    return withAlpha(fg, 0.06);
  }();

  Color get scrim => withAlpha(const Color(0xFF000000), dark ? 0.55 : 0.30);

  /// The floating tab bar's tint over its blur: [bg] at the clearest alpha
  /// from [clearestBar] up at which its labels read at 4.5:1 over the page
  /// and cards.
  late final Color bar = () {
    bool reads(int a) {
      final t = withAlpha(bg, a / 100);
      return [bg, over(elevated, bg)].map((u) => over(t, u)).every((s) {
        final track = over(fill, s);
        return contrast(fg2, s) >= 4.5 &&
            contrast(fg, over(pill, s)) >= 4.5 &&
            contrast(fg, track) >= 4.5 &&
            contrast(fg, over(pill, track)) >= 4.5;
      });
    }

    return withAlpha(bg, reads(100) ? least(clearestBar, 100, reads) / 100 : 1);
  }();

  /// A segmented thumb's ring: the faintest [fg] that reads at 3:1 against
  /// the [fill] track over the page.
  late final Color thumbRing = () {
    final track = over(fill, bg);
    for (var a = 20; a <= 100; a += 5) {
      final c = withAlpha(fg, a / 100);
      if (contrast(over(c, track), track) >= 3) return c;
    }
    return fg;
  }();

  /// Whether the white slider knob needs an [fg3] ring to reach 3:1.
  bool get thumbRinged =>
      contrast(const Color(0xFFFFFFFF), elevated) < 3 ||
      contrast(const Color(0xFFFFFFFF), bg) < 3;

  bool readsOnEverySurface(Color c) =>
      _surfaceLums.every((s) => ratio(lum(c), s) >= 4.5);
}

/// The year chart's [yearShadeCount] shades for Workouts, Stretching, Cardio
/// and All.
typedef YearShades = ({
  List<Color> lift,
  List<Color> stretch,
  List<Color> cardio,
  List<Color> all,
});

/// Day marks for lifting, cardio and stretching, and the day number on them.
typedef KindColors = ({Color lift, Color cardio, Color stretch, Color on});

/// Light, Dark, or following the phone.
enum Mode {
  light('Light'),
  dark('Dark'),
  system('System');

  const Mode(this.label);
  final String label;
}

/// A theme's color: pages tinted toward [hue] (Oklch degrees), with its own
/// accent. Graphite has neither: its palettes are fixed.
enum Tint {
  iris(
    'Iris',
    290,
    tone: 0.1,
    dark: (0.76, 0.14, 292),
    light: (0.5, 0.18, 290),
  ),
  graphite('Graphite', null),
  pine(
    'Pine',
    70,
    tone: 0.35,
    dark: (0.8, 0.13, 175),
    light: (0.48, 0.085, 180),
  );

  const Tint(this.label, this.hue, {this.tone = 1, this.dark, this.light});
  final String label;
  final double? hue;

  /// How much of the rule's chroma the pages and text keep.
  final double tone;

  /// The accent's Oklch lightness, chroma and hue in each mode.
  final (double, double, double)? dark;
  final (double, double, double)? light;
}

/// Settings, Appearance's theme: a mode and a tint.
final class Appearance {
  const Appearance(this.mode, this.tint);
  final Mode mode;
  final Tint tint;

  String get label => '${mode.label} · ${tint.label}';

  static const fallback = Appearance(Mode.dark, Tint.iris);

  @override
  bool operator ==(Object other) =>
      other is Appearance && other.mode == mode && other.tint == tint;

  @override
  int get hashCode => Object.hash(mode, tint);
}

/// What [tint]'s swatch shows of [p]: its page color, dotted with its
/// accent; Graphite's dot is its text color, since its accent is a blue.
({Color page, Color dot}) swatchOf(Tint tint, Palette p) =>
    (page: p.bg, dot: tint.hue == null ? p.fg : p.accent);

abstract final class Palettes {
  static final _darkGraphite = Palette._(
    'dark-graphite',
    'Dark · Graphite',
    true,
    const Color(0xFF000000),
    const Color(0xFF1C1C1E),
    const Color(0xFFF5F5F7),
    const Color(0xFFA1A1A6),
    const Color(0xFF2A94FF),
    const Color(0xFF000000),
    const Color(0xFFFF584E),
  );
  static final _lightGraphite = Palette._(
    'light-graphite',
    'Light · Graphite',
    false,
    const Color(0xFFF2F2F7),
    const Color(0xFFFFFFFF),
    const Color(0xFF1C1C1E),
    const Color(0xFF65656A),
    const Color(0xFF0062CC),
    const Color(0xFFFFFFFF),
    const Color(0xFFCE0014),
  );

  static const _darkRule = [
    (0.21, 0.028),
    (0.275, 0.036),
    (0.9, 0.03),
    (0.76, 0.035),
  ];
  static const _lightRule = [
    (0.955, 0.012),
    (0.995, 0.003),
    (0.24, 0.03),
    (0.47, 0.03),
  ];

  static final Map<(bool, Tint), Palette> _made = {};

  static Palette of(bool dark, Tint tint) =>
      _made.putIfAbsent((dark, tint), () => _tinted(dark, tint));

  /// Dark and light for each tint.
  static List<Palette> get all => [
    for (final t in Tint.values) ...[of(true, t), of(false, t)],
  ];

  static Palette get fallback => resolve(Appearance.fallback, systemDark: true);

  static Palette resolve(Appearance a, {required bool systemDark}) =>
      of(switch (a.mode) {
        Mode.light => false,
        Mode.dark => true,
        Mode.system => systemDark,
      }, a.tint);

  static Palette _tinted(bool dark, Tint tint) {
    final base = dark ? _darkGraphite : _lightGraphite;
    final h = tint.hue;
    if (h == null) return base;
    final [bg, elevated, fg, fg2] = [
      for (final (l, c) in dark ? _darkRule : _lightRule)
        oklch(toFloat(l), toFloat(c * tint.tone), h),
    ];
    final (al, ac0, ah) = (dark ? tint.dark : tint.light)!;
    final on = surfacesOf(bg, elevated, fg);
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    final toward = dark ? white : black;
    final ac = _readable(oklch(al, ac0, ah), on, toward);
    final mode = dark ? 'Dark' : 'Light';
    return Palette._(
      '${mode.toLowerCase()}-${tint.label.toLowerCase()}',
      '$mode · ${tint.label}',
      dark,
      bg,
      elevated,
      fg,
      _readable(fg2, on, fg),
      ac,
      contrast(black, ac) >= contrast(white, ac) ? black : white,
      _readable(base.red, on, toward),
    );
  }

  static Color _readable(Color c, List<Color> on, Color toward) {
    for (var i = 0; i <= 100; i++) {
      final s = oklabLerp(c, toward, i / 100);
      if (on.every((o) => contrast(s, o) >= 4.5)) return s;
    }
    return toward;
  }
}

const clearestBar = 80;

List<Color> surfacesOf(Color bg, Color elevated, Color fg) => [
  bg,
  elevated,
  over(withAlpha(fg, 0.07), bg),
  over(withAlpha(fg, 0.07), elevated),
];

/// The least of [lo]..[hi] at which [ok] holds, given it holds at [hi] and,
/// once it holds, holds above too.
int least(int lo, int hi, bool Function(int) ok) {
  var no = lo - 1;
  var yes = hi;
  while (yes - no > 1) {
    final mid = (no + yes) ~/ 2;
    if (ok(mid)) {
      yes = mid;
    } else {
      no = mid;
    }
  }
  return yes;
}

int _q(double v) =>
    toFloat(toFloat(toFloat(v.clamp(0.0, 1.0)) * 255) + 0.5).toInt();

double _channel(Color c, int shift) =>
    toFloat(((c.toARGB32() >> shift) & 0xff) / 255);

double alphaOf(Color c) => _channel(c, 24);

Color _rgb(double r, double g, double b, [double a = 1]) =>
    Color.fromARGB(_q(a), _q(r), _q(g), _q(b));

/// [c] with alpha [a], snapped to 8 bits as Compose's `copy(alpha)` is.
Color withAlpha(Color c, double a) =>
    Color((_q(toFloat(a)) << 24) | (c.toARGB32() & 0xffffff));

/// [top] composited over [under], as Compose's `compositeOver`.
Color over(Color top, Color under) {
  final ta = alphaOf(top);
  final ua = alphaOf(under);
  final a = toFloat(ta + toFloat(ua * toFloat(1 - ta)));
  double ch(int shift) {
    if (a == 0) return 0;
    final t = _channel(top, shift);
    final u = _channel(under, shift);
    return toFloat(
      toFloat(toFloat(t * ta) + toFloat(toFloat(u * ua) * toFloat(1 - ta))) / a,
    );
  }

  return _rgb(ch(16), ch(8), ch(0), a);
}

double _eotf(double x) => x >= 0.04045
    ? math.pow(x / 1.055 + 0.055 / 1.055, 2.4) as double
    : x / 12.92;

double _oetf(double x) =>
    x >= 0.0031308 ? 1.055 * math.pow(x, 1 / 2.4) - 0.055 : x * 12.92;

/// Relative luminance, as Compose's `Color.luminance()`.
double lum(Color c) => toFloat(
  (0.2126 * _eotf(_channel(c, 16)) +
          0.7152 * _eotf(_channel(c, 8)) +
          0.0722 * _eotf(_channel(c, 0)))
      .clamp(0.0, 1.0),
);

double ratio(double a, double b) => toFloat(
  toFloat(math.max(a, b) + toFloat(0.05)) /
      toFloat(math.min(a, b) + toFloat(0.05)),
);

/// WCAG contrast ratio, 1 to 21.
double contrast(Color a, Color b) => ratio(lum(a), lum(b));

/// An sRGB color from Oklch lightness, chroma and hue in degrees, clipped to
/// the gamut and snapped to 8 bits.
Color oklch(double l, double c, double h) {
  final a = c * math.cos(h * (math.pi / 180));
  final b = c * math.sin(h * (math.pi / 180));
  final x = math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3);
  final m = math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3);
  final s = math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3);
  double g(double v) => toFloat(
    (v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - 0.055).clamp(
      0.0,
      1.0,
    ),
  );
  return _rgb(
    g(4.0767416621 * x - 3.3077115913 * m + 0.2309699292 * s),
    g(-1.2684380046 * x + 2.6097574011 * m - 0.3413193965 * s),
    g(-0.0041960863 * x - 0.7034186147 * m + 1.7076147010 * s),
  );
}

typedef _M3 = List<double>;

List<double> _mul(_M3 m, List<double> v) => [
  m[0] * v[0] + m[1] * v[1] + m[2] * v[2],
  m[3] * v[0] + m[4] * v[1] + m[5] * v[2],
  m[6] * v[0] + m[7] * v[1] + m[8] * v[2],
];

_M3 _inverse(_M3 m) {
  final [a, b, c, d, e, f, g, h, i] = m;
  final A = e * i - f * h;
  final B = f * g - d * i;
  final C = d * h - e * g;
  final det = a * A + b * B + c * C;
  return [
    A / det,
    (c * h - b * i) / det,
    (b * f - c * e) / det,
    B / det,
    (a * i - c * g) / det,
    (c * d - a * f) / det,
    C / det,
    (b * g - a * h) / det,
    (a * e - b * d) / det,
  ];
}

final _M3 _srgbToXyz = () {
  final xy = [0.640, 0.330, 0.300, 0.600, 0.150, 0.060].map(toFloat).toList();
  final wx = toFloat(0.31271), wy = toFloat(0.32902);
  List<double> xyz(double x, double y) => [x / y, 1, (1 - x - y) / y];
  final r = xyz(xy[0], xy[1]), g = xyz(xy[2], xy[3]), b = xyz(xy[4], xy[5]);
  final p = <double>[r[0], g[0], b[0], r[1], g[1], b[1], r[2], g[2], b[2]];
  final s = _mul(_inverse(p), xyz(wx, wy));
  return [for (var i = 0; i < 9; i++) p[i] * s[i % 3]];
}();
final _M3 _xyzToSrgb = _inverse(_srgbToXyz);
const _M3 _m1 = [
  0.8189330101,
  0.3618667424,
  -0.1288597137,
  0.0329845436,
  0.9293118715,
  0.0361456387,
  0.0482003018,
  0.2643662691,
  0.6338517070,
];
const _M3 _m2 = [
  0.2104542553,
  0.7936177850,
  -0.0040720468,
  1.9779984951,
  -2.4285922050,
  0.4505937099,
  0.0259040371,
  0.7827717662,
  -0.8086757660,
];
final _M3 _m1i = _inverse(_m1);
final _M3 _m2i = _inverse(_m2);

double _half(double v) {
  if (v == 0) return 0;
  final s = v.abs();
  var e = (math.log(s) / math.ln2).floor();
  if (math.pow(2.0, e) > s) e--;
  if (math.pow(2.0, e + 1) <= s) e++;
  final step = math.pow(2.0, math.max(e, -14) - 10).toDouble();
  final x = s / step;
  final r = x - x.floorToDouble() == 0.5
      ? (x / 2).roundToDouble() * 2
      : x.roundToDouble();
  return v.sign * r * step;
}

List<double> _toOklab(Color c) {
  final lin = [
    for (final shift in [16, 8, 0]) toFloat(_eotf(_channel(c, shift))),
  ];
  final lms = _mul(
    _m1,
    _mul(_srgbToXyz, lin),
  ).map((v) => math.pow(v, 1 / 3).toDouble());
  return [for (final v in _mul(_m2, lms.toList())) _half(toFloat(v))];
}

Color _fromOklab(List<double> lab, double alpha) {
  final v = [
    lab[0].clamp(0.0, 1.0),
    lab[1].clamp(-0.5, 0.5),
    lab[2].clamp(-0.5, 0.5),
  ];
  final lms = [for (final x in _mul(_m2i, v)) x * x * x];
  final rgb = _mul(_xyzToSrgb, _mul(_m1i, lms));
  return _rgb(
    toFloat(_oetf(rgb[0])),
    toFloat(_oetf(rgb[1])),
    toFloat(_oetf(rgb[2])),
    alpha,
  );
}

/// How far apart [a] and [b] are in Oklab.
double oklabDistance(Color a, Color b) {
  final x = _toOklab(a), y = _toOklab(b);
  return math.sqrt(
    [for (var i = 0; i < 3; i++) (x[i] - y[i]) * (x[i] - y[i])]
        .reduce((s, v) => s + v),
  );
}

/// [a] blended [t] of the way to [b] in Oklab, as Compose's `lerp`.
Color oklabLerp(Color a, Color b, double t) {
  final fa = _toOklab(a), fb = _toOklab(b);
  final ft = toFloat(t);
  double mix(double x, double y) =>
      _half(toFloat(toFloat(toFloat(1 - ft) * x) + toFloat(ft * y)));
  final aa = alphaOf(a), ab = alphaOf(b);
  final alpha =
      ((toFloat(toFloat(toFloat(1 - ft) * aa) + toFloat(ft * ab)) * 1023 + 0.5)
          .toInt()) /
      1023;
  return _fromOklab([
    for (var i = 0; i < 3; i++) mix(fa[i], fb[i]),
  ], toFloat(alpha));
}

Color _hsl(double hue, double s, double l) {
  double ch(int n) {
    final k = toFloat(toFloat(n + toFloat(hue / 30)) % 12);
    final a = toFloat(s * math.min(l, toFloat(1 - l)));
    final m = math.max(
      -1.0,
      math.min(math.min(toFloat(k - 3), toFloat(9 - k)), 1.0),
    );
    return toFloat(l - toFloat(a * m));
  }

  return _rgb(ch(0), ch(8), ch(4));
}

const _kindHues = [215.0, 28.0, 330.0];

/// The year chart's shades on a day: one for each band of minutes.
const yearShadeCount = 5;

/// Oklch hues of the year chart's Stretching (pink), Cardio (orange) and All
/// (green) shades, the kinds' own day-mark hues and the activity green.
const yearHues = (stretch: 350.0, cardio: 55.0, all: 150.0);

/// The hue a year chart view takes instead when its own is within
/// [yearHueGap] degrees of the accent's.
const spareHue = 255.0;

/// The fewest degrees between the hues of the year chart's deepest shades.
const yearHueGap = 30.0;

/// [c]'s Oklch hue, 0 to 360 degrees.
double hueOf(Color c) {
  final [_, a, b] = _toOklab(c);
  return (math.atan2(b, a) * 180 / math.pi) % 360;
}

/// Degrees between hues [a] and [b], 0 to 180.
double hueGap(double a, double b) {
  final d = (a - b).abs() % 360;
  return math.min(d, 360 - d);
}

/// The year chart's shades over the [empty] cell: Workouts end on the
/// [accent], the others on their [yearHues] at the accent's Oklch lightness
/// and chroma, or on [spareHue] where theirs is near the accent's.
/// Shade i of n is [empty] blended toward that end until its contrast with
/// [empty] reaches the end's own contrast to the power i / n, so each shade
/// is the same step deeper than the last on every scale.
YearShades yearShades(Color empty, Color accent) {
  final [l, a, b] = _toOklab(accent);
  final c = math.sqrt(a * a + b * b);
  final own = hueOf(accent);
  double hue(double h) => hueGap(h, own) >= yearHueGap ? h : spareHue;
  List<Color> shades(Color deep) {
    final full = contrast(deep, empty);
    return [
      for (var i = 1; i < yearShadeCount; i++)
        oklabLerp(
          empty,
          deep,
          least(
                0,
                100,
                (t) =>
                    contrast(oklabLerp(empty, deep, t / 100), empty) >=
                    math.pow(full, i / yearShadeCount),
              ) /
              100,
        ),
      deep,
    ];
  }

  return (
    lift: shades(accent),
    stretch: shades(oklch(l, c, hue(yearHues.stretch))),
    cardio: shades(oklch(l, c, hue(yearHues.cardio))),
    all: shades(oklch(l, c, hue(yearHues.all))),
  );
}

/// The three kinds at fixed blue, orange and pink hues, each at the lightness
/// nearest 0.6 where the day number reads at 4.5:1 and the mark clears 3:1
/// on the page and on a card; the foreground for all three if none fits.
KindColors kindColors(Color bg, Color elevated, Color fg) {
  final ons = [bg, fg]..sort((a, b) => lum(a).compareTo(lum(b)));
  for (final on in ons) {
    final fits = [
      for (final hue in _kindHues)
        () {
          Color? best;
          double? gap;
          for (var i = 0; i <= 100; i++) {
            final l = toFloat(i / 100);
            final c = _hsl(hue, toFloat(0.8), l);
            if (contrast(c, on) >= toFloat(4.6) &&
                contrast(c, bg) >= 3 &&
                contrast(c, elevated) >= 3) {
              final d = toFloat(l - toFloat(0.6)).abs();
              if (gap == null || d < gap) {
                gap = d;
                best = c;
              }
            }
          }
          return best;
        }(),
    ];
    if (fits.every((c) => c != null)) {
      return (lift: fits[0]!, cardio: fits[1]!, stretch: fits[2]!, on: on);
    }
  }
  return (lift: fg, cardio: fg, stretch: fg, on: bg);
}

const _heatHues = [
  (145.0, 0.74, 0.62),
  (88.0, 0.86, 0.70),
  (60.0, 0.78, 0.66),
  (28.0, 0.68, 0.58),
];

/// Green, yellow, orange and red at fixed Oklch hues, each at its mode's
/// lightness, or the nearest past it toward the text that clears 3:1 on the
/// page and on a card.
List<Color> heatColors(Color bg, Color elevated, bool dark) => [
  for (final (hue, darkL, lightL) in _heatHues)
    () {
      for (var i = 0; i <= 100; i++) {
        final l = dark ? darkL + i / 100 : lightL - i / 100;
        final c = oklch(toFloat(l), toFloat(0.17), hue);
        if (contrast(c, bg) >= 3 && contrast(c, elevated) >= 3) return c;
      }
      return dark ? Shades.white : Shades.black;
    }(),
];

/// The iOS phone type ladder in Roboto, the font the Kotlin app renders in;
/// weights 400, 600 and 700 only.
abstract final class TextStyles {
  static const family = 'Roboto';

  /// Compose's default line height style: the extra height is shared above
  /// and below each line in proportion, then cut above the first and below
  /// the last.
  static const trim = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  static TextStyle _style(
    double size,
    int weight,
    double line, {
    double em = 0,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    height: line / size,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: em * size,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  static final largeTitle = _style(34, 700, 40, em: -0.022);
  static final title1 = _style(28, 700, 34, em: -0.019, tabular: true);
  static final title2 = _style(22, 700, 28, em: -0.015);
  static final title3 = _style(20, 600, 25, em: -0.01);
  static final headline = _style(17, 600, 22, em: -0.005);
  static final body = _style(17, 400, 22);
  static final subhead = _style(15, 400, 20);
  static final footnote = _style(13, 400, 18);
  static final caption = _style(12, 400, 16, em: 0.01);
  static final display = _style(64, 600, 72, em: -0.02, tabular: true);
  static final tabLabel = _style(10, 400, 12, em: 0.01);

  static TextStyle tabularOf(TextStyle s) =>
      s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static TextStyle weighted(TextStyle s, int weight) =>
      s.copyWith(fontWeight: FontWeight.values[weight ~/ 100 - 1]);
}

abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const x3 = 32.0;
  static const x4 = 48.0;
}

/// The corners: [md] for every control and [lg], the same, for every card,
/// group and photo; [xl] a sheet's top and the celebration card, [sm] a small
/// picture inside a card, [xs] chart marks. [control] is a button's shape.
abstract final class Radii {
  static const xs = 3.0;
  static const sm = 6.0;
  static const md = 12.0;
  static const lg = md;
  static const xl = 20.0;
  static const control = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(md)),
  );
}

/// Fixed sizes the shared controls are built to.
abstract final class Sizes {
  static const tapTarget = 44.0;

  /// Android's least touch target, for controls a first run meets and a
  /// [plainPill] there.
  static const touchTarget = 48.0;
  static const row = 52.0;

  /// The three button heights: the main action, any other, and one in place,
  /// which still takes a [tapTarget].
  static const pill = 52.0;
  static double get plainPill =>
      defaultTargetPlatform == TargetPlatform.android ? touchTarget : tapTarget;
  static const smallPill = 36.0;
  static const iconButton = 44.0;
  static const stepperButton = 64.0;
  static const trackButton = 64.0;
  static const trackRise = 2.0;

  /// The Track menu's bubbles, the glyph in each, and a Workout sub-bubble.
  static const bubble = 58.0;
  static const bubbleGlyph = 28.0;
  static const subBubble = 48.0;
  static const segment = 36.0;
  static const tabBar = 60.0;
  static const toggle = Size(51, 31);
  static const knob = 27.0;
  static const sliderKnob = 28.0;
  static const grabber = Size(36, 5);
  static const hairline = 1.0;
  static const focusRing = 2.0;
  static const icon = 20.0;
  static const tabIcon = 24.0;
  static const chevron = 16.0;
  static const smallGlyph = 18.0;
  static const buttonGlyph = 22.0;
  static const stepperGlyph = 24.0;
  static const tileGlyph = 40.0;

  /// The widest a QR code is drawn on the Account tab.
  static const passSquare = 200.0;

  /// The picture at the top of the Account tab.
  static const avatar = 44.0;
  static const glyphStroke = 2.0;
  static const knobInset = 2.0;
  static const tabGap = 2.0;
  static const chipPadding = 6.0;
  static const thumbGrab = 8.0;

  /// How far a finger moves before a wheel turns: Android's own slop, less
  /// than a page takes on iOS, so a wheel under the finger wins.
  static const wheelSlop = 8.0;

  /// How far a finger may stray while it holds a number still to turn it.
  static const wheelStill = 4.0;

  /// How far a finger moves to turn a number by one.
  static const wheelStop = 24.0;

  /// The least room between two numbers on a wheel, so the ones by the edge
  /// show past a thumb on the middle.
  static const wheelPitch = 40.0;

  /// How far outside a muscle a tap on the map still picks it.
  static const hitSlop = 12.0;

  /// The accent outline of a muscle an exercise helps, on the map and in
  /// its key.
  static const helpsStroke = 1.5;

  /// The camera button, the least a frame of the photo strip narrows to, and
  /// the least height the photo over it takes.
  static const shutter = 60.0;
  static const filmFrame = 26.0;
  static const filmPhoto = 200.0;
  static const keyDot = 10.0;
  static const spanMap = 340.0;
  static const liftMap = 260.0;

  /// Home's year chart: the smallest day cell before it scrolls, and the gap
  /// between cells.
  static const yearCell = 9.0;
  static const yearGap = 3.0;
}

abstract final class Shades {
  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);
  static const clear = Color(0x00000000);

  /// The window behind every screen, which a screen fading out shows.
  static const window = Color(0xFF1A1B26);
  static final pressedTint = withAlpha(black, 0.14);
}

abstract final class Elevation {
  static const bar = 4.0;
  static const knob = 3.0;
  static const callout = 8.0;
}

/// The floating tab bar's muted glass: a plain blur under a mostly
/// opaque tint, edged by a hairline.
abstract final class Glass {
  static const barBlurSigma = 20 * 0.57735 + 0.5;
  static const haloSigma = 4 * 0.57735 + 0.5;
  static const haloAlpha = 0.5;
  static const scrollEdge = 36.0;

  /// How far past the iPhone's own tab bar its shadow falls.
  static const shadowRoom = 24.0;

  /// How far in from its own sides that bar draws its glass.
  static const systemInset = 21.0;
}

/// [spring] from 0 to 1 as a curve over [settle], so a tween can follow it,
/// scaled to land on exactly 1 at [settle].
final class SpringCurve extends Curve {
  SpringCurve(SpringDescription spring, Duration settle)
    : _sim = SpringSimulation(spring, 0, 1, 0),
      _seconds = settle.inMicroseconds / Duration.microsecondsPerSecond {
    _end = _sim.x(_seconds);
  }

  final SpringSimulation _sim;
  final double _seconds;
  late final double _end;

  @override
  double transformInternal(double t) => _sim.x(t * _seconds) / _end;
}

/// [speed], cut so a critically damped [spring] started [offset] from its
/// end heads only toward it and comes to rest without passing it.
double landingSpeed(SpringDescription spring, double offset, double speed) {
  final most = -spring.damping / (2.0 * spring.mass) * offset;
  return offset > 0
      ? speed.clamp(most, 0)
      : offset < 0
      ? speed.clamp(0, most)
      : 0;
}

/// Whether a damped [spring] [offset] from its end at [speed] stays within
/// [tolerance] of it from now on: its energy can only fall.
bool springRests(
  SpringDescription spring,
  double offset,
  double speed,
  Tolerance tolerance,
) {
  final energy =
      spring.stiffness * offset * offset + spring.mass * speed * speed;
  return energy < spring.stiffness * tolerance.distance * tolerance.distance &&
      energy < spring.mass * tolerance.velocity * tolerance.velocity;
}

/// Every duration, curve and spring the app moves by. Read durations through
/// [Motion.of] so Android's Remove animations cuts them.
abstract final class Motion {
  /// DESIGN rule 3's spring. Its damping rounds just past critical, so
  /// Flutter runs it overdamped: no overshoot, settled in about 450 ms from
  /// rest.
  static final highlight = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 800,
    ratio: 1,
  );
  static const highlightSettle = Duration(milliseconds: 450);
  static final highlightCurve = SpringCurve(highlight, highlightSettle);
  static final follow = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1600,
    ratio: 0.7,
  );
  static const squashStiffness = 1500.0;
  static const squashDamping = 0.4;
  static const swellScale = 1.04;
  static final lift = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: 1,
  );
  static final swell = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 200,
    ratio: 1,
  );
  static final appear = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1500,
    ratio: 1,
  );

  /// A library figure easing between its row's still pose and its page's
  /// play.
  static final zoom = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 300,
    ratio: 1,
  );

  /// Swipeable pages settle on this, in about 200 ms.
  static final pages = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1500,
    ratio: 0.9,
  );
  static const pagesSettle = Duration(milliseconds: 200);

  /// A page that lands on the first or last page: critical, so it comes to
  /// rest on the edge instead of swinging past it.
  static final pagesEdge = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 1600,
    ratio: 1,
  );

  /// Logged water's drops falling from the cup into the day's ring, the
  /// moment they land, and the ring a reached goal sends out.
  static const pour = Duration(milliseconds: 620);
  static const pourLand = Duration(milliseconds: 330);
  static const pourGoal = Duration(milliseconds: 700);
  static final land = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 500,
    ratio: 0.6,
  );
  static const landSettle = Duration(milliseconds: 500);

  /// The empty cup filling to the logged amount, and emptying as its water
  /// pours into the ring.
  static const cupFill = Duration(milliseconds: 200);
  static const drain = Duration(milliseconds: 420);
  static final pagesCurve = SpringCurve(pages, pagesSettle);
  static final sheetSettle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: 1,
  );

  /// A number's box growing into its wheel, its way back once a number has
  /// landed, how long a set that scrolls is held before it turns, and the one
  /// showing of how it turns.
  static const wheelIn = Duration(milliseconds: 200);
  static const wheelOut = Duration(milliseconds: 240);
  static const wheelHold = Duration(milliseconds: 200);
  static const wheelHint = Duration(milliseconds: 2400);
  static const wheelHintWait = Duration(milliseconds: 700);

  /// DESIGN rule 4: two controls swapping in one place.
  static const fadeIn = Duration(milliseconds: 120);
  static const fadeOut = Duration(milliseconds: 80);

  /// The muscle map's span switch: a cross-fade with a blur of this radius.
  static const blurIn = Duration(milliseconds: 200);
  static const blurOut = Duration(milliseconds: 130);
  static const blurRadius = 8.0;

  /// The muscle map and its key easing from one view's colors to the next.
  static const recolor = Duration(milliseconds: 200);

  static const pressIn = Duration(milliseconds: 80);
  static const pressOut = Duration(milliseconds: 200);
  static const pressScale = 0.97;
  static const smallPressScale = 0.92;
  static const disabledOpacity = 0.4;

  static const sheetIn = Duration(milliseconds: 300);
  static const sheetOut = Duration(milliseconds: 200);
  static const scrimIn = Duration(milliseconds: 240);
  static const scrimOut = Duration(milliseconds: 160);
  static const sheetEase = Cubic(0.32, 0.72, 0, 1);

  static const undoFadeIn = Duration(milliseconds: 200);
  static const undoFadeOut = Duration(milliseconds: 160);

  static const toggle = Duration(milliseconds: 200);
  static const discloseIn = Duration(milliseconds: 260);
  static const discloseOut = Duration(milliseconds: 180);
  static const discloseFadeOut = Duration(milliseconds: 120);
  static const chevron = Duration(milliseconds: 220);

  /// The Track button's spring as it opens its menu, and the menu's close:
  /// the bubbles fall back into the button on [trackFall], an accelerating
  /// ease, in [trackClose] from the first to the last.
  static const overshoot = Cubic(0.34, 1.56, 0.64, 1);
  static const trackGrow = Duration(milliseconds: 320);
  static const trackClose = Duration(milliseconds: 200);
  static const trackFall = Cubic(0.3, 0, 1, 1);
  static const trackScale = 1.16;
  static const easeOutQuart = Cubic(0.25, 1, 0.5, 1);

  /// Each Track bubble's magnify under a held finger.
  static final magnify = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 520,
    ratio: 0.78,
  );

  /// Workout's three blooming out of it, and falling back into it, faster
  /// and with no overshoot.
  static final bloom = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: 0.62,
  );
  static final collapse = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 700,
    ratio: 1,
  );

  /// A page opened from the Track menu grows as a circle from its bubble,
  /// and Back shrinks it into the same point.
  static const rippleIn = Duration(milliseconds: 440);
  static const rippleOut = Duration(milliseconds: 320);
  static const rippleEase = Curves.easeOut;
  static const standard = Curves.fastOutSlowIn;

  static const longPress = Duration(milliseconds: 400);
  static const repeatAfter = Duration(milliseconds: 400);
  static const repeatEvery = Duration(milliseconds: 70);

  /// A held repeat speeds up to [repeatFast] after this many repeats, about
  /// a second.
  static const repeatFaster = 14;
  static const repeatFast = Duration(milliseconds: 35);
  static const once = Duration(milliseconds: 400);
  static const touchSlop = 8.0;

  static bool on(BuildContext context) =>
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  static Duration of(BuildContext context, Duration d) =>
      on(context) ? d : Duration.zero;
}

/// The palette and surface every widget below reads, through
/// [RepsilonTheme.of] and [RepsilonTheme.onSheetOf].
class RepsilonTheme extends InheritedWidget {
  const RepsilonTheme({
    super.key,
    required this.palette,
    this.onSheet = false,
    required super.child,
  });

  final Palette palette;
  final bool onSheet;

  static Palette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RepsilonTheme>()?.palette ??
      Palettes.fallback;

  static bool onSheetOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RepsilonTheme>()?.onSheet ??
      false;

  @override
  bool updateShouldNotify(RepsilonTheme old) =>
      old.palette != palette || old.onSheet != onSheet;
}
