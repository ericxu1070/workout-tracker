import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';

Widget _page(Alignment at, List<String> picked) {
  final p = darkLook;
  return WidgetsApp(
    color: p.accent,
    builder: (context, _) => RepsilonTheme(
      palette: p,
      child: DefaultTextStyle(
        style: TextStyles.body.copyWith(color: p.fg),
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (_) => ColoredBox(
                color: p.bg,
                child: Align(
                  alignment: at,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Dropdown(
                      label: 'Sort',
                      text: 'Newest',
                      options: const [('new', 'Newest'), ('old', 'Oldest')],
                      selected: 'new',
                      onPick: picked.add,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Newest'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a dropdown near the top drops its menu below the chip, at '
      'the chip\'s edge', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(_page(Alignment.topLeft, picked));
    final chip = tester.getRect(find.text('Newest'));
    await _open(tester);
    final oldest = tester.getRect(find.text('Oldest'));
    expect(oldest.top, greaterThan(chip.bottom));
    expect(find.text('Newest'), findsNWidgets(2));
    await tester.tap(find.text('Oldest'));
    await tester.pumpAndSettle();
    expect(picked, ['old']);
    expect(find.text('Oldest'), findsNothing);
  });

  testWidgets('a dropdown near the bottom opens its menu above the chip, and '
      'a tap outside closes it with no pick', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(_page(Alignment.bottomRight, picked));
    final chip = tester.getRect(find.text('Newest'));
    await _open(tester);
    final oldest = tester.getRect(find.text('Oldest'));
    expect(oldest.bottom, lessThan(chip.top));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Sort: Newest')),
      matchesSemantics(
        label: 'Sort: Newest',
        isButton: true,
        hasExpandedState: true,
        isExpanded: true,
        hasTapAction: true,
      ),
    );
    await tester.tapAt(const Offset(100, 100));
    await tester.pumpAndSettle();
    expect(find.text('Oldest'), findsNothing);
    expect(picked, isEmpty);
  });
}
