import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

void main() {
  for (final dark in [false, true]) {
    test(
      'every two ${dark ? 'Dark' : 'Light'} swatches differ by 0.1 in Oklab, '
      'five times a just visible step',
      () {
        Color dot(Tint t) => swatchOf(t, Palettes.of(dark, t)).dot;
        for (final a in Tint.values) {
          for (final b in Tint.values.skip(a.index + 1)) {
            expect(
              oklabDistance(dot(a), dot(b)),
              greaterThanOrEqualTo(0.1),
              reason: '${a.label} and ${b.label}',
            );
          }
        }
      },
    );
  }
}
