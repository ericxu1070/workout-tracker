import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import 'lean_constants_test.dart' show leanConstants;

List<double> _type(TextStyle s) => [
  s.fontSize!,
  s.fontWeight!.value.toDouble(),
  (s.height! * s.fontSize!).roundToDouble(),
];

final Map<String, List<num>> dartTokens = {
  'space': [
    Space.xs,
    Space.sm,
    Space.md,
    Space.lg,
    Space.xl,
    Space.xxl,
    Space.x3,
    Space.x4,
  ],
  'radii': [Radii.xs, Radii.sm, Radii.md, Radii.lg, Radii.xl],
  'typeLadder': [
    for (final s in [
      TextStyles.largeTitle,
      TextStyles.title1,
      TextStyles.title2,
      TextStyles.title3,
      TextStyles.headline,
      TextStyles.body,
      TextStyles.subhead,
      TextStyles.footnote,
      TextStyles.caption,
    ])
      ..._type(s),
  ],
  'displayType': _type(TextStyles.display),
  'tabLabelType': _type(TextStyles.tabLabel),
  'tapTarget': [Sizes.tapTarget],
  'controlHeights': [
    Sizes.tapTarget,
    Sizes.row,
    Sizes.pill,
    Sizes.smallPill,
    Sizes.iconButton,
  ],
};

void main() {
  final lean = leanConstants(
    File('../proofs/RepsilonProofs/Design/Tokens.lean').readAsStringSync(),
  );

  test('Lean and the theme state the same tokens', () {
    expect(lean.keys.toSet(), dartTokens.keys.toSet());
  });

  for (final MapEntry(key: name, value: dart) in dartTokens.entries) {
    test('$name in Lean equals the theme', () {
      expect(lean[name], [for (final v in dart) v.toDouble()]);
    });
  }

  test('the radii Lean proves rise are the ladder DESIGN.md lists', () {
    final table = {
      for (final m in RegExp(
        r'^\| `Radii\.(\w+)` \| (\d+) \|',
        multiLine: true,
      ).allMatches(File('../DESIGN.md').readAsStringSync()))
        m[1]!: double.parse(m[2]!),
    };
    expect([
      for (final k in ['xs', 'sm', 'md', 'lg', 'xl']) table[k],
    ], lean['radii']);
  });
}
