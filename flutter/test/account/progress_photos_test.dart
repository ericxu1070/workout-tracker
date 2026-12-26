import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart' show LatestPhoto;
import 'package:repsilon/account/framing.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/account/landmarks.dart' show Fixed;
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/food/food_log.dart'
    show DirShelf, FoodLog, PhotoShelf, Shelved;
import 'package:repsilon/log/time.dart' show Stamp;
import 'package:repsilon/food/gallery.dart'
    show GalleryAccess, GalleryShelf, folderName;
import 'package:repsilon/ui/components.dart'
    show Group, Txt, VisualTile, widestWord;
import 'package:repsilon/ui/theme.dart' show TextStyles;

import '../food/fake_media_store.dart';
import '../food_ui/fixtures.dart' show FakePhotos, SyncWriter;
import 'keep_fixtures.dart';

Widget _page(Shelf shelf, {List<String>? backs, Lens? lens}) => host(
  ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    onBack: () => backs?.add('back'),
    lens: lens,
  ),
);

/// Every progress photo a screen reader finds: the one on the page, or those
/// of the page over it.
Finder _shown([String? date]) => find.byElementPredicate(
  (e) => switch (e.widget) {
    Semantics(properties: SemanticsProperties(:final label?)) =>
      (date == null
              ? label.startsWith('Progress photo, ')
              : label == 'Progress photo, $date') &&
          e.findAncestorWidgetOfExactType<ExcludeSemantics>()?.excluding !=
              true,
    _ => false,
  },
);

List<String> _tiles(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(_shown())) s.properties.label!,
];

Future<void> _edit(WidgetTester tester, String row) async {
  await tester.tap(find.bySemanticsLabel('Edit'));
  await settle(tester);
  await tester.tap(find.text(row));
  await settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').last);
  await settle(tester);
}

Future<void> _addPhoto(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Add photo'));
  await settle(tester);
}

