import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart' show LatestPhoto;
import 'package:repsilon/account/framing.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/ui/components.dart' show VisualTile, widestWord;
import 'package:repsilon/ui/theme.dart' show TextStyles;

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, {List<String>? backs}) => host(
  ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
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
  testWidgets('a first run has no groups: the page says so, where the '
      'photos are kept, and shows Add group outside Edit', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    expect(shelf.album.groups, isEmpty);
    expect(find.text('No progress photos yet'), findsOneWidget);
    expect(find.text('Body'), findsNothing);
    expect(
      find.text(
        'They are in your gallery under Pictures/Repsilon/Body, with a '
        'folder for each group, and back up wherever your gallery does.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('uninstalled'), findsNothing);
    expect(find.text('Add group'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('Compare'), findsNothing);
  });

  testWidgets('the grid shows every photo newest first, each with its date', (
    tester,
  ) async {
    await screen(tester);
    await tester.pumpWidget(_page(Shelf().seeded()));
    await settle(tester);
    expect(find.text('No progress photos yet'), findsNothing);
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
    'Add offers the camera or the picker and keeps the shot in the category\'s folder',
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
        '20300212T080000-0700.jpg',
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

  testWidgets('the viewer swipes between photos, with no Save to gallery: '
      'each is in the gallery already', (tester) async {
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
    expect(find.text('Save to gallery'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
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

  List<String> names(PhotoAlbum a, int? id) => [
    for (final m in a.of(id)) m.file.uri.pathSegments.last,
  ];

  void oldFile(Shelf shelf, Map<String, int> photos) =>
      File('${shelf.folder.path}/$categoriesFile')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'categories': [
              {'id': 1, 'name': 'Body'},
            ],
            'photos': photos,
          }),
        );

  test('photos with no group file are ungrouped, and stay so whatever the '
      'groups do', () async {
    final shelf = Shelf().seeded();
    final before = shelf.files;
    final album = shelf.album;
    expect(album.groups, isEmpty);
    expect(names(album, null), before);
    expect(
      jsonDecode(
        File('${shelf.folder.path}/$categoriesFile').readAsStringSync(),
      ),
      {
        'version': 2,
        'categories': <Object?>[],
        'photos': <String, Object?>{},
        'frames': <String, Object?>{},
      },
    );
    final back = album.create('Back');
    final again = shelf.album;
    expect(again.groups, [back]);
    expect(names(again, null), before);
    expect(again.of(back.id), isEmpty);
    await again.add(back.id, shelf.picked(), now);
    expect(names(shelf.album, back.id), ['20300314T150700-0700.jpg']);
    expect(names(shelf.album, null), before);
  });

  test('the Body every album had before groups stays a group while it has '
      'photos, in its folder or named in the old file', () async {
    final shelf = Shelf().seeded();
    final before = shelf.files;
    oldFile(shelf, {for (final f in before.take(2)) f: 1});
    final album = shelf.album;
    expect(album.groups, [(id: 1, name: 'Body')]);
    expect(names(album, 1), before.take(2));
    expect(names(album, null), [before.last]);

    final gallery = Shelf();
    gallery.shot(today, 60);
    await gallery.photos.shelf.move(
      gallery.photos.meals().first.photos,
      'Body',
    );
    oldFile(gallery, {});
    expect(gallery.album.groups, [(id: 1, name: 'Body')]);
    expect(gallery.album.of(1), hasLength(1));
    expect(gallery.album.of(null), isEmpty);
  });

  test('an empty Body from before groups goes, once; one the user makes '
      'later stays', () {
    final shelf = Shelf().seeded();
    oldFile(shelf, {});
    expect(shelf.album.groups, isEmpty);
    expect(shelf.album.of(null), hasLength(3));
    final body = shelf.album.create('Body');
    expect(body.id, 1);
    expect(shelf.album.groups, [body]);
  });

  test('a reinstall with no group file finds every group by its folder, '
      'and its chosen thumbnail', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final arms = album.create('Arms');
    await album.add(arms.id, shelf.picked(), now);
    await album.choose(arms.id, shelf.picked(), now);
    File('${shelf.folder.path}/$categoriesFile').deleteSync();
    final again = shelf.album;
    expect(again.groups, [(id: 1, name: 'Arms')]);
    expect(again.of(1), hasLength(1));
    expect(again.of(null), hasLength(3));
    expect(again.chosen(1)?.path, endsWith('/Arms/$thumbnailName'));
  });

  test('an unreadable group file loses no photo: they are all ungrouped', () {
    final shelf = Shelf().seeded();
    File('${shelf.folder.path}/$categoriesFile')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{');
    final album = shelf.album;
    expect(album.groups, isEmpty);
    expect(album.of(null), hasLength(3));
  });

  test('a group\'s thumbnail is its newest photo until one is chosen from '
      'anywhere; the choice moves with a rename, is never a progress photo, '
      'and goes with the group', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final arms = album.create('Arms');
    expect(album.thumbnail(arms.id), isNull);
    await album.add(arms.id, shelf.picked(), day(today.minusDays(1)));
    await album.add(arms.id, shelf.picked(), now);
    expect(
      album.thumbnail(arms.id)?.path,
      endsWith('/Arms/20300314T150700-0700.jpg'),
    );
    await album.choose(arms.id, shelf.picked(), now);
    expect(album.thumbnail(arms.id)?.path, endsWith('/Arms/$thumbnailName'));
    expect(album.of(arms.id), hasLength(2));
    expect(album.photos.meals(), hasLength(5));
    await album.choose(arms.id, shelf.picked(), now);
    expect([
      for (final f in shelf.folder.listSync(recursive: true))
        if (f.path.endsWith(thumbnailName)) f.path,
    ], hasLength(1));
    expect(await album.rename(arms.id, 'Biceps'), isTrue);
    expect(album.chosen(arms.id)?.path, endsWith('/Biceps/$thumbnailName'));
    expect(await album.clear(arms.id), isTrue);
    expect(
      album.thumbnail(arms.id)?.path,
      endsWith('/Biceps/20300314T150700-0700.jpg'),
    );
    await album.choose(arms.id, shelf.picked(), now);
    expect(await album.delete(arms.id), isTrue);
    expect(album.groups, isEmpty);
    expect(Directory('${shelf.folder.path}/Biceps').listSync(), isEmpty);
    expect(shelf.files, hasLength(3));
  });

  testWidgets('Add group names a group and opens it; its tile shows its '
      'newest photo, and Back returns to the ungrouped photos', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final shot = shelf.picked();
    shelf.source.shots.add(shot);
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await tester.tap(find.text('Add group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'Biceps');
    await tester.pump();
    await tester.tap(find.text('Add group').last);
    await settle(tester);
    expect(find.text('Biceps'), findsOneWidget);
    expect(find.text('No Biceps photos yet'), findsOneWidget);
    expect(find.text('Thumbnail'), findsOneWidget);
    await tester.tap(find.text('Add photo'));
    await settle(tester);
    expect(find.text('Add to Biceps'), findsOneWidget);
    await tester.tap(find.text('Take photo'));
    await settle(tester);
    expect(_tiles(tester), ['Progress photo, Mar 14']);

    await tester.tap(find.bySemanticsLabel('Back').first);
    await settle(tester);
    expect(find.text('Progress photos'), findsOneWidget);
    expect(find.text('Ungrouped'), findsOneWidget);
    expect(_tiles(tester), hasLength(3));
    expect(find.bySemanticsLabel('Biceps, 1 photo'), findsOneWidget);
    final tile = tester.widget<LatestPhoto>(find.byType(LatestPhoto));
    expect(tile.file.path, endsWith('/Biceps/20300314T150700-0700.jpg'));
    expect(tile.count, 1);
    expect(tile.framing, whole, reason: 'the whole photo shows');
  });

  test('a photo shows whole until it is framed; a framing zooms and moves '
      'it no further than its edges', () {
    const box = Size(90, 120);
    const tall = Size(90, 160);
    expect(
      framedRect(box, tall, whole),
      const Rect.fromLTWH(11.25, 0, 67.5, 120),
    );
    final zoomed = framedRect(box, tall, (x: -1, y: 1, zoom: 2));
    expect(zoomed.right, 90);
    expect(zoomed.top, 0);
    expect(reframe(box, tall, whole, 2, const Offset(1000, -1000)), (
      x: 1.0,
      y: -1.0,
      zoom: 2.0,
    ));
    expect(reframe(box, tall, whole, 0.5, const Offset(30, 30)), whole);
    expect(reframe(box, tall, whole, 9, Offset.zero).zoom, maxZoom);
  });

  test('a framing is kept beside its photo in the group file, by name, and '
      'goes when the photo goes', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final [old, _, newest] = album.of(null);
    const tight = (x: 0.5, y: -1.0, zoom: 2.0);
    expect(album.framing(newest.file), whole);
    final bytes = newest.file.readAsBytesSync();
    album.frame(newest.file, tight);
    album.frame(old.file, (x: 0.0, y: 0.0, zoom: 3.0));
    expect(newest.file.readAsBytesSync(), bytes, reason: 'never cropped');
    expect(shelf.album.framing(newest.file), tight);
    album.frame(newest.file, whole);
    expect(shelf.album.framing(newest.file), whole);
    expect(await shelf.photos.delete(old), isTrue);
    album.create('Legs');
    expect(
      (jsonDecode(File(album.file.path).readAsStringSync())
          as Map<String, Object?>)['frames'],
      <String, Object?>{},
    );
  });

  testWidgets('a tall photo shows whole in its tile; Frame zooms it in, '
      'Done keeps it for its tile and its group\'s, Back drops a change', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final album = shelf.album;
    final legs = album.create('Legs');
    final photo = shelf.picked(width: 90);
    await tester.runAsync(() => album.add(legs.id, photo, now));
    await shelf.precache(tester);
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    final group = tester.widget<LatestPhoto>(find.byType(LatestPhoto));
    expect(group.framing, whole);
    await tester.tap(find.bySemanticsLabel('Legs, 1 photo'));
    await settle(tester);
    Rect photoIn(Finder tile) => tester.getRect(
      find.descendant(of: tile, matching: find.byType(RawImage)),
    );
    final tile = find.byType(FramedPhoto);
    final shown = photoIn(tile);
    final room = tester.getRect(tile);
    expect(shown.height, closeTo(room.height, 0.01));
    expect(shown.width, closeTo(room.height * 90 / 160, 0.01));
    expect(shown.center.dx, closeTo(room.center.dx, 0.01));

    await tester.tap(tile);
    await settle(tester);
    await tester.tap(find.text('Frame'));
    await settle(tester);
    final editor = find.byType(FrameEditor);
    final c = tester.getCenter(editor);
    final a = await tester.startGesture(c - const Offset(20, 0));
    final b = await tester.startGesture(c + const Offset(20, 0), pointer: 2);
    await tester.pump();
    await a.moveBy(const Offset(-40, 0));
    await b.moveBy(const Offset(40, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(shelf.album.framing(album.of(legs.id).single.file), whole);

    await tester.tap(find.text('Frame'));
    await settle(tester);
    final a2 = await tester.startGesture(c - const Offset(20, 0));
    final b2 = await tester.startGesture(c + const Offset(20, 0), pointer: 2);
    await tester.pump();
    await a2.moveBy(const Offset(-40, 0));
    await b2.moveBy(const Offset(40, 0));
    await tester.pump();
    await a2.up();
    await b2.up();
    await tester.pump();
    await tester.tap(find.text('Done'));
    await settle(tester);
    final kept = shelf.album.framing(album.of(legs.id).single.file);
    expect(kept.zoom, greaterThan(1.5));
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(photoIn(tile).height, greaterThan(tester.getRect(tile).height));
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(tester.widget<LatestPhoto>(find.byType(LatestPhoto)).framing, kept);
  });

  Future<void> openThumbnail(WidgetTester tester, Shelf shelf) async {
    shelf.album.create('Biceps');
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await tester.tap(find.text('Biceps'));
    await settle(tester);
    await tester.tap(find.text('Thumbnail'));
    await settle(tester);
    expect(find.text('Use newest photo'), findsNothing);
  }

  testWidgets('a thumbnail picked from the gallery stands for the group on '
      'its tile, until Use newest photo', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await openThumbnail(tester, shelf);
    final pick = shelf.picked();
    shelf.source.picks.add([pick]);
    await tester.tap(find.text('Choose photo').last);
    await settle(tester);
    expect(pick.existsSync(), isFalse);
    expect(shelf.album.chosen(1)?.path, endsWith('/Biceps/$thumbnailName'));
    expect(_tiles(tester), isEmpty);
    await tester.tap(find.bySemanticsLabel('Back').first);
    await settle(tester);
    expect(
      tester.widget<LatestPhoto>(find.byType(LatestPhoto)).file.path,
      endsWith('/Biceps/$thumbnailName'),
    );
    expect(find.bySemanticsLabel('Biceps, no photos yet'), findsOneWidget);

    await tester.tap(find.text('Biceps'));
    await settle(tester);
    await tester.tap(find.text('Thumbnail'));
    await settle(tester);
    await tester.tap(find.text('Use newest photo'));
    await settle(tester);
    expect(shelf.album.chosen(1), isNull);
    await tester.tap(find.bySemanticsLabel('Back').first);
    await settle(tester);
    expect(find.byType(LatestPhoto), findsNothing);
  });

  testWidgets('a thumbnail shot with the camera has no guide over it and '
      'adds no progress photo', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final lens = FakeLens(shelf);
    shelf.album.create('Biceps');
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: shelf.album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
          lens: lens,
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Biceps'));
    await settle(tester);
    await tester.tap(find.text('Thumbnail'));
    await settle(tester);
    await tester.tap(find.text('Take photo').last);
    await settle(tester);
    expect(find.bySemanticsLabel('Last progress photo'), findsNothing);
    await tester.tap(find.text('Take photo'));
    await settle(tester);
    expect(lens.shots, 1);
    expect(shelf.album.chosen(1)?.path, endsWith('/Biceps/$thumbnailName'));
    expect(shelf.files, hasLength(4));
    expect(shelf.album.photos.meals(), hasLength(3));
    expect(find.text('No Biceps photos yet'), findsOneWidget);
  });

  testWidgets('Edit adds, renames, reorders and deletes groups; each shows '
      'only its own photos, and the last can go too', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.text('Add photo'), findsNothing);

    for (final name in ['Biceps', 'Selfie']) {
      await tester.tap(find.text('Add group'));
      await settle(tester);
      await tester.enterText(find.byType(EditableText), name);
      await tester.pump();
      await tester.tap(find.text('Add group').last);
      await settle(tester);
    }
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Add group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'selfie ');
    await tester.pump();
    expect(find.text('A group has that name.'), findsOneWidget);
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
    expect([for (final g in shelf.album.groups) g.name], ['Selfie', 'Chest']);

    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(_tiles(tester), hasLength(3));
    await tester.tap(find.text('Chest'));
    await settle(tester);
    expect(find.text('No Chest photos yet'), findsOneWidget);
    expect(_tiles(tester), isEmpty);
    await tester.tap(find.bySemanticsLabel('Back').first);
    await settle(tester);

    await tester.tap(find.text('Edit'));
    await settle(tester);
    for (final name in ['Chest', 'Selfie']) {
      await tester.tap(find.bySemanticsLabel('Remove $name'));
      await tester.pump();
      await tester.tap(find.text('Delete'));
      await settle(tester);
    }
    expect(shelf.album.groups, isEmpty);
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(_tiles(tester), hasLength(3));
    expect(find.text('Ungrouped'), findsNothing);
  });

  test('deleting a group deletes its photos and leaves the rest', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final arms = album.create('Arms');
    await album.add(arms.id, shelf.picked(), now);
    expect(shelf.files, hasLength(4));
    await album.delete(arms.id);
    expect(shelf.files, hasLength(3));
    expect(album.groups, isEmpty);
    expect(album.of(null), hasLength(3));
  });

  testWidgets('no word of a group\'s name breaks on its tile, from 320 to '
      '440 dp at 100%, 130% and 200% text', (tester) async {
    final shelf = Shelf().seeded();
    for (final n in ['Biceps', 'Quadriceps', 'Upper back and shoulders']) {
      shelf.album.create(n);
    }
    for (final width in [320.0, 360.0, 400.0, 440.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        await screen(tester, width: width);
        await tester.pumpWidget(
          host(
            ProgressScreen(
              album: shelf.album,
              source: shelf.source,
              now: () => now,
              takenAt: (_) async => null,
              onBack: () {},
            ),
            scale: scale,
          ),
        );
        await settle(tester);
        for (final g in shelf.album.groups) {
          final label = find.descendant(
            of: find.byType(VisualTile),
            matching: find.text(g.name),
          );
          final box = tester.renderObject<RenderParagraph>(label);
          final context = tester.element(label);
          expect(
            widestWord(context, g.name, TextStyles.headline),
            lessThanOrEqualTo(box.constraints.maxWidth),
            reason: '${g.name} at $width dp, ${scale * 100}%',
          );
        }
      }
    }
  });
}
