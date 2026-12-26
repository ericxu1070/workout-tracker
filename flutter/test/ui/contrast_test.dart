import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/muscle_map.dart';
import 'package:repsilon/ui/theme.dart';

void check(Palette p, String what, Color fg, Color bg, double min) {
  final solid = alphaOf(fg) < 1 ? over(fg, bg) : fg;
  final c = contrast(solid, bg);
  expect(
    c,
    greaterThanOrEqualTo(min),
    reason: '${p.id} $what ${c.toStringAsFixed(2)} < $min',
  );
}

const white = Color(0xFFFFFFFF);

void main() {
  final themes = Palettes.all;

  test('covers every mode and tint', () => expect(themes, hasLength(6)));

  test('text reads at 4.5:1 on every surface', () {
    for (final p in themes) {
      for (final (i, s) in p.surfaces.indexed) {
        for (final (name, c) in [
          ('fg', p.fg),
          ('fg2', p.fg2),
          ('fg3', p.fg3),
          ('accent', p.accent),
          ('red', p.red),
        ]) {
          check(p, '$name on surface $i', c, s, 4.5);
        }
      }
    }
  });

  test('history.week.kind-colors: each kind mark clears 3:1 on page and '
      'card, and lifting is the accent', () {
    for (final p in themes) {
      final k = p.kinds;
      expect(k.lift, p.accent, reason: p.id);
      for (final (name, c) in [
        ('lift', k.lift),
        ('cardio', k.cardio),
        ('stretch', k.stretch),
      ]) {
        check(p, '$name on page', c, p.bg, 3);
        check(p, '$name on card', c, p.elevated, 3);
      }
    }
  });

  test('the heat scale runs green, yellow, orange, red, each stop 3:1 on the '
      'page and the card, yellow at half', () {
    for (final p in themes) {
      expect(p.heat, hasLength(4), reason: p.id);
      for (final (i, c) in p.heat.indexed) {
        check(p, 'heat $i on page', c, p.bg, 3);
        check(p, 'heat $i on card', c, p.elevated, 3);
      }
      expect(heatFill(p, 0), p.heat[0], reason: p.id);
      expect(heatFill(p, 0.5), p.heat[1], reason: p.id);
      expect(heatFill(p, 0.75), p.heat[2], reason: p.id);
      expect(heatFill(p, 1), p.heat[3], reason: p.id);
      expect(heatFill(p, 2), p.heat[3], reason: p.id);
    }
  });

  test('each year chart scale steps at least 1.3:1 from the empty cell and '
      'from the shade before, to at least 4:1, Workouts ending on the accent '
      'and each scale on a hue of its own', () {
    for (final p in themes) {
      final empty = over(p.fill, p.elevated);
      final y = p.year;
      expect(y.lift.last, p.accent, reason: p.id);
      for (final (name, scale) in [
        ('lift', y.lift),
        ('stretch', y.stretch),
        ('cardio', y.cardio),
        ('all', y.all),
      ]) {
        expect(scale, hasLength(yearShadeCount), reason: '${p.id} $name');
        for (final (i, c) in scale.indexed) {
          check(
            p,
            '$name $i on the shade before',
            c,
            i == 0 ? empty : scale[i - 1],
            1.3,
          );
        }
        check(p, '$name deepest on the empty cell', scale.last, empty, 4);
      }
      final ends = [y.lift.last, y.stretch.last, y.cardio.last, y.all.last];
      for (final (i, x) in ends.indexed) {
        for (final z in ends.skip(i + 1)) {
          expect(
            hueGap(hueOf(x), hueOf(z)),
            greaterThanOrEqualTo(yearHueGap - 5),
            reason: '${p.id} deepest shade $i',
          );
        }
      }
    }
  });

  test('untrained muscles stand off a dark page', () {
    for (final p in themes.where((p) => p.dark)) {
      check(p, 'untrained muscle', p.muscle, p.bg, 3);
    }
  });

  test('text reads on filled controls', () {
    for (final p in themes) {
      check(p, 'onAccent on accent', p.onAccent, p.accent, 4.5);
      check(p, 'onRed on red', p.onRed, p.red, 4.5);
    }
  });

  test('the current set reads on its pill', () {
    for (final p in themes) {
      expect(p.stepPill, isNot(p.fill), reason: p.id);
      for (final s in p.surfaces) {
        final pill = over(p.stepPill, s);
        check(p, 'fg on the step pill', p.fg, pill, 4.5);
        check(p, 'accent ring on the step pill', p.accent, pill, 3);
      }
    }
  });

  test('a trained day is a light tint its number reads on', () {
    for (final p in themes) {
      final day = over(p.trained, p.elevated);
      check(p, 'day number on a trained day', p.onTrained, day, 4.5);
      check(p, 'ring of today on the card', p.accent, p.elevated, 3);
      check(p, 'step number on its disc', p.onAccent, p.accent, 4.5);
      if (p.dark) {
        check(p, 'trained day on the card', day, p.elevated, 4.5);
        expect(
          day.computeLuminance(),
          greaterThan(p.accent.computeLuminance() * 1.25),
          reason: '${p.id}: a trained day is lighter than the accent',
        );
      }
    }
  });

  test('control states and chart marks clear 3:1', () {
    for (final p in themes) {
      for (final s in [p.bg, p.elevated]) {
        check(p, 'accent vs track', p.accent, over(p.fillPressed, s), 3);
        check(p, 'fg2 chart series', p.fg2, s, 3);
        check(p, 'fg3 chevron and bar', p.fg3, s, 3);
        check(
          p,
          'red check on its tint',
          p.red,
          over(withAlpha(p.red, 0.18), s),
          3,
        );
        check(p, 'slider knob edge', p.thumbRinged ? p.fg3 : white, s, 3);
      }
    }
  });

  test('the segmented thumb ring clears 3:1 on its track', () {
    for (final p in themes) {
      final track = over(p.fill, p.bg);
      check(p, 'thumb ring', p.thumbRing, track, 3);
    }
  });

  test('the resting pill is neutral and the current segment reads on it', () {
    for (final p in themes) {
      expect(withAlpha(p.fg, alphaOf(p.pill)), p.pill, reason: p.id);
      expect(alphaOf(p.pill), inInclusiveRange(0.055, 0.125), reason: p.id);
      for (final (i, s) in p.surfaces.indexed) {
        check(
          p,
          'fg on the resting pill over surface $i',
          p.fg,
          over(p.pill, s),
          4.5,
        );
      }
    }
  });

  test(
    'the tab bar is see-through and its labels read over the page and cards',
    () {
      for (final p in themes) {
        expect(
          alphaOf(p.bar),
          greaterThanOrEqualTo(clearestBar / 100),
          reason: p.id,
        );
        expect(withAlpha(p.bg, alphaOf(p.bar)), p.bar, reason: p.id);
        for (final u in [p.bg, p.elevated]) {
          final s = over(p.bar, u);
          check(p, 'tab label on the bar', p.fg2, s, 4.5);
          check(p, 'current tab on its pill', p.fg, over(p.pill, s), 4.5);
        }
      }
    },
  );

  test('tertiary text is the faintest that reads', () {
    for (final p in themes) {
      bool reads(int a) => p.surfaces.every(
        (s) => contrast(over(withAlpha(p.fg, a / 100), s), s) >= 4.5,
      );
      final scanned = [for (var a = 42; a <= 100; a++) a]
          .firstWhere(reads, orElse: () => 100);
      expect(alphaOf(p.fg3), closeTo(scanned / 100, 1 / 255), reason: p.id);
    }
  });

  test('kind marks stand apart in every theme', () {
    for (final p in themes) {
      final k = p.kinds;
      final hues = [k.lift, k.cardio, k.stretch];
      for (final (i, a) in hues.indexed) {
        for (final b in hues.skip(i + 1)) {
          expect(oklabDistance(a, b), greaterThan(0.18), reason: p.id);
        }
      }
      for (final c in hues) {
        for (final s in [p.bg, p.elevated]) {
          check(p, 'kind mark on surface', c, s, 3);
        }
      }
    }
  });
}
