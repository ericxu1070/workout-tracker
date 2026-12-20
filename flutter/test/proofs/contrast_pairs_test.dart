import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import 'vectors.dart';

typedef Pair = ({int fg, int bg, int tenths});

const _white = Color(0xFFFFFFFF);

/// Every text and mark the design asks to read, over what it sits on, in
/// every palette, at the ratio `contrast_test.dart` asks of it (in tenths):
/// the foreground composited over its background, as 24-bit sRGB.
Set<Pair> designPairs() {
  final out = <Pair>{};
  void add(Color fg, Color bg, double min) {
    expect(alphaOf(bg), 1.0);
    final solid = alphaOf(fg) < 1 ? over(fg, bg) : fg;
    out.add((
      fg: solid.toARGB32() & 0xffffff,
      bg: bg.toARGB32() & 0xffffff,
      tenths: (min * 10).round(),
    ));
  }

  for (final p in Palettes.all) {
    for (final s in p.surfaces) {
      for (final c in [p.fg, p.fg2, p.fg3, p.accent, p.red]) {
        add(c, s, 4.5);
      }
      final step = over(p.stepPill, s);
      add(p.fg, step, 4.5);
      add(p.accent, step, 3);
      add(p.fg, over(p.pill, s), 4.5);
    }
    final k = p.kinds;
    for (final c in [k.lift, k.cardio, k.stretch]) {
      add(c, p.bg, 3);
      add(c, p.elevated, 3);
      add(k.on, c, 4.5);
    }
    for (final c in p.heat) {
      add(c, p.bg, 3);
      add(c, p.elevated, 3);
    }
    final empty = over(p.fill, p.elevated);
    final y = p.year;
    for (final scale in [y.lift, y.stretch, y.cardio, y.all]) {
      for (final (i, c) in scale.indexed) {
        add(c, i == 0 ? empty : scale[i - 1], 1.3);
      }
      add(scale.last, empty, 4);
    }
    if (p.dark) add(p.muscle, p.bg, 3);
    add(p.onAccent, p.accent, 4.5);
    add(p.onRed, p.red, 4.5);
    for (final s in [p.bg, p.elevated]) {
      add(p.accent, over(p.fillPressed, s), 3);
      add(p.fg2, s, 3);
      add(p.fg3, s, 3);
      add(p.red, over(withAlpha(p.red, 0.18), s), 3);
      add(p.thumbRinged ? p.fg3 : _white, s, 3);
      final bar = over(p.bar, s);
      add(p.fg2, bar, 4.5);
      add(p.fg, over(p.pill, bar), 4.5);
    }
    add(p.thumbRing, over(p.fill, p.bg), 3);
  }
  return out;
}

String _hex(int c) => '0x${c.toRadixString(16).toUpperCase().padLeft(6, '0')}';

final _entry = RegExp(r'\((0x[0-9A-F]{6}), (0x[0-9A-F]{6}), (\d+)\)');

void main() {
  test('the pairs Lean proves are the pairs the design asks to read', () {
    final lean = {
      for (final m in _entry.allMatches(
        File('../proofs/RepsilonProofs/Design/Pairs.lean').readAsStringSync(),
      ))
        (fg: int.parse(m[1]!), bg: int.parse(m[2]!), tenths: int.parse(m[3]!)),
    };
    final dart = designPairs();
    final sorted = dart.toList()
      ..sort(
        (a, b) => a.fg != b.fg
            ? a.fg - b.fg
            : a.bg != b.bg
            ? a.bg - b.bg
            : a.tenths - b.tenths,
      );
    expect(
      lean,
      dart,
      reason: [
        for (final p in sorted) '  (${_hex(p.fg)}, ${_hex(p.bg)}, ${p.tenths})',
      ].join(',\n'),
    );
  });

  test(
    'the luminance of every 8-bit channel lies in the bounds Lean proved',
    () {
      final v = leanVectors('contrast');
      final scale = v['scale']! as int;
      final rows = (v['chan']! as List).cast<List<Object?>>();
      expect(rows, hasLength(256));
      for (final [c as int, lo as int, hi as int] in rows) {
        final l = lum(Color(0xFF000000 | c << 16 | c << 8 | c));
        expect(l, greaterThanOrEqualTo(lo / scale - 1e-6), reason: '$c');
        expect(l, lessThanOrEqualTo(hi / scale + 1e-6), reason: '$c');
      }
    },
  );
}
