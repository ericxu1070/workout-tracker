import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

String _hex(Color c) =>
    c.toARGB32().toRadixString(16).toUpperCase().padLeft(8, '0');

Map<String, Object?> _tokens(Palette p) => {
  'name': p.name,
  'dark': p.dark,
  'bg': _hex(p.bg),
  'elevated': _hex(p.elevated),
  'fg': _hex(p.fg),
  'fg2': _hex(p.fg2),
  'fg3': _hex(p.fg3),
  'accent': _hex(p.accent),
  'onAccent': _hex(p.onAccent),
  'red': _hex(p.red),
  'onRed': _hex(p.onRed),
  'separator': _hex(p.separator),
  'fill': _hex(p.fill),
  'fillPressed': _hex(p.fillPressed),
  'scrim': _hex(p.scrim),
  'pill': _hex(p.pill),
  'stepPill': _hex(p.stepPill),
  'bar': _hex(p.bar),
  'muscle': _hex(p.muscle),
  'thumbRing': _hex(p.thumbRing),
  'thumbRinged': p.thumbRinged,
  'kinds': [
    for (final c in [p.kinds.cardio, p.kinds.stretch]) _hex(c),
  ],
  'surfaces': [for (final s in p.surfaces) _hex(s)],
};

/// The Kotlin tints this app no longer has.
const _removed = {'blue', 'purple', 'pink', 'orange', 'green', 'teal'};

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/cases/palettes.json').readAsStringSync(),
  ) as List<Object?>).cast<Map<String, Object?>>();

  final kept = [
    for (final c in cases)
      if (!_removed.contains(
        ((c['in'] as Map)['id'] as String).split('-').last,
      ))
        c,
  ];

  test(
    'the palettes are Iris, Azure (Kotlin\'s Graphite) and Pine, in order',
    () {
      expect(
        [for (final p in Palettes.all) p.id],
        [
          'dark-iris',
          'light-iris',
          for (final c in kept) (c['in'] as Map)['id'],
          'dark-pine',
          'light-pine',
        ],
      );
    },
  );

  for (final c in kept) {
    final id = (c['in'] as Map)['id'] as String;
    test('$id has every Kotlin token, ARGB for ARGB, but the muted tab bar '
        '(ADR 42) and lifting on the accent', () {
      final p = Palettes.all.firstWhere((p) => p.id == id);
      final kotlin = {...c['out']! as Map<String, Object?>};
      expect(alphaOf(p.bar), greaterThanOrEqualTo(clearestBar / 100));
      expect(
        _hex(withAlpha(p.bar, 1)),
        (kotlin.remove('bar')! as String).replaceRange(0, 2, 'FF'),
      );
      kotlin['kinds'] = (kotlin['kinds']! as List).sublist(1, 3);
      expect(_tokens(p)..remove('bar'), kotlin);
    });
  }
}
