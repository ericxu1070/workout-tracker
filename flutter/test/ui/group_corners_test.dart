import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'controls_test.dart' show host, size;

void main() {
  testWidgets('a one-row group is a rounded card, never a capsule (ADR 68)', (
    tester,
  ) async {
    await size(tester, 360, 800);
    final row = GroupRow(
      first: true,
      children: [Txt('Edit gym pass', TextStyles.body)],
    );
    for (final (name, group) in [
      ('Group', Group(children: [row])),
      ('GroupSlice', GroupSlice(0, 1, child: row)),
    ]) {
      await tester.pumpWidget(
        host(Column(children: [SizedBox(width: 360, child: group)])),
      );
      final clip = find.descendant(
        of: find.byType(group.runtimeType),
        matching: find.byType(ClipRRect),
      );
      final height = tester.getSize(clip.first).height;
      final corners = tester
          .widget<ClipRRect>(clip.first)
          .borderRadius
          .resolve(TextDirection.ltr);
      expect(height, Sizes.row, reason: name);
      for (final r in [
        corners.topLeft,
        corners.topRight,
        corners.bottomLeft,
        corners.bottomRight,
      ]) {
        expect(r.x, lessThan(height / 2), reason: name);
        expect(r.x, Radii.lg, reason: name);
      }
    }
  });
}
