import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';

import 'controls_test.dart' show host, size;

Widget page({String title = 'Water', VoidCallback? back, VoidCallback? edit}) =>
    PageFrame(
      key: const PageStorageKey('page'),
      children: [
        NavRow(
          onBack: back,
          trailing: edit == null ? null : IconButton(Glyph.plus, 'Add', edit),
        ),
        PageTitle(title, header: true),
        const SizedBox(height: 350),
        const SizedBox(height: 52, key: ValueKey('row')),
        const SizedBox(height: 2000),
      ],
    );

final inline = find.byWidgetPredicate(
  (w) => w is Txt && w.text == 'Water' && w.style == TextStyles.headline,
);
final fade = find
    .ancestor(of: inline, matching: find.byType(FadeTransition))
    .first;
ScrollPosition scroll(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

void main() {
  testWidgets(
    'a rebuilt page updates its inline title after the large title is discarded',
    (tester) async {
      await tester.pumpWidget(host(page()));
      scroll(tester).jumpTo(950);
      await tester.pumpAndSettle();
      final large = find.byWidgetPredicate(
        (w) => w is Txt && w.style == TextStyles.largeTitle,
        skipOffstage: false,
      );
      expect(large, findsNothing);
      expect(inline, findsOneWidget);
      await tester.pumpWidget(host(page(title: 'Cardio')));
      expect(scroll(tester).pixels, 950);
      expect(large, findsNothing);
      expect(inline, findsNothing);
      expect(find.text('Cardio'), findsOneWidget);
    },
  );

  testWidgets('shell.inline-title leaves a revealed control below the bar', (
    tester,
  ) async {
    await size(tester, 320, 600);
    tester.view.padding = FakeViewPadding(top: 24);
    await tester.pumpWidget(host(page(), scale: 2));
    final row = find.byKey(const ValueKey('row'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(inline, findsOneWidget);
    expect(tester.getTopLeft(row).dy, 24 + 44);
    tester.view.physicalSize = const Size(320, 3000);
    await tester.pump();
    await tester.pump();
    expect(scroll(tester).pixels, 0);
    expect(inline, findsNothing);
  });

  testWidgets(
    'shell.inline-title fades both ways only past the measured bottom',
    (tester) async {
      await size(tester, 320, 600);
      tester.view.padding = FakeViewPadding(top: 24);
      await tester.pumpWidget(host(page(), scale: 2));
      final edge = tester.getBottomLeft(find.text('Water')).dy - 24 - 44;
      scroll(tester).jumpTo(edge);
      await tester.pumpAndSettle();
      expect(inline, findsNothing);
      scroll(tester).jumpTo(edge + 1);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        closeTo(.594, .005),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(inline), const Offset(160, 46));
      expect(
        tester.getRect(find.byType(Hairline)),
        const Rect.fromLTWH(0, 68, 320, 1),
      );
      expect(find.bySemanticsLabel('Back'), findsNothing);
      scroll(tester).jumpTo(edge);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        closeTo(.406, .005),
      );
      await tester.pumpAndSettle();
      expect(inline, findsNothing);
    },
  );

  testWidgets(
    'shell.nav-row hands Back to the inline bar and keeps Add in the row',
    (tester) async {
      await size(tester, 320, 600);
      var backs = 0;
      var adds = 0;
      await tester.pumpWidget(
        host(
          page(back: () => backs++, edit: () => adds++),
          scale: 2,
          still: true,
        ),
      );
      final back = find.bySemanticsLabel('Back');
      final add = find.bySemanticsLabel('Add');
      expect(tester.getSize(find.byType(NavRow)).height, 52);
      expect(tester.getRect(back), const Rect.fromLTWH(16, 6, 44, 44));
      expect(
        tester.widget<IconButton>(find.byType(IconButton).first).glyph,
        Glyph.chevronLeft,
      );
      expect(tester.getRect(add).right, 304);
      await tester.tap(add);
      expect(adds, 1);
      await tester.tap(back);
      expect(backs, 1);
      scroll(tester).jumpTo(140);
      await tester.pumpAndSettle();
      expect(inline, findsOneWidget);
      expect(tester.getCenter(inline), const Offset(160, 22));
      expect(back, findsOneWidget);
      expect(tester.getRect(back), const Rect.fromLTWH(16, 0, 44, 44));
      expect(
        find.descendant(of: find.byType(NavRow), matching: back),
        findsNothing,
      );
      final buttons = find.byType(IconButton, skipOffstage: false);
      expect(buttons, findsNWidgets(3));
      expect(
        tester
            .element(buttons.first)
            .findAncestorWidgetOfExactType<ExcludeSemantics>()
            ?.excluding,
        isTrue,
      );
      await tester.tap(back);
      expect(backs, 2);
      scroll(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(NavRow), matching: back),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'shell.inline-title returns fully visible on the first restored frame',
    (tester) async {
      final bucket = PageStorageBucket();
      Widget show(Widget child) =>
          host(PageStorage(bucket: bucket, child: child));
      await tester.pumpWidget(show(page(back: () {})));
      scroll(tester).jumpTo(950);
      await tester.pumpAndSettle();
      expect(find.byType(NavRow, skipOffstage: false), findsNothing);
      expect(inline, findsOneWidget);
      await tester.pumpWidget(show(const SizedBox()));
      var backs = 0;
      await tester.pumpWidget(show(page(back: () => backs++)));
      expect(scroll(tester).pixels, 950);
      expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
      await tester.tap(find.bySemanticsLabel('Back'));
      expect(backs, 1);
      scroll(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(inline, findsNothing);
    },
  );

  testWidgets('the inline title fits its bar at the largest text', (
    tester,
  ) async {
    await tester.pumpWidget(host(page(), scale: 3.1));
    scroll(tester).jumpTo(950);
    await tester.pumpAndSettle();
    final text = tester.renderObject<RenderParagraph>(
      find.descendant(of: inline, matching: find.byType(RichText)),
    );
    expect(text.textSize.height, lessThanOrEqualTo(Sizes.tapTarget));
  });
}
