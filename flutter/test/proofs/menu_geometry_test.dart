import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/track_menu.dart';

import 'vectors.dart';

double q(Object? v) {
  final [num n, num d] = v! as List;
  return n / d;
}

Rect box(Object? v) {
  final [l, t, r, b] = v! as List;
  return Rect.fromLTRB(q(l), q(t), q(r), q(b));
}

void main() {
  final v = leanVectors('menu_geometry');

  test('a finger catches the bubble Lean says, at the edge, at the edge '
      'plus 12 dp, on ties and at every held bubble', () {
    final catches = v['catch']! as Map;
    final layouts = [
      for (final l in (catches['layouts']! as List).cast<List>())
        [
          for (final [int x, int y, int e] in l.cast<List>())
            (Offset(x.toDouble(), y.toDouble()), e.toDouble()),
        ],
    ];
    final cases = (catches['cases']! as List).cast<List>();
    for (final [int n, bool bloomed, int held, int x, int y, int want]
        in cases) {
      final l = layouts[n];
      expect(
        trackCaught(
          [for (final s in l) s.$1],
          [for (final s in l) s.$2],
          [for (var i = 0; i < l.length; i++) i < 5 || bloomed],
          held < 0 ? null : held,
          Offset(x.toDouble(), y.toDouble()),
        ),
        want < 0 ? null : want,
        reason: '$n $bloomed $held ($x, $y)',
      );
    }
    expect(cases.length, greaterThan(9000));
  });

  test('a bubble\'s egg and how far it reaches down are Lean\'s', () {
    final eggs = (v['egg']! as List).cast<List>();
    for (final c in eggs) {
      final [r, below, m, dx, dy, l, aty, back, front, b, gx, gy, s] = [
        for (final x in c) q(x),
      ];
      final e = trackEgg(r, below, m, Offset(dx, dy), l);
      final why = '$c';
      expect(e.at.dx, 0, reason: why);
      expect(e.at.dy, closeTo(aty, 1e-9), reason: why);
      expect(e.dir, Offset(dx, dy), reason: why);
      expect(e.back, closeTo(back, 1e-9), reason: why);
      expect(e.front, closeTo(front, 1e-9), reason: why);
      expect(e.b, closeTo(b, 1e-9), reason: why);
      expect(e.glyph.dx, closeTo(gx, 1e-9), reason: why);
      expect(e.glyph.dy, closeTo(gy, 1e-9), reason: why);
      expect(
        trackDrop(r, e),
        closeTo(math.max(0, aty + math.sqrt(s) - r), 1e-9),
        reason: why,
      );
    }
    expect(eggs.length, 2240);
  });

  test('a lean stops where Lean\'s bisection stops: never over the finger, '
      'and its caption kept in its room', () {
    final cases = (v['most']! as List).cast<List>();
    for (final c in cases) {
      final [r, below, m, dx, dy, len] = [for (final x in c.take(6)) q(x)];
      final f = c[6] as List?;
      expect(
        trackMost(
          r: r,
          below: below,
          m: m,
          dir: Offset(dx, dy),
          len: len,
          finger: f == null ? null : Offset(q(f[0]), q(f[1])),
        ),
        closeTo(q(c[7]), 1e-12),
        reason: '$c',
      );
    }
    expect(cases.length, greaterThan(2000));
  });

  test('a caption\'s room down is Lean\'s', () {
    final cases = (v['room']! as List).cast<List>();
    for (final [c, line, others, want] in cases) {
      expect(
        trackRoom(box(c), q(line), [for (final o in others as List) box(o)]),
        q(want),
        reason: '$c $line $others',
      );
    }
    expect(cases.length, 1500);
  });
}
