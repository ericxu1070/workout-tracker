import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../ui/controls_test.dart' show host, size;
import 'keep_fixtures.dart' as keep;

final class _Taps {
  final said = <String>[];
  late final void Function() pass = () => said.add('pass');
  late final void Function() edit = () => said.add('edit');
  late final void Function() photos = () => said.add('photos');
}

Widget _tiles(
  _Taps taps, {
  GymPass? pass,
  List<Meal> photos = const [],
  double width = 360,
  double scale = 1,
}) => host(
  SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: AccountTiles(
        pass: pass,
        photos: photos,
        onPass: taps.pass,
        onEditPass: taps.edit,
        onPhotos: taps.photos,
      ),
    ),
  ),
  scale: scale,
);

SemanticsNode _node(WidgetTester tester, String label) =>
    tester.getSemantics(find.bySemanticsLabel(label));

List<String?> _actions(SemanticsNode n) => [
  for (final id in n.getSemanticsData().customSemanticsActionIds ?? <int>[])
    CustomSemanticsAction.getAction(id)!.label,
];

void main() {
  testWidgets('with a pass and photos: the pass tile shows the pass, a hold '
      'or the spoken Edit gym pass changes it, and the photos tile opens '
      'Progress photos', (tester) async {
    final semantics = tester.ensureSemantics();
    final shelf = keep.Shelf().seeded();
    final taps = _Taps();
    await tester.pumpWidget(
      _tiles(taps, pass: keep.pass, photos: shelf.photos.meals()),
    );
    expect(find.byType(PassMark), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    final pass = _node(
      tester,
      'Gym pass, Northside Barbell Club, show full '
      'screen',
    );
    expect(_actions(pass), ['Edit gym pass']);
    expect(_node(tester, 'Progress photos, 3 photos'), isNotNull);

    await tester.tap(find.text('Gym pass'));
    await tester.longPress(find.text('Gym pass'));
    await tester.tap(find.text('Progress photos'));
    final id = pass.getSemanticsData().customSemanticsActionIds!.single;
    pass.owner!.performAction(pass.id, SemanticsAction.customAction, id);
    expect(taps.said, ['pass', 'edit', 'photos', 'edit']);
    semantics.dispose();
  });

  testWidgets('without a pass or photos: a tap or a hold adds a pass, and '
      'each tile says it is empty', (tester) async {
    final semantics = tester.ensureSemantics();
    final taps = _Taps();
    await tester.pumpWidget(_tiles(taps));
    expect(find.byType(PassMark), findsNothing);
    expect(_actions(_node(tester, 'Add gym pass')), isEmpty);
    expect(_node(tester, 'Progress photos, none yet'), isNotNull);
    await tester.tap(find.text('Gym pass'));
    await tester.longPress(find.text('Gym pass'));
    await tester.tap(find.text('Progress photos'));
    expect(taps.said, ['edit', 'edit', 'photos']);
    semantics.dispose();
  });

  testWidgets('the tiles sit side by side while no word of a label breaks, '
      'else stack with the pass first, and every label fits its tile, at '
      'every width from 320 to 440 dp at 100% and 200% text', (tester) async {
    await size(tester, 440, 900);
    final taps = _Taps();
    for (final scale in const [1.0, 2.0]) {
      for (var width = 320.0; width <= 440; width++) {
        await tester.pumpWidget(
          _tiles(taps, pass: keep.pass, width: width, scale: scale),
        );
        expect(tester.takeException(), isNull, reason: '$width at $scale');
        final tiles = find.byType(VisualTile);
        final a = tester.getRect(tiles.at(0));
        final b = tester.getRect(tiles.at(1));
        final beside = a.top == b.top;
        expect(beside || b.top >= a.bottom, isTrue);
        expect(a.left, Space.lg);
        expect(beside ? b.right : a.right, width - Space.lg);
        if (beside) expect(a.height, b.height);
        for (final (i, label) in ['Gym pass', 'Progress photos'].indexed) {
          final tile = tester.getRect(tiles.at(i));
          final text = tester.getRect(find.text(label));
          expect(text.right, lessThanOrEqualTo(tile.right - Space.sm));
          expect(text.bottom, lessThanOrEqualTo(tile.bottom));
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse);
        }
        if (width == 360 && scale == 1) expect(beside, isTrue);
        if (width == 320 && scale == 2) expect(beside, isFalse);
      }
    }
  });
}
