import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/ladders.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/descriptions.dart';

import '../history/fixtures.dart';
import 'exercises_test.dart' show liftOf;

void main() {
  test('lift.how-to: every description splits into 2 to 4 sentences that '
      'end in their punctuation and join back to the text', () {
    final ids = {
      for (final m in Catalog.all) m.id,
      for (final l in Ladders.all) ...l,
    };
    final described = [
      for (final id in ids)
        if (Descriptions.of(id) case final t?) (id, t),
    ];
    expect(described, isNotEmpty);
    for (final (id, text) in described) {
      final steps = Descriptions.steps(text);
      expect(steps.length, inInclusiveRange(2, 4), reason: id);
      for (final s in steps) {
        expect(s.trim(), s, reason: id);
        expect(s, matches(RegExp(r'^[A-Z].*[.!?]$')), reason: id);
      }
      expect(steps.join(' '), text, reason: id);
    }
  });

  test('lift.how-to: a variant adds its line as one more step', () {
    final base = Descriptions.steps(Descriptions.of('pull_up')!);
    final variant = Descriptions.steps(Descriptions.of('assisted_pull_up')!);
    expect(variant.take(base.length), base);
    expect(variant.length, base.length + 1);
  });

  for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0)]) {
    testWidgets('lift.how-to at $width dp and ${scale * 100}% text: the '
        'ladder after the steps sits at one height on every step of the '
        'ladder', (tester) async {
      surface(tester, width, 6000);
      final tops = <String, double>{};
      for (final id in Ladders.all.firstWhere((l) => l.length >= 10)) {
        await tester.pumpWidget(
          app(liftOf(recorder(), id), width: width, scale: scale),
        );
        await tester.pumpAndSettle();
        tops[id] = tester.getTopLeft(find.text('Learn in this order')).dy;
      }
      expect(tops.values.toSet(), hasLength(1), reason: '$tops');
    });
  }

  testWidgets('lift.how-to: each step reads as "Step N of M" and its '
      'sentence, in order', (tester) async {
    final semantics = tester.ensureSemantics();
    surface(tester, 360, 2400);
    await tester.pumpWidget(app(liftOf(recorder(), 'assisted_pull_up')));
    await tester.pumpAndSettle();
    final steps = Descriptions.steps(Descriptions.of('assisted_pull_up')!);
    final read = [
      for (final n in tester.semantics.simulatedAccessibilityTraversal())
        if (n.label.startsWith('Step ')) n.label,
    ];
    expect(read, [
      for (final (i, s) in steps.indexed) 'Step ${i + 1} of 4\n$s',
    ]);
    semantics.dispose();
  });
}
