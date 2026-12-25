import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

void main() {
  test('a field outline and a gray icon read at 3:1 on every surface of every theme', () {
    for (final p in Palettes.all) {
      for (final s in [
        ...p.surfaces,
        over(p.stepPill, p.bg),
        over(p.stepPill, p.elevated),
      ]) {
        expect(contrast(over(p.edge, s), s), greaterThanOrEqualTo(3.0));
        expect(contrast(p.fg2, s), greaterThanOrEqualTo(3.0));
      }
      expect(contrast(p.bg, p.fg), greaterThanOrEqualTo(4.5));
    }
  });
}
