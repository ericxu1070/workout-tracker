import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import 'flow_test.dart' show named, start;
import 'harness.dart';

List<String> chosen(WidgetTester tester) => [
  for (final c in tester.widgetList<FilterChip>(find.byType(FilterChip)))
    if (c.selected) c.text,
];

List<String> listed(WidgetTester tester) => [
  for (final t in tester.widgetList<Txt>(
    find.descendant(of: find.byType(Suggestions), matching: find.byType(Txt)),
  ))
    t.text,
];

void main() {
  testWidgets('swap.filter: the sheet opens on the swapped exercise\'s '
      'muscles as solid small-radius chips beside the day\'s; a chip adds or '
      'drops a muscle, Show all exercises clears them, and the next open '
      'starts over', (tester) async {
    final h = gzclp();
    await start(tester, h);
    await tapText(tester, 'Swap');
    expect(chosen(tester), ['Quads', 'Glutes']);
    expect(listed(tester), contains('Leg press'));
    expect(listed(tester), isNot(contains('Bench press')));
    expect(listed(tester), isNot(contains('Squat')));
    final chip = tester.widget<Pressable>(
      find.descendant(
        of: find.widgetWithText(FilterChip, 'Quads'),
        matching: find.byType(Pressable),
      ),
    );
    expect(
      chip.shape,
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
    );

    await tapText(tester, 'Chest');
    expect(chosen(tester), ['Quads', 'Glutes', 'Chest']);
    expect(listed(tester), containsAll(['Bench press', 'Leg press']));
    expect(
      listed(tester).indexOf('Leg press'),
      lessThan(listed(tester).indexOf('Bench press')),
    );
    await tapText(tester, 'Quads');
    await tapText(tester, 'Glutes');
    expect(chosen(tester), ['Chest']);
    expect(listed(tester), isNot(contains('Leg press')));

    await tapText(tester, 'Show all exercises');
    expect(chosen(tester), isEmpty);
    expect(find.text('Show all exercises'), findsNothing);
    expect(listed(tester), containsAll(['Bench press', 'Lat pulldown']));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapText(tester, 'Swap');
    expect(chosen(tester), ['Quads', 'Glutes']);
    await close(tester);
  });

  testWidgets('swap.filter: a listed exercise swaps in for this workout', (
    tester,
  ) async {
    final h = gzclp();
    await start(tester, h);
    final squat = named(h, 'Squat');
    await tapText(tester, 'Swap');
    final want = lines(Commands.swap(h.state, squat, 'Leg press'));
    await guard(tester);
    await tapText(tester, 'Leg press');
    expect(h.batches.last, want);
    await close(tester);
  });

  testWidgets('swap.filter: the muscles are one row that scrolls sideways to '
      'its last chip, at 320 dp and twice the text too', (tester) async {
    for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0)]) {
      final h = gzclp();
      h.seed(Commands.start(h.state, h.clock));
      await open(tester, h, width: width, scale: scale);
      await tapText(tester, 'Swap');
      final chips = find.byType(FilterChip);
      final tops = {
        for (final e in chips.evaluate())
          tester.getCenter(find.byWidget(e.widget)).dy,
      };
      expect(chips, findsAtLeast(3));
      expect(tops, hasLength(1), reason: '$width dp, ${scale}x');
      final all = find.text('Show all exercises');
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      expect(tester.getRect(all).right, lessThanOrEqualTo(width));
      expect(
        tester.getCenter(all).dy,
        closeTo(tester.getCenter(chips.first).dy, 1),
      );
      await close(tester);
    }
  });
}