void main() {
  /// Every photo on the shelf by its path, with what is in it.
  Map<String, String> kept(Shelf shelf) => {
    for (final f in shelf.folder.listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.jpg')) f.path: base64Encode(f.readAsBytesSync()),
  };

  Finder tile(String said) => find.bySemanticsLabel(said);

  testWidgets('a first run opens on the five groups offered, not the camera, '
      'and says where the photos are kept', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final backs = <String>[];
    await tester.pumpWidget(_page(shelf, backs: backs));
    await settle(tester);
    expect(find.text('Progress photos'), findsWidgets);
    for (final f in Fixed.values) {
      expect(tile('${f.label}, no photos yet'), findsOneWidget);
    }
    expect(find.byType(VisualTile), findsNWidgets(5));
    expect(find.text('Add group'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.bySemanticsLabel('Add photo'), findsNothing);
    expect(
      find.text(
        'Photos you take are in your gallery under Pictures/Repsilon/Body '
        'and back up with it. Photos you choose stay where they are; the '
        'app\'s copy is not backed up and goes when the app is uninstalled.',
      ),
      findsOneWidget,
    );
    expect(shelf.album.groups, isEmpty, reason: 'none is made by looking');

    await openGroup(tester, 'Legs');
    expect([for (final g in shelf.album.groups) g.name], ['Legs']);
    expect(find.text('No Legs photos yet'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.bySemanticsLabel('Add photo'), findsOneWidget);
    expect(find.text('Compare'), findsNothing);
    expect(find.text('Play'), findsNothing);
    expect(find.bySemanticsLabel('Share'), findsNothing);
    await _back(tester);
    expect(find.byType(VisualTile), findsNWidgets(5));
    expect(backs, isEmpty);
    await _back(tester);
    expect(backs, ['back']);
  });

  testWidgets('a group the user has by an offered name, in any case, stands '
      'in place of the offer, with its photos where they were', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded('face ');
    final before = kept(shelf);
    final [face] = shelf.album.groups;
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    expect(find.byType(VisualTile), findsNWidgets(5));
    expect(find.text('Face'), findsNothing);
    await openGroup(tester, face.name);
    expect(shelf.album.groups, [face]);
    expect(shelf.album.of(face.id), hasLength(3));
    expect(kept(shelf), before);
  });

  testWidgets('photos in no group keep a tile of their own, move only when '
      'told to, and none can be added there', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final before = kept(shelf);
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    expect(tile('No group, 3 photos'), findsOneWidget);
    await openGroup(tester);
    expect(find.bySemanticsLabel('Add photo'), findsNothing);
    expect(find.text('Library'), findsNothing);
    expect(find.text('Compare'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    expect(kept(shelf), before);
    expect(shelf.album.groups, isEmpty);

    for (final left in [2, 1, 0]) {
      await tester.tap(find.text('Move'));
      await settle(tester);
      await tester.tap(find.text('Torso').last);
      await settle(tester);
      expect(shelf.album.of(null), hasLength(left));
    }
    expect([for (final g in shelf.album.groups) g.name], ['Torso']);
    expect(kept(shelf).values, unorderedEquals(before.values));
    expect(tile('Torso, 3 photos'), findsOneWidget);
    expect(find.text('No group'), findsNothing);
  });

  testWidgets('the grid shows every photo newest first, each with its date', (
    tester,
  ) async {
    await screen(tester);
    await tester.pumpWidget(_page(Shelf().seeded()));
    await settle(tester);
    await openGroup(tester);
    expect(find.text('No progress photos yet'), findsNothing);
    expect(find.text('Compare'), findsOneWidget);
    expect(_tiles(tester), ['Progress photo, Mar\u00a014']);
    await _edit(tester, 'All photos');
    expect(_tiles(tester), [
      'Progress photo, Mar\u00a014',
      'Progress photo, Feb\u00a012',
      'Progress photo, Jan\u00a013',
    ]);
    expect(find.text('Jan\u00a013'), findsOneWidget);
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
      await openGroup(tester, 'Face');
      await _addPhoto(tester);
      expect(find.text('Take photo'), findsOneWidget);
      expect(find.bySemanticsLabel('Choose photo'), findsOneWidget);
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
      await openGroup(tester);
      await _edit(tester, 'All photos');
      await tester.tap(_shown('Feb\u00a012'));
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
    await openGroup(tester);
    await _edit(tester, 'All photos');
    await tester.tap(_shown('Mar\u00a014'));
    await settle(tester);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await settle(tester);
    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('Feb\u00a012'), findsWidgets);
    expect(find.text('Save to gallery'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('Compare shows the first and the latest photo under one line; a '
      'drag or a screen reader moves it, and the strip changes a photo', (
    tester,
  ) async {
    await screen(tester);
    final backs = <String>[];
    await tester.pumpWidget(_page(Shelf().seeded(), backs: backs));
    await settle(tester);
    await openGroup(tester);
    await tester.tap(find.text('Compare'));
    await settle(tester);
    final line = find.bySemanticsLabel(RegExp('^Line between '));
    SemanticsNode node() => tester.semantics.find(line);
    expect(node().label, 'Line between Jan\u00a013 and Mar\u00a014');
    expect(node().value, '50% Jan\u00a013');
    expect(
      [
        for (final a in SemanticsAction.values)
          if (node().getSemanticsData().hasAction(a)) a,
      ],
      [SemanticsAction.increase, SemanticsAction.decrease],
      reason: 'TalkBack scrolls a slider that offers a scroll',
    );

    final box = tester.getRect(line);
    await tester.dragFrom(box.center, Offset(-box.width / 4, 0));
    await tester.pump();
    expect(node().value, '25% Jan\u00a013');
    await tester.dragFrom(box.center, Offset(-box.width, 0));
    await tester.pump();
    expect(node().value, '10% Jan\u00a013', reason: 'clear of the edge');
    node().owner!.performAction(node().id, SemanticsAction.increase);
    await tester.pump();
    expect(node().value, '20% Jan\u00a013');

    SemanticsData strip() => tester.semantics
        .find(find.bySemanticsLabel('Photos').last)
        .getSemanticsData();
    void step(SemanticsAction action) {
      final n = tester.semantics.find(find.bySemanticsLabel('Photos').last);
      n.owner!.performAction(n.id, action);
    }

    expect(strip().decreasedValue, 'Feb\u00a012');
    step(SemanticsAction.decrease);
    await tester.pump();
    expect(node().label, 'Line between Jan\u00a013 and Feb\u00a012');
    expect(strip().decreasedValue, '', reason: 'the other side has that photo');
    expect(strip().hasAction(SemanticsAction.decrease), isFalse);

    await tester.tap(find.text('Jan\u00a013').hitTestable().last);
    await tester.pump();
    expect(strip().increasedValue, 'Mar\u00a014', reason: 'past the other');
    step(SemanticsAction.increase);
    await tester.pump();
    expect(node().label, 'Line between Feb\u00a012 and Mar\u00a014');

    await _back(tester);
    expect(line, findsNothing);
    expect(find.text('Play'), findsOneWidget);
    expect(backs, isEmpty);
  });

  testWidgets('Delete this photo on the page hides it, with an undo', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'Delete this photo');
    expect(find.text('Photo deleted'), findsOneWidget);
    expect(_tiles(tester), ['Progress photo, Feb\u00a012']);
    expect(shelf.files, hasLength(3));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(_tiles(tester), ['Progress photo, Mar\u00a014']);

    await _edit(tester, 'Delete this photo');
    await tester.pump(const Duration(seconds: 9));
    await settle(tester);
    expect(shelf.files, [
      '20300113T080000-0700.jpg',
      '20300212T080000-0700.jpg',
    ]);
  });

  testWidgets('Share hands over a copy of the photo, never the photo itself', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final sent = <(File, bool)>[];
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: shelf.album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
          send: (file, {made = false}) async => sent.add((file, made)),
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester);
    await tester.tap(find.bySemanticsLabel('Share'));
    await settle(tester);
    expect(find.text('Timelapse'), findsNothing, reason: 'none can be made');
    await tester.tap(find.text('This photo'));
    await tester.pump();
    await tester.tap(find.text('Send'));
    // Copying the file is real work, outside the test's clock.
    for (var i = 0; i < 200 && sent.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    final (file, made) = sent.single;
    addTearDown(file.deleteSync);
    final kept = File('${shelf.folder.path}/20300314T080000-0700.jpg');
    expect(made, isTrue);
    expect(file.path, isNot(kept.path));
    expect(file.readAsBytesSync(), kept.readAsBytesSync());
    expect(shelf.files, hasLength(3));
  });

  for (final reopen in [false, true]) {
    testWidgets('a timelapse made after Share was closed is deleted, not sent '
        '(opened again: $reopen)', (tester) async {
      await screen(tester);
      final shelf = Shelf().seeded();
      final made = Completer<File>();
      var asked = false;
      var sent = 0;
      await tester.pumpWidget(
        host(
          ProgressScreen(
            album: shelf.album,
            source: shelf.source,
            now: () => now,
            takenAt: (_) async => null,
            onBack: () {},
            makeVideo: (_) {
              asked = true;
              return made.future;
            },
            send: (_, {made = false}) async => sent++,
          ),
        ),
      );
      await settle(tester);
      await openGroup(tester);
      await tester.tap(find.bySemanticsLabel('Share'));
      await settle(tester);
      await tester.tap(find.text('Send'));
      for (var i = 0; i < 200 && !asked; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(asked, isTrue);
      await tester.tapAt(const Offset(180, 20));
      await settle(tester);
      if (reopen) {
        await tester.tap(find.bySemanticsLabel('Share'));
        await settle(tester);
      }
      final video = shelf.picked();
      made.complete(video);
      await settle(tester);
      expect(video.existsSync(), isFalse);
      expect(sent, 0);
      expect(find.text('Send'), reopen ? findsOneWidget : findsNothing);
      expect(shelf.files, hasLength(3));
    });
  }

  Future<Shelf> twoGroups(WidgetTester tester) async {
    final shelf = Shelf().seeded();
    final arms = shelf.album.create('Arms');
    shelf.album.create('Legs');
    for (final back in [40, 20, 0]) {
      await tester.runAsync(
        () => shelf.album.add(
          arms.id,
          shelf.picked(width: 100 + back),
          day(today.minusDays(back)),
        ),
      );
    }
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester, 'Arms');
    return shelf;
  }

  for (final (place, open, button, count) in [
    ('Edit', <String>['Edit'], 'Delete this photo', 1),
    ('the viewer', ['Edit', 'All photos', 'Mar\u00a014'], 'Delete', 1),
    ('one selected photo', ['Edit', 'All photos', 'hold'], 'Delete', 1),
    (
      'several selected photos',
      ['Edit', 'All photos', 'hold', 'Feb\u00a022'],
      'Delete',
      2,
    ),
  ]) {
    for (final apart in [0, 150]) {
      testWidgets('a double tap on delete in $place, $apart ms apart, then '
          'Undo: every photo of the group is there as it was', (tester) async {
        await screen(tester);
        final shelf = await twoGroups(tester);
        final before = kept(shelf);
        expect(before, hasLength(6));
        for (final step in open) {
          await switch (step) {
            'hold' => tester.longPress(_shown('Mar\u00a014')),
            'Edit' ||
            'All photos' => tester.tap(find.bySemanticsLabel(step).last),
            _ => tester.tap(_shown(step)),
          };
          await settle(tester);
        }
        final at = tester.getCenter(find.text(button));
        await tester.tapAt(at);
        if (apart > 0) await tester.pump(Duration(milliseconds: apart));
        await tester.tapAt(at);
        await settle(tester);
        expect(
          find.text(count == 1 ? 'Photo deleted' : '$count photos deleted'),
          findsOneWidget,
        );
        expect(kept(shelf), before);
        await tester.pump(const Duration(seconds: 6));
        await tester.tap(find.text('Undo'));
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        expect(find.text('Undo'), findsNothing);
        expect(kept(shelf), before);
        expect(shelf.album.of(shelf.album.groups.first.id), hasLength(3));
        expect(shelf.album.of(null), hasLength(3));
      });
    }
  }

  testWidgets('after half a second another photo can be deleted', (
    tester,
  ) async {
    await screen(tester);
    final shelf = await twoGroups(tester);
    await _edit(tester, 'Delete this photo');
    await _edit(tester, 'Delete this photo');
    await tester.pump(const Duration(seconds: 9));
    await settle(tester);
    expect(shelf.album.of(shelf.album.groups.first.id), hasLength(1));
    expect(shelf.album.of(null), hasLength(3));
  });

  for (final apart in [0, 150]) {
    testWidgets('a double tap on Delete of a group, $apart ms apart, deletes '
        'that group alone', (tester) async {
      await screen(tester);
      final shelf = await twoGroups(tester);
      final loose = {...kept(shelf)}
        ..removeWhere((path, _) => path.contains('/Arms/'));
      expect(loose, hasLength(3));
      await openGroups(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Remove Arms'));
      await tester.pump();
      final at = tester.getCenter(find.text('Delete'));
      await tester.tapAt(at);
      if (apart > 0) await tester.pump(Duration(milliseconds: apart));
      await tester.tapAt(at);
      await settle(tester);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect([for (final g in shelf.album.groups) g.name], ['Legs']);
      expect(kept(shelf), loose);
    });
  }

  testWidgets('a photo gone while it is framed from Edit leaves the next '
      'Frame to close only itself', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final album = shelf.album;
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'Frame this photo');
    expect(find.text('Done'), findsOneWidget);
    File('${shelf.folder.path}/20300314T080000-0700.jpg').deleteSync();
    await tester.runAsync(album.photos.load);
    await settle(tester);
    expect(find.text('Done'), findsNothing);
    await _edit(tester, 'All photos');
    await tester.tap(_shown('Feb\u00a012'));
    await settle(tester);
    await tester.tap(find.text('Frame'));
    await settle(tester);
    await _back(tester);
    expect(find.text('Frame'), findsOneWidget);
  });

  for (final still in [false, true]) {
    testWidgets('the shutter ${still ? 'does not play' : 'plays'} the '
        'timelapse ${still ? 'with animations off' : 'until a touch'}', (
      tester,
    ) async {
      await screen(tester);
      final shelf = Shelf().seeded('Arms');
      final lens = FakeLens(shelf);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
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
      await openGroup(tester, 'Arms');
      await _addPhoto(tester);
      await tester.tap(find.bySemanticsLabel('Take photo').last);
      await settle(tester);
      expect(shelf.files, hasLength(4));
      // Reading the photos' sizes is real work, outside the test's clock.
      for (var i = 0; i < 200 && find.text('Stop').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(find.text('Stop'), still ? findsNothing : findsOneWidget);
      if (still) return;
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
      expect(find.text('Stop'), findsNothing);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('4 of 4'), findsNothing, reason: 'no photo opened');
    });
  }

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
        'anchors': <String, Object?>{},
        'references': <Object?>[],
        'found': <Object?>[],
        'passed': <Object?>[],
        'settled': true,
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
      'newest photo, and the menu leads to the photos in no group', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final shot = shelf.picked();
    shelf.source.shots.add(shot);
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroups(tester);
    await tester.tap(find.text('Add group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'Biceps');
    await tester.pump();
    await tester.tap(find.text('Add group').last);
    await settle(tester);
    expect(find.text('Biceps'), findsOneWidget);
    expect(find.text('No Biceps photos yet'), findsOneWidget);
    await _addPhoto(tester);
    expect(find.text('Add to Biceps'), findsOneWidget);
    await tester.tap(find.text('Take photo'));
    await settle(tester);
    expect(_tiles(tester), ['Progress photo, Mar 14']);

    await tester.tap(find.text('Biceps'));
    await settle(tester);
    await tester.tap(find.text('No group'));
    await settle(tester);
    await _edit(tester, 'All photos');
    expect(find.text('No group'), findsWidgets);
    expect(_tiles(tester), hasLength(3));
    await openGroups(tester);
    expect(find.bySemanticsLabel('Biceps, 1 photo'), findsOneWidget);
    final tile = tester.widget<LatestPhoto>(find.byType(LatestPhoto).first);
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

  Rect partShown(Size image, Rect photo, Rect room) {
    final s = photo.width / image.width;
    final r = photo.intersect(room).shift(-photo.topLeft);
    return Rect.fromLTRB(r.left / s, r.top / s, r.right / s, r.bottom / s);
  }

  test('every tile, whatever its shape, shows at least the part of the photo '
      'the editor showed, and the 3:4 grid tile exactly that part', () {
    const near = 1e-6;
    final shapes = [
      for (var a = 0.4; a <= 2.5; a += 0.05) a,
      9 / 16,
      3 / 4,
      1.0,
      4 / 3,
      16 / 9,
    ];
    final steps = [for (var z = 1.0; z <= maxZoom; z += 0.25) z];
    const pans = [-1.0, -0.5, 0.0, 0.5, 1.0];
    for (final a in shapes) {
      final image = Size(1000 * a, 1000);
      for (final zoom in steps) {
        for (final x in pans) {
          for (final y in pans) {
            final f = (x: x, y: y, zoom: zoom);
            final part = framedPart(image, f);
            for (var b = 0.5; b <= 3.0; b += 0.05) {
              final box = Size(300 * b, 300);
              final room = Offset.zero & box;
              final r = framedRect(box, image, f);
              final shown = partShown(image, r, room);
              final what = 'photo $a, $f, box $b';
              expect(
                shown.left,
                lessThanOrEqualTo(part.left + near),
                reason: what,
              );
              expect(
                shown.top,
                lessThanOrEqualTo(part.top + near),
                reason: what,
              );
              expect(
                shown.right,
                greaterThanOrEqualTo(part.right - near),
                reason: what,
              );
              expect(
                shown.bottom,
                greaterThanOrEqualTo(part.bottom - near),
                reason: what,
              );
              if (r.width >= box.width) {
                expect(r.left, lessThanOrEqualTo(near), reason: what);
                expect(
                  r.right,
                  greaterThanOrEqualTo(box.width - near),
                  reason: what,
                );
              }
              if (r.height >= box.height) {
                expect(r.top, lessThanOrEqualTo(near), reason: what);
                expect(
                  r.bottom,
                  greaterThanOrEqualTo(box.height - near),
                  reason: what,
                );
              }
            }
            final grid = partShown(
              image,
              framedRect(const Size(90, 120), image, f),
              Offset.zero & const Size(90, 120),
            );
            for (final (g, p) in [
              (grid.left, part.left),
              (grid.top, part.top),
              (grid.right, part.right),
              (grid.bottom, part.bottom),
            ]) {
              expect(g, closeTo(p, 1e-3), reason: 'grid, photo $a, $f');
            }
          }
        }
      }
    }
  });

  test('a framing is kept beside its photo in the group file, by name, and '
      'goes when the app deletes the photo', () async {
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
    expect(await album.remove([old]), isTrue);
    expect(
      (jsonDecode(File(album.file.path).readAsStringSync())
          as Map<String, Object?>)['frames'],
      <String, Object?>{},
    );
  });

  test('a move that fails keeps a loose photo in its group', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final legs = album.create('Legs');
    final arms = album.create('Arms');
    final newest = album.of(null).last;
    album.file.writeAsStringSync(
      jsonEncode({
        ...jsonDecode(album.file.readAsStringSync()) as Map<String, Object?>,
        'photos': {newest.file.uri.pathSegments.last: legs.id},
      }),
    );
    final again = shelf.album;
    expect(again.of(legs.id), [newest]);
    File('${shelf.folder.path}/${folderName(arms.name)}').writeAsStringSync('');

    expect(await again.moveTo([newest], arms.id), isFalse);
    expect(again.of(legs.id), [newest]);
    expect(shelf.album.of(legs.id), [newest]);
    expect(shelf.album.of(null), hasLength(2));
  });

  test('ungrouping a loose grouped photo takes it out of its group', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final legs = album.create('Legs');
    final newest = album.of(null).last;
    album.file.writeAsStringSync(
      jsonEncode({
        ...jsonDecode(album.file.readAsStringSync()) as Map<String, Object?>,
        'photos': {newest.file.uri.pathSegments.last: legs.id},
      }),
    );
    final again = shelf.album;
    expect(again.of(legs.id), [newest]);

    expect(await again.moveTo([newest], null), isTrue);
    expect(again.of(legs.id), isEmpty);
    expect(shelf.album.of(legs.id), isEmpty);
    expect(shelf.album.of(null), hasLength(3));
  });

  test('a move into a folder that differs only in case forgets the '
      'loose photo\'s old group', () async {
    final shelf = Shelf().seeded();
    final album = PhotoAlbum(
      FoodLog(_Lowercase(DirShelf(shelf.folder)), const SyncWriter()),
      shelf.album.file,
    )..sync();
    final legs = album.create('Legs');
    final arms = album.create('Arms');
    final newest = album.of(null).last;
    final name = newest.file.uri.pathSegments.last;
    album.file.writeAsStringSync(
      jsonEncode({
        ...jsonDecode(album.file.readAsStringSync()) as Map<String, Object?>,
        'photos': {name: legs.id},
      }),
    );
    final again = PhotoAlbum(album.photos, album.file)..sync();

    expect(await again.moveTo([newest], arms.id), isTrue);
    expect(Directory('${shelf.folder.path}/arms').listSync(), hasLength(1));
    expect(await again.photos.move(again.of(arms.id), ''), isTrue);
    expect(again.of(legs.id), isEmpty);
    expect(again.of(null), hasLength(3));
  });

  test('a framing and a loose photo\'s group outlast a listing that comes '
      'back empty, and a bad frames value loses only the framings', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final legs = album.create('Legs');
    final newest = album.of(null).last;
    final name = newest.file.uri.pathSegments.last;
    const tight = (x: 0.5, y: -1.0, zoom: 2.0);
    album.frame(newest.file, tight);
    Map<String, Object?> json() =>
        jsonDecode(album.file.readAsStringSync()) as Map<String, Object?>;
    album.file.writeAsStringSync(
      jsonEncode({
        ...json(),
        'photos': {name: legs.id},
      }),
    );
    final empty = Directory('${shelf.dir.path}/no access')..createSync();
    PhotoAlbum(
      FoodLog(DirShelf(empty), shelf.photos.writer),
      album.file,
    ).create('Arms');
    expect(json()['frames'], {
      name: [0.5, -1.0, 2.0],
    });
    expect(json()['photos'], {name: legs.id});
    expect(shelf.album.framing(newest.file), tight);
    expect(shelf.album.of(legs.id), [newest]);

    for (final bad in [
      'tight',
      [1, 2],
    ]) {
      album.file.writeAsStringSync(jsonEncode({...json(), 'frames': bad}));
      final read = shelf.album;
      expect(read.framing(newest.file), whole);
      expect([for (final g in read.groups) g.name], ['Legs', 'Arms']);
      expect(read.of(legs.id), [newest]);
      read.create('Back');
      expect(json()['photos'], {name: legs.id});
      expect(
        [
          for (final g in json()['categories']! as List<Object?>)
            (g! as Map<String, Object?>)['name'],
        ],
        ['Legs', 'Arms', 'Back'],
      );
      expect(await read.delete(read.groups.last.id), isTrue);
    }
  });

  testWidgets('a wide photo framed with the screen reader\'s actions shows '
      'at least its framed part in its group\'s tile', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final album = shelf.album;
    final legs = album.create('Legs');
    const image = Size(213, 160);
    await tester.runAsync(
      () => album.add(legs.id, shelf.picked(width: 213), now),
    );
    await shelf.precache(tester);
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester, 'Legs');
    await _edit(tester, 'Frame this photo');
    List<String?> actions() {
      final node = tester.getSemantics(find.bySemanticsLabel('Framed photo'));
      return [
        for (final id in node.getSemanticsData().customSemanticsActionIds ?? [])
          CustomSemanticsAction.getAction(id)!.label,
      ];
    }

    void act(String label) {
      final node = tester.semantics.find(find.bySemanticsLabel('Framed photo'));
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction(label: label),
        ),
      );
    }

    expect(actions(), ['Zoom in']);
    for (var i = 0; i < 4; i++) {
      act('Zoom in');
      await tester.pump();
    }
    expect(
      actions(),
      unorderedEquals([
        'Zoom in',
        'Zoom out',
        'Move photo up',
        'Move photo down',
        'Move photo left',
        'Move photo right',
      ]),
    );
    act('Move photo up');
    await tester.pump();
    Rect shownIn(Finder tile) {
      final room = find.descendant(
        of: tile,
        matching: find.byType(FramedPhoto),
      );
      return partShown(
        image,
        tester.getRect(
          find.descendant(of: room, matching: find.byType(RawImage)),
        ),
        tester.getRect(room),
      );
    }

    final framed = shownIn(find.byType(FrameEditor));
    await tester.tap(find.text('Done'));
    await settle(tester);
    final kept = shelf.album.framing(album.of(legs.id).single.file);
    expect(kept.zoom, closeTo(math.pow(1.25, 4), 1e-9));
    expect(kept.y, lessThan(0));
    await openGroups(tester);
    await decoded(tester, find.byType(FramedPhoto));
    final group = shownIn(find.byType(LatestPhoto));
    expect(group.top, lessThanOrEqualTo(framed.top + 0.5));
    expect(group.bottom, greaterThanOrEqualTo(framed.bottom - 0.5));
    expect(group.left, lessThanOrEqualTo(framed.left + 0.5));
    expect(group.right, greaterThanOrEqualTo(framed.right - 0.5));
    expect(framed.height, lessThan(image.height - 1), reason: 'zoomed in');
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
    await openGroup(tester, 'Legs');
    await _edit(tester, 'All photos');
    Rect photoIn(Finder tile) => tester.getRect(
      find.descendant(of: tile, matching: find.byType(RawImage)),
    );
    final tile = find.byType(FramedPhoto);
    await decoded(tester, tile);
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
    await decoded(tester, tile);
    expect(photoIn(tile).height, greaterThan(tester.getRect(tile).height));
    await openGroups(tester);
    expect(tester.widget<LatestPhoto>(find.byType(LatestPhoto)).framing, kept);
  });

  Future<void> openThumbnail(WidgetTester tester, Shelf shelf) async {
    shelf.album.create('Biceps');
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester, 'Biceps');
    await _edit(tester, 'Cover photo');
    expect(find.text('Use newest photo'), findsNothing);
  }

  testWidgets('a thumbnail picked from the gallery stands for the group on '
      'its tile, until Use newest photo', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    await openThumbnail(tester, shelf);
    final pick = shelf.picked();
    shelf.source.picks.add([pick]);
    await tester.tap(find.bySemanticsLabel('Choose photo').last);
    await settle(tester);
    expect(pick.existsSync(), isFalse);
    expect(shelf.album.chosen(1)?.path, endsWith('/Biceps/$thumbnailName'));
    expect(_tiles(tester), isEmpty);
    await openGroups(tester);
    expect(
      tester.widget<LatestPhoto>(find.byType(LatestPhoto)).file.path,
      endsWith('/Biceps/$thumbnailName'),
    );
    expect(find.bySemanticsLabel('Biceps, no photos yet'), findsOneWidget);

    await openGroup(tester, 'Biceps');
    await _edit(tester, 'Cover photo');
    await tester.tap(find.text('Use newest photo'));
    await settle(tester);
    expect(shelf.album.chosen(1), isNull);
    await openGroups(tester);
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
    await openGroup(tester, 'Biceps');
    await _edit(tester, 'Cover photo');
    await tester.tap(find.text('Take photo').last);
    await settle(tester);
    expect(find.bySemanticsLabel('Last progress photo'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Take photo').last);
    await settle(tester);
    expect(lens.shots, 1);
    expect(shelf.album.chosen(1)?.path, endsWith('/Biceps/$thumbnailName'));
    expect(shelf.files, hasLength(4));
    expect(shelf.album.photos.meals(), hasLength(3));
    expect(find.text('No Biceps photos yet'), findsOneWidget);
  });

  testWidgets('a camera that cannot start says so with no guide over it, and '
      'Library beside the shutter still adds a photo', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded('Arms');
    shelf.source.picks.add([shelf.picked()]);
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: shelf.album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
          lens: FakeLens(shelf)..fail = true,
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester, 'Arms');
    await _addPhoto(tester);
    expect(find.textContaining('The camera could not start.'), findsOneWidget);
    expect(find.bySemanticsLabel('Last progress photo'), findsNothing);
    await tester.tap(find.text('Library'));
    await settle(tester);
    expect(shelf.files, hasLength(4));
    expect(find.textContaining('The camera could not start.'), findsNothing);
  });

  testWidgets('the library cancelled over the camera goes back to the camera, '
      'and its timer does not shoot meanwhile', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded('Arms');
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens: lens));
    await settle(tester);
    await openGroup(tester, 'Arms');
    expect(find.semantics.byLabel('Edit'), findsOne);
    expect(find.semantics.byLabel('Compare'), findsOne);
    await _addPhoto(tester);
    expect(find.semantics.byLabel('Edit'), findsNothing);
    expect(find.semantics.byLabel('Compare'), findsNothing);
    await tester.tap(find.text('Timer off'));
    await settle(tester);
    await tester.tap(find.text('3 s'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await settle(tester);
    expect(find.bySemanticsLabel('Stop timer'), findsOneWidget);
    await tester.tap(find.text('Library'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(CameraView), findsOneWidget);
    expect(find.bySemanticsLabel('Take photo'), findsOneWidget);
    expect(lens.shots, 0);
    expect(shelf.files, hasLength(3));

    shelf.source.picks.add([shelf.picked()]);
    await tester.tap(find.text('Library'));
    await settle(tester);
    expect(find.byType(CameraView), findsNothing);
    expect(shelf.files, hasLength(4));
  });

  testWidgets('Back while a photo is being taken leaves no file behind', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded('Arms');
    final lens = FakeLens(shelf)..stall = Completer();
    await tester.pumpWidget(_page(shelf, lens: lens));
    await settle(tester);
    await openGroup(tester, 'Arms');
    await _addPhoto(tester);
    await tester.tap(find.bySemanticsLabel('Take photo'));
    await settle(tester);
    expect(lens.shots, 1);
    await _back(tester);
    lens.stall!.complete();
    await settle(tester);
    expect(find.byType(CameraView), findsNothing);
    expect(shelf.dir.listSync().whereType<File>(), isEmpty);
    expect(shelf.files, hasLength(3));
  });

  testWidgets('a photo taken in a group stays in it when the menu leaves '
      'the group before the camera hands it over', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final biceps = shelf.album.create('Biceps');
    shelf.source
      ..shots.add(shelf.picked())
      ..stall = Completer();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester, 'Biceps');
    await _addPhoto(tester);
    await tester.tap(find.text('Take photo'));
    await settle(tester);
    expect(shelf.source.opened, 1);
    await tester.tap(find.text('Biceps'));
    await settle(tester);
    await tester.tap(find.text('No group'));
    await settle(tester);
    shelf.source.stall!.complete();
    await settle(tester);
    expect(shelf.album.of(biceps.id), hasLength(1));
    expect(shelf.album.of(null), hasLength(3));

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester, 'Biceps');
    await _edit(tester, 'All photos');
    expect(_tiles(tester), hasLength(1));
  });

  testWidgets('a long press selects a photo; taps add and drop photos, the '
      'count shows, and Back from the app bar or the system leaves the '
      'selection with nothing changed', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final backs = <String>[];
    await tester.pumpWidget(
      host(
        Navigator(
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => ProgressScreen(
              album: shelf.album,
              source: shelf.source,
              now: () => now,
              takenAt: (_) async => null,
              onBack: () => backs.add('back'),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'All photos');
    await tester.longPress(_shown('Mar\u00a014'));
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Move to group'), findsOneWidget);
    await tester.tap(_shown('Jan\u00a013'));
    await settle(tester);
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(_shown('Mar\u00a014'));
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('2 of 3'), findsNothing, reason: 'no photo opened');

    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(_tiles(tester), hasLength(3));
    expect(backs, isEmpty);

    await tester.longPress(_shown('Feb\u00a012'));
    await settle(tester);
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await settle(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(_tiles(tester), hasLength(3));

    await tester.longPress(_shown('Feb\u00a012'));
    await settle(tester);
    await tester.tap(_shown('Feb\u00a012'));
    await settle(tester);
    expect(find.text('1 selected'), findsNothing, reason: 'none left');
    expect(shelf.files, hasLength(3));
    expect(shelf.album.groups, isEmpty);
  });

  testWidgets('Delete takes the selected photos with an undo, and they go '
      'once the undo does', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'All photos');
    await tester.longPress(_shown('Mar\u00a014'));
    await settle(tester);
    await tester.tap(_shown('Jan\u00a013'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('2 photos deleted'), findsOneWidget);
    expect(_tiles(tester), ['Progress photo, Feb\u00a012']);
    expect(shelf.files, hasLength(3));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(_tiles(tester), hasLength(3));
    expect(find.text('2 selected'), findsNothing);

    await tester.longPress(_shown('Mar\u00a014'));
    await settle(tester);
    await tester.tap(_shown('Jan\u00a013'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 9));
    await settle(tester);
    expect(find.text('2 photos deleted'), findsNothing);
    expect(shelf.files, ['20300212T080000-0700.jpg']);
  });

  testWidgets('Move to group moves the selected photos into the group picked, '
      'and from there into another', (tester) async {
    List<String> targets() => [
      for (final t in tester.widgetList<Txt>(
        find.descendant(
          of: find.ancestor(
            of: find.text('New group'),
            matching: find.byType(Group),
          ),
          matching: find.byType(Txt),
        ),
      ))
        t.text,
    ];
    await screen(tester);
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final biceps = album.create('Biceps');
    album.create('Legs');
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'All photos');
    await tester.longPress(_shown('Mar\u00a014'));
    await settle(tester);
    await tester.tap(_shown('Jan\u00a013'));
    await settle(tester);
    await tester.tap(find.text('Move to group'));
    await settle(tester);
    expect(targets(), [
      'Biceps',
      'Legs',
      'Face',
      'Torso',
      'Upper body',
      'Whole body',
      'New group',
    ]);
    await tester.tap(find.text('Biceps'));
    await settle(tester);
    expect(album.of(biceps.id), hasLength(2));
    expect(album.of(null), hasLength(1));
    expect(find.text('Move to group'), findsNothing);
    expect(_tiles(tester), ['Progress photo, Feb\u00a012']);

    await _back(tester);
    await openGroup(tester, 'Biceps');
    await _edit(tester, 'All photos');
    await tester.longPress(_shown('Jan\u00a013'));
    await settle(tester);
    await tester.tap(find.text('Move to group'));
    await settle(tester);
    expect(targets(), [
      'Legs',
      'Face',
      'Torso',
      'Upper body',
      'Whole body',
      'New group',
    ]);
    await tester.tap(find.text('Legs').last);
    await settle(tester);
    expect(_tiles(tester), ['Progress photo, Mar\u00a014']);
    expect(album.of(biceps.id), hasLength(1));
    expect(album.of(null), hasLength(1));
  });

  testWidgets('New group names a group and moves the selected photos into '
      'it', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroup(tester);
    await _edit(tester, 'All photos');
    await tester.longPress(_shown('Mar\u00a014'));
    await settle(tester);
    await tester.tap(_shown('Feb\u00a012'));
    await settle(tester);
    await tester.tap(find.text('Move to group'));
    await settle(tester);
    await tester.tap(find.text('New group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'Legs');
    await tester.pump();
    await tester.tap(find.text('Add group').last);
    await settle(tester);
    final legs = shelf.album.groups.single;
    expect(legs.name, 'Legs');
    expect(shelf.album.of(legs.id), hasLength(2));
    expect(_tiles(tester), ['Progress photo, Jan\u00a013']);
    await openGroups(tester);
    expect(find.bySemanticsLabel('Legs, 2 photos'), findsOneWidget);
  });

  testWidgets('Edit adds, renames, reorders and deletes groups; each shows '
      'only its own photos, and the last can go too', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await tester.pumpWidget(_page(shelf));
    await settle(tester);
    await openGroups(tester);
    expect(find.text('Edit'), findsNothing, reason: 'no group to edit');

    for (final name in ['Biceps', 'Selfie']) {
      if (name == 'Selfie') {
        await openGroups(tester);
        await tester.tap(find.text('Edit'));
        await settle(tester);
      }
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
    expect(find.bySemanticsLabel(RegExp('^Rename Chest')), findsOneWidget);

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
    await tester.tap(find.text('Chest').last);
    await settle(tester);
    expect(find.text('No Chest photos yet'), findsOneWidget);
    expect(_tiles(tester), isEmpty);
    await openGroups(tester);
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
    await openGroup(tester);
    await _edit(tester, 'All photos');
    expect(_tiles(tester), hasLength(3));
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
        await tester.pumpWidget(const SizedBox());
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
        for (final name in [
          for (final g in shelf.album.groups) g.name,
          for (final f in Fixed.values) f.label,
        ]) {
          final label = find.descendant(
            of: find.byType(VisualTile),
            matching: find.text(name),
          );
          final box = tester.renderObject<RenderParagraph>(label);
          final context = tester.element(label);
          expect(
            widestWord(context, name, TextStyles.headline),
            lessThanOrEqualTo(box.constraints.maxWidth),
            reason: '$name at $width dp, ${scale * 100}%',
          );
        }
      }
    }
  });

  group('framings and groups of photos deleted in the gallery', () {
    late FakeMediaStore store;
    late Directory dir;
    final kept = FoodLog.name(now);
    final gone = FoodLog.name(now.plusSeconds(60));
    late FakeImage goneImage;

    File categories() => File('${dir.path}/progress/$categoriesFile');

    PhotoAlbum open() {
      final g = store.gallery;
      return PhotoAlbum(
        FoodLog(
          LinkedShelf(
            GalleryShelf(
              g,
              g.body,
              Directory('${dir.path}/scratch'),
              deep: true,
            ),
            g,
            copies: DirShelf(Directory('${dir.path}/progress/copies')),
            shown: Directory('${dir.path}/progress/$linkedFolder'),
            file: File('${dir.path}/progress/$linksFile'),
          ),
          const SyncWriter(),
        ),
        categories(),
      );
    }

    void seed(GalleryAccess access, {bool owned = true}) {
      store.add(store.gallery.body, kept, [1], owned: owned);
      goneImage = store.add(store.gallery.body, gone, [2], owned: owned);
      store.access = access;
      categories()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'version': 2,
            'categories': [
              {'id': 1, 'name': 'Front'},
            ],
            'photos': {kept: 1, gone: 1},
            'frames': {
              kept: [0.5, -1.0, 2.0],
              gone: [0.5, -1.0, 2.0],
            },
          }),
        );
    }

    Set<String> framed() {
      final read = open();
      return {
        for (final n in [kept, gone])
          if (read.framing(File(n)) != whole) n,
      };
    }

    Set<String> grouped() =>
        ((jsonDecode(categories().readAsStringSync())
                    as Map<String, Object?>)['photos']!
                as Map<String, Object?>)
            .keys
            .toSet();

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      store = FakeMediaStore();
      dir = Directory.systemTemp.createTempSync('pruned');
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    testWidgets('are dropped when the page opens on a full gallery listing '
        'without the photo', (tester) async {
      await screen(tester);
      seed(GalleryAccess.full, owned: false);
      store.images.remove(goneImage);
      await tester.pumpWidget(
        host(
          ProgressScreen(
            album: open(),
            source: FakePhotos(),
            gallery: store.gallery,
            now: () => now,
            takenAt: (_) async => null,
            onBack: () {},
          ),
        ),
      );
      await settle(tester);
      expect(framed(), {kept});
      expect(grouped(), {kept});
    });

    testWidgets('a photo chosen in a group stays in it when Back leaves '
        'the group while the photo is still copied', (tester) async {
      await screen(tester);
      const uri = 'content://media/picker/0/7';
      store
        ..access = GalleryAccess.full
        ..phone[uri] = [7]
        ..pickable = [uri]
        ..stall = Completer();
      final biceps = open().create('Biceps');
      Widget page() => host(
        ProgressScreen(
          album: open(),
          source: FakePhotos(),
          gallery: store.gallery,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      );
      await tester.pumpWidget(page());
      await settle(tester);
      await openGroup(tester, 'Biceps');
      await _addPhoto(tester);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await settle(tester);
      expect(store.copying.isCompleted, isTrue);
      await _back(tester);
      store.stall!.complete();
      await settle(tester);
      final read = open();
      await read.load();
      expect(read.of(biceps.id), hasLength(1));
      expect(read.of(null), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(page());
      await settle(tester);
      await openGroup(tester, 'Biceps');
      await _edit(tester, 'All photos');
      expect(_tiles(tester), hasLength(1));
    });

    for (final access in [GalleryAccess.none, GalleryAccess.partial]) {
      test('are kept with ${access.name} access, though the app still lists '
          'its own photos', () async {
        seed(access);
        store.images.remove(goneImage);
        await open().load();
        expect(framed(), {kept, gone});
        expect(grouped(), {kept, gone});
      });
    }

    test('are kept when the listing fails after a good one', () async {
      seed(GalleryAccess.full, owned: false);
      final album = open();
      await album.load();
      store
        ..images.remove(goneImage)
        ..failList = true;
      await album.load();
      expect(framed(), {kept, gone});
      expect(grouped(), {kept, gone});
    });

    test('are kept when a full listing comes back empty', () async {
      seed(GalleryAccess.full, owned: false);
      store.images.clear();
      await open().load();
      expect(framed(), {kept, gone});
      expect(grouped(), {kept, gone});
    });

    test('are kept when a full gallery listing comes back empty beside a '
        'copy the app holds', () async {
      seed(GalleryAccess.full, owned: false);
      store.images.clear();
      File('${dir.path}/progress/copies/${FoodLog.name(now.plusSeconds(120))}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([3]);
      await open().load();
      expect(framed(), {kept, gone});
      expect(grouped(), {kept, gone});
    });
  });
}

final class _Lowercase implements PhotoShelf {
  _Lowercase(this.inner);

  final DirShelf inner;

  @override
  List<Shelved> get items => inner.items;

  @override
  List<({String name, String folder})> get unseen => inner.unseen;

  @override
  Future<void> refresh() => inner.refresh();

  @override
  File scratch(String name) => inner.scratch(name);

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) =>
      inner.put(photo, name, folder.toLowerCase(), at);

  @override
  Future<bool> remove(List<File> photos) => inner.remove(photos);

  @override
  Future<bool> move(List<File> photos, String folder) =>
      inner.move(photos, folder.toLowerCase());
}
