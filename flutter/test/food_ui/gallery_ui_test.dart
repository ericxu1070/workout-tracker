import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';

import '../account/keep_fixtures.dart' as keep;
import '../food/fake_media_store.dart';
import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';

/// The progress photos over [media]'s gallery, as on Android.
({PhotoAlbum album, Widget page}) _progress(
  FakeMediaStore media,
  Directory dir,
) {
  final album = PhotoAlbum(
    FoodLog(
      GalleryShelf(
        media.gallery,
        bodyFolder,
        Directory('${dir.path}/scratch'),
        deep: true,
      ),
      const SyncWriter(),
    ),
    File('${dir.path}/$categoriesFile'),
  );
  return (
    album: album,
    page: keep.host(
      ProgressScreen(
        album: album,
        gallery: media.gallery,
        source: keep.FakePhotos(),
        now: () => keep.now,
        takenAt: (_) async => null,
        onBack: () {},
      ),
    ),
  );
}

Future<void> _food(WidgetTester tester, Kit kit, Recorder log) async {
  surface(tester, 360, 1600);
  await tester.pumpWidget(app(food(kit, log)));
  await tester.pumpAndSettle();
}

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('gallery_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  group('progress photos from an earlier install', () {
    testWidgets('an empty album offers Allow access; once allowed, the '
        'earlier photos show in their own groups', (tester) async {
      final media = FakeMediaStore()
        ..grant = GalleryAccess.full
        ..add(
          '$bodyFolder/Biceps',
          '20300212T080000-0700.jpg',
          keep.silhouette(0x2f3b4c, 0xc8b8a6, 58),
          owned: false,
        );
      final p = _progress(media, dir);
      await keep.screen(tester);
      await tester.pumpWidget(p.page);
      await keep.settle(tester);
      expect(find.text('No progress photos yet'), findsOneWidget);
      expect(find.text('Photos from before?'), findsOneWidget);
      await tester.tap(find.text('Allow access'));
      await keep.settle(tester);
      expect(find.text('Photos from before?'), findsNothing);
      expect(find.text('Biceps'), findsOneWidget);
      await tester.tap(find.text('Biceps'));
      await keep.settle(tester);
      expect(find.text('Feb 12'), findsOneWidget);
      expect([for (final g in p.album.groups) g.name], ['Biceps']);
    });

    testWidgets('a refusal says plainly what shows and how to change it', (
      tester,
    ) async {
      final media = FakeMediaStore();
      await keep.screen(tester);
      await tester.pumpWidget(_progress(media, dir).page);
      await keep.settle(tester);
      await tester.tap(find.text('Allow access'));
      await keep.settle(tester);
      expect(find.text('No access to your photos'), findsOneWidget);
      expect(
        find.text(
          'Repsilon shows only the photos it saved since it was installed. '
          'To see the rest, allow Photos for Repsilon in Android Settings.',
        ),
        findsOneWidget,
      );
      expect(find.text('Allow access'), findsNothing);
      expect(find.text('No progress photos yet'), findsOneWidget);
    });

    testWidgets('with only picked photos allowed it offers to choose more', (
      tester,
    ) async {
      final media = FakeMediaStore()..access = GalleryAccess.partial;
      await keep.screen(tester);
      await tester.pumpWidget(_progress(media, dir).page);
      await keep.settle(tester);
      expect(find.text('Some photos may not show'), findsOneWidget);
      expect(find.text('Choose more photos'), findsOneWidget);
    });

    testWidgets('with every photo allowed, or once the album has a photo, it '
        'asks nothing', (tester) async {
      final media = FakeMediaStore()..access = GalleryAccess.full;
      await keep.screen(tester);
      await tester.pumpWidget(_progress(media, dir).page);
      await keep.settle(tester);
      expect(find.text('No progress photos yet'), findsOneWidget);
      expect(find.text('Allow access'), findsNothing);

      final own = FakeMediaStore()
        ..add('$bodyFolder/Body', '20300212T080000-0700.jpg', [1]);
      final p = _progress(own, dir);
      await p.album.photos.load();
      await tester.pumpWidget(p.page);
      await keep.settle(tester);
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await keep.settle(tester);
      expect(own.calls, isNot(contains('galleryAccess')));
    });
  });

  testWidgets('a deleted progress photo leaves the gallery once Undo is '
      'gone, and not before', (tester) async {
    final media = FakeMediaStore()
      ..add(
        bodyFolder,
        '20300212T080000-0700.jpg',
        keep.silhouette(0x2f3b4c, 0xc8b8a6, 58),
      );
    final p = _progress(media, dir);
    await p.album.photos.load();
    await keep.screen(tester);
    await tester.pumpWidget(p.page);
    await keep.settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Progress photo, ')));
    await keep.settle(tester);
    await tester.tap(find.text('Delete'));
    await keep.settle(tester);
    expect(find.text('Photo deleted'), findsOneWidget);
    expect(media.images, hasLength(1));
    await tester.tap(find.text('Undo'));
    await keep.settle(tester);
    expect(media.images, hasLength(1));
    await tester.tap(find.bySemanticsLabel(RegExp('^Progress photo, ')));
    await keep.settle(tester);
    await tester.tap(find.text('Delete'));
    await keep.settle(tester);
    await tester.pump(const Duration(seconds: 9));
    await keep.settle(tester);
    expect(media.images, isEmpty);
    expect(find.text('No progress photos yet'), findsOneWidget);
  });

  testWidgets('renaming a group moves its photos into the new folder', (
    tester,
  ) async {
    final media = FakeMediaStore()
      ..add('$bodyFolder/Arms', '20300212T080000-0700.jpg', [1]);
    final p = _progress(media, dir);
    await p.album.photos.load();
    p.album.sync();
    final arms = p.album.groups.last;
    expect(arms.name, 'Arms');
    expect(await p.album.rename(arms.id, 'Biceps'), isTrue);
    expect(media.namesIn('$bodyFolder/Biceps'), ['20300212T080000-0700.jpg']);
    expect(p.album.of(arms.id), hasLength(1));
    media
      ..access = GalleryAccess.full
      ..add('$bodyFolder/Biceps', '20300213T080000-0700.jpg', [2], owned: false)
      ..consent = false;
    await p.album.photos.load();
    expect(await p.album.rename(arms.id, 'Arms'), isFalse);
    expect([for (final g in p.album.groups) g.name], ['Biceps', 'Arms']);
    expect(p.album.of(arms.id), hasLength(1));
    expect(await p.album.delete(arms.id), isFalse);
    expect(p.album.groups, hasLength(2));
  });

  test('an ungrouped photo goes right in Pictures/Repsilon/Body and reads '
      'back ungrouped; a thumbnail goes in its group\'s folder, the old one '
      'deleted first, and moves with a rename', () async {
    final media = FakeMediaStore();
    final p = _progress(media, dir);
    p.album.sync();
    File pick() => File('${dir.path}/pick.jpg')..writeAsBytesSync([1, 2, 3]);
    await p.album.add(null, pick(), keep.now);
    expect(media.namesIn(bodyFolder), ['20300314T150700-0700.jpg']);
    final arms = p.album.create('Arms');
    await p.album.add(arms.id, pick(), keep.now);
    await p.album.choose(arms.id, pick(), keep.now);
    await p.album.choose(arms.id, pick(), keep.now);
    expect(media.namesIn('$bodyFolder/Arms'), [
      '20300314T150701-0700.jpg',
      thumbnailName,
    ]);
    final again = _progress(media, dir).album;
    await again.photos.load();
    again.sync();
    expect(again.of(null), hasLength(1));
    expect(again.of(arms.id), hasLength(1));
    expect(again.chosen(arms.id), isNotNull);
    expect(await again.rename(arms.id, 'Biceps'), isTrue);
    expect(media.namesIn('$bodyFolder/Biceps'), [
      '20300314T150701-0700.jpg',
      thumbnailName,
    ]);
    expect(again.chosen(arms.id)?.path, endsWith(thumbnailName));
  });

  test('an album from before groups keeps Body while its gallery folder '
      'has a photo, and drops it once, when it has none', () async {
    for (final photos in [1, 0]) {
      final media = FakeMediaStore();
      if (photos > 0) {
        media.add('$bodyFolder/Body', '20300212T080000-0700.jpg', [1]);
      }
      final file = File('${dir.path}/$categoriesFile')
        ..writeAsStringSync(
          '{"categories":[{"id":1,"name":"Body"},{"id":2,"name":"Arms"}],'
          '"photos":{}}',
        );
      final p = _progress(media, dir);
      await p.album.photos.load();
      p.album.sync();
      expect([
        for (final g in p.album.groups) g.name,
      ], photos > 0 ? ['Body', 'Arms'] : ['Arms']);
      expect(p.album.of(null), isEmpty);
      expect(file.readAsStringSync(), contains('"version":2'));
    }
  });

  test('an album writes nothing until its page opens, so apps built at '
      'once share no file', () {
    _progress(FakeMediaStore(), dir);
    expect(File('${dir.path}/$categoriesFile').existsSync(), isFalse);
  });

  testWidgets('renaming a group in Edit leaves one group of that name, '
      'though the move shows its folder first', (tester) async {
    final media = FakeMediaStore()
      ..add('$bodyFolder/Body', '20300211T080000-0700.jpg', [1])
      ..add('$bodyFolder/Side', '20300212T080000-0700.jpg', [2]);
    final p = _progress(media, dir);
    await keep.screen(tester);
    await tester.pumpWidget(p.page);
    await keep.settle(tester);
    for (final step in [
      find.bySemanticsLabel('Edit'),
      find.text('Groups'),
      find.text('Edit'),
      find.bySemanticsLabel(RegExp('^Rename Side')),
    ]) {
      await tester.tap(step);
      await keep.settle(tester);
    }
    await tester.enterText(find.byType(EditableText), 'Arms');
    await keep.settle(tester);
    await tester.tap(find.text('Save name'));
    await keep.settle(tester);
    expect(media.namesIn('$bodyFolder/Arms'), ['20300212T080000-0700.jpg']);
    expect([for (final g in p.album.groups) g.name], ['Body', 'Arms']);
  });

  group('meals from an earlier install', () {
    testWidgets('a day whose log names a photo the gallery does not show '
        'offers Allow access; the estimate stays in the log, unshown', (
      tester,
    ) async {
      final media = FakeMediaStore()..grant = GalleryAccess.full;
      final kit = Kit(gallery: media.gallery);
      media.add(
        mealsFolder,
        FoodLog.name(oatmeal),
        plate(0x3d4b5c, 0xc9b79c),
        owned: false,
      );
      final log = Recorder(() => now, foodSeed);
      await _food(tester, kit, log);
      expect(find.text('No meals yet today'), findsOneWidget);
      expect(find.text('Photos from before?'), findsOneWidget);
      expect(find.text('Oatmeal'), findsNothing);
      expect(log.state.foodEstimates.keys, contains(FoodLog.name(oatmeal)));
      await tester.tap(find.text('Allow access'));
      await tester.pumpAndSettle();
      expect(find.text('Photos from before?'), findsNothing);
      expect(find.text('Oatmeal'), findsOneWidget);
      expect(find.text('No meals yet today'), findsNothing);
    });

    testWidgets('a day with every photo it names shows no note, and a log '
        'without photos asks nothing', (tester) async {
      final media = FakeMediaStore();
      final kit = Kit(gallery: media.gallery);
      await _food(tester, kit, Recorder(() => now));
      expect(find.text('Photos from before?'), findsNothing);
      expect(media.calls, isNot(contains('galleryAccess')));
    });

    testWidgets('deleting a meal deletes its gallery item', (tester) async {
      final media = FakeMediaStore();
      final kit = Kit(gallery: media.gallery);
      media.add(mealsFolder, FoodLog.name(oatmeal), plate(0x3d4b5c, 0xc9b79c));
      await kit.food.load();
      await _food(tester, kit, Recorder(() => now, foodSeed));
      await tester.tap(find.text('Oatmeal'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Delete meal'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Delete meal').last);
      await tester.pumpAndSettle();
      expect(media.images, isEmpty);
      expect(find.text('No meals yet today'), findsOneWidget);
    });
  });
}
