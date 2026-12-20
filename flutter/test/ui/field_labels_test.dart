import 'dart:ui' show Tristate;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';

import 'controls_test.dart' show host;

void main() {
  testWidgets('the focusable node of a number and a search field is named', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        Column(
          children: [
            NumberField('', (_) {}, label: 'Squat 5-rep max'),
            SearchField('', (_) {}),
          ],
        ),
      ),
    );
    for (final name in ['Squat 5-rep max', 'Search exercises']) {
      final node = tester
          .getSemantics(find.bySemanticsLabel(name))
          .getSemanticsData();
      expect(
        node.flagsCollection.isFocused != Tristate.none,
        isTrue,
        reason: name,
      );
    }
    semantics.dispose();
  });
}
