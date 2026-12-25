import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/components.dart';

import 'harness.dart';

void main() {
  testWidgets('until the meal photos are read, Home shows no streak and no '
      'meal count, and nothing moves when they are', (tester) async {
    addTearDown(tester.view.reset);
    final eaten = [for (var i = 0; i < 40; i++) now.minusDays(i)];
    final moved = <String>[];
    for (var width = 320; width <= 440; width += 8) {
      for (final scale in [1.0, 1.2, 1.4, 1.6, 1.8, 2.0]) {
        tester.view
          ..devicePixelRatio = 2
          ..physicalSize = Size(width * 2, 6000);
        Future<List<Rect>> lay(List<Stamp>? meals, List<Stamp> last) async {
          await tester.pumpWidget(
            home(
              demo,
              width: width.toDouble(),
              scale: scale,
              meals: meals,
              lastMeals: last,
            ),
          );
          return [
            for (final e in find.byType(GroupHeader).evaluate())
              tester.getRect(find.byWidget(e.widget)),
            for (final e in find.byType(GroupRow).evaluate())
              tester.getRect(find.byWidget(e.widget)),
          ];
        }

        for (final meals in [const <Stamp>[], eaten]) {
          final before = await lay(null, meals);
          for (final words in ['streak', 'meal']) {
            expect(
              find.textContaining(words).hitTestable(),
              findsNothing,
              reason: words,
            );
            expect(find.semantics.byLabel(RegExp(words)), findsNothing);
          }

          if ('${await lay(meals, meals)}' != '$before') {
            moved.add('$width dp at $scale, ${meals.length} meals');
          }
        }
      }
    }
    expect(moved, isEmpty);
  });
}
