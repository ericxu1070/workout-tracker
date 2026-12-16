import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, {List<String>? backs}) => host(
  ProgressScreen(
    photos: shelf.photos,
    source: shelf.source,
    now: () => now,
    saveToGallery: shelf.save,
    takenAt: (_) async => null,
    onBack: () => backs?.add('back'),
  ),
);

List<String> _tiles(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    if (s.properties.label case final l? when l.startsWith('Progress photo, '))
      l,
];

void main() {
  testWidgets('with no photos the page says so, and why they are private', (
    tester,
  ) async {
    await screen(tester);
    await tester.pumpWidget(_page(Shelf()));
    await settle(tester);
    expect(find.text('No Body photos yet'), findsOneWidget);
    expect(
      find.textContaining('go when the app is uninstalled'),
      findsOneWidget,
    );
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('Compare'), findsNothing);
  });

  testWidgets('the grid shows every photo newest first, each with its date', (
    tester,
  ) async {
    await screen(tester);
    await tester.pumpWidget(_page(Shelf().seeded()));
    await settle(tester);
    expect(find.text('No Body photos yet'), findsNothing);
    expect(_tiles(tester), [
      'Progress photo, Mar\u00a014',
      'Progress photo, Feb\u00a012',
      'Progress photo, Jan\u00a013',
    ]);
    expect(find.text('Mar\u00a014'), findsOneWidget);
    expect(find.text('Jan\u00a013'), findsOneWidget);
    expect(find.text('Compare'), findsOneWidget);
  });

  testWidgets(
    'Add offers the camera or the picker and keeps the shot in the private folder',
    (tester) async {
      await screen(tester);
      final shelf = Shelf();
      final shot = shelf.picked();
      shelf.source.shots.add(shot);
      await tester.pumpWidget(_page(shelf));
      await settle(tester);
      await tester.tap(find.text('Add photo'));
      await settle(tester);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose photo'), findsOneWidget);
      await tester.tap(find.text('Take photo'));
      await settle(tester);
      expect(shelf.files, ['20300314T150700-0700.jpg']);
      expect(shot.existsSync(), isFalse);
      expect(find.text('Mar\u00a014'), findsOneWidget);
    },
  );

  testWidgets(
    'delete in the viewer hides the photo, Undo brings it back, and it goes once the undo does',
    (tester) async {
      await screen(tester);
      final shelf = Shelf().seeded();
      await tester.pumpWidget(_page(shelf));
      await settle(tester);
      await tester.tap(find.text('Feb\u00a012'));
      await settle(tester);
      expect(find.text('2 of 3'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(find.text('Photo deleted'), findsOneWidget);
      expect(find.text('2 of 2'), findsOneWidget);
      expect(shelf.files, [
        '20300113T080000-0700.jpg',
        '20300212T080000-0700.jpg.deleted',
        '20300314T080000-0700.jpg',
      ]);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(shelf.files, [
        '20300113T080000-0700.jpg',
        '20300212T080000-0700.jpg',
        '20300314T080000-0700.jpg',
      ]);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 9));
      await settle(tester);
      expect(find.text('Photo deleted'), findsNothing);
      expect(shelf.files, [
        '20300113T080000-0700.jpg',
        '20300314T080000-0700.jpg',
      ]);
    },
  );

  testWidgets('the viewer swipes between photos and saves one to the gallery', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await tester.tap(find.text('Mar\u00a014'));
    await settle(tester);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await settle(tester);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('Feb\u00a012'), findsWidgets);
    await tester.tap(find.text('Save to gallery'));
    await settle(tester);
    expect(shelf.saved, ['20300212T080000-0700.jpg']);
    expect(find.text('Saved to the gallery.'), findsOneWidget);
  });

  testWidgets(
    'Compare picks two photos and sets them side by side, older first, each dated',
    (tester) async {
      await screen(tester);
      await tester.pumpWidget(_page(Shelf().seeded()));
      await settle(tester);
      await tester.tap(find.text('Compare'));
      await settle(tester);
      expect(find.text('Pick two photos to compare.'), findsOneWidget);
      await tester.tap(find.text('Mar\u00a014'));
      await tester.pump();
      expect(find.text('Pick one more.'), findsOneWidget);
      await tester.tap(find.text('Jan\u00a013'));
      await tester.pump();
      expect(find.text('Ready to compare.'), findsOneWidget);
      await tester.tap(find.text('Compare').last);
      await settle(tester);
      final older = tester.getCenter(find.text('Jan\u00a013').last);
      final newer = tester.getCenter(find.text('Mar\u00a014').last);
      expect(older.dx, lessThan(newer.dx));
      expect(older.dy, newer.dy);
      expect(find.text('Feb\u00a012'), findsOneWidget);
    },
  );

  List<String> names(PhotoAlbum a, int id) => [
    for (final m in a.of(id)) m.file.uri.pathSegments.last,
  ];

  test('photos from before categories all go into the first one, Body, '
      'and stay there whatever the categories do', () async {
    final shelf = Shelf().seeded();
    final before = shelf.files;
    final album = PhotoAlbum(shelf.photos);
    expect(album.categories, [(id: 1, name: 'Body')]);
    expect(names(album, 1), before);
    expect(shelf.files, before);
    final kept = jsonDecode(
      File('${shelf.photos.dir.path}/$categoriesFile').readAsStringSync(),
    );
    expect(kept, {
      'categories': [
        {'id': 1, 'name': 'Body'},
      ],
      'photos': {for (final f in before) f: 1},
    });

    final back = album.create('Back');
    album.move(1, 0);
    final again = PhotoAlbum(shelf.photos);
    expect(again.categories, [back, (id: 1, name: 'Body')]);
    expect(names(again, 1), before);
    expect(again.of(back.id), isEmpty);

    final shot = shelf.picked();
    await again.add(back.id, shot, now);
    expect(names(PhotoAlbum(shelf.photos), back.id), [
      '20300314T150700-0700.jpg',
    ]);
    expect(names(PhotoAlbum(shelf.photos), 1), before);
  });

  test('an unreadable categories file loses no photo: they all land in '
      'Body', () {
    final shelf = Shelf().seeded();
    File('${shelf.photos.dir.path}/$categoriesFile').writeAsStringSync('{');
    final album = PhotoAlbum(shelf.photos);
    expect(album.categories, [(id: 1, name: 'Body')]);
    expect(album.of(1), hasLength(3));
  });

  testWidgets('Edit adds, renames, reorders and deletes categories; each '
      'shows only its own photos, and the last cannot go', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    expect(find.text('Body'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.text('3 photos'), findsOneWidget);
    expect(find.text('Add photo'), findsNothing);

    for (final name in ['Biceps', 'Selfie']) {
      await tester.tap(find.text('Add category'));
      await settle(tester);
      await tester.enterText(find.byType(EditableText), name);
      await tester.pump();
      await tester.tap(find.text('Add category').last);
      await settle(tester);
    }
    await tester.tap(find.text('Add category'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'body');
    await tester.pump();
    expect(find.text('A category has that name.'), findsOneWidget);
    await tester.tapAt(const Offset(180, 20));
    await settle(tester);

    await tester.tap(find.bySemanticsLabel(RegExp('^Rename Biceps')));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'Chest');
    await tester.pump();
    await tester.tap(find.text('Save name'));
    await settle(tester);
    expect(find.text('Chest'), findsOneWidget);

    final grip = tester.semantics.find(find.bySemanticsLabel('Reorder Selfie'));
    grip.owner!.performAction(
      grip.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Move up'),
      ),
    );
    await settle(tester);
    expect(
      [for (final c in PhotoAlbum(shelf.photos).categories) c.name],
      ['Body', 'Selfie', 'Chest'],
    );

    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(find.text('No Selfie photos yet'), findsOneWidget);
    await tester.tap(find.text('Body'));
    await settle(tester);
    expect(_tiles(tester), hasLength(3));
    await tester.tap(find.text('Chest'));
    await settle(tester);
    expect(find.text('No Chest photos yet'), findsOneWidget);
    expect(_tiles(tester), isEmpty);

    await tester.tap(find.text('Edit'));
    await settle(tester);
    for (final name in ['Chest', 'Selfie']) {
      await tester.tap(find.bySemanticsLabel('Remove $name'));
      await tester.pump();
      await tester.tap(find.text('Delete'));
      await settle(tester);
    }
    expect(PhotoAlbum(shelf.photos).categories, [(id: 1, name: 'Body')]);
    await tester.tap(find.bySemanticsLabel('Remove Body'));
    await tester.pump();
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(_tiles(tester), hasLength(3));
  });

  test('deleting a category deletes its photos and leaves the rest', () async {
    final shelf = Shelf().seeded();
    final album = PhotoAlbum(shelf.photos);
    final arms = album.create('Arms');
    await album.add(arms.id, shelf.picked(), now);
    expect(shelf.files, hasLength(4));
    await album.delete(arms.id);
    expect(shelf.files, hasLength(3));
    expect(album.categories, [(id: 1, name: 'Body')]);
    await album.delete(1);
    expect(album.categories, [(id: 1, name: 'Body')]);
    expect(shelf.files, hasLength(3));
  });
}
