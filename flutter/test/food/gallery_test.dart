import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/log/time.dart';

import 'fake_media_store.dart';

final _noon = Stamp(Day(2030, 3, 14), 12 * 3600 + 30 * 60, -7 * 3600);
const _base = '20300314T123000-0700';

final class _CopyWriter implements MealPhotoWriter {
  @override
  Future<void> write(File source, File out, Stamp at) async {
    final bytes = source.readAsBytesSync();
    if (bytes.isEmpty) throw const FormatException('not a photo');
    out.writeAsBytesSync(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMediaStore media;
  late Directory dir;
  var n = 0;

  setUp(() {
    media = FakeMediaStore();
    dir = Directory.systemTemp.createTempSync('gallery');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  File photo([String body = 'jpeg']) =>
      File('${dir.path}/cam${n++}.jpg')..writeAsStringSync(body);

  FoodLog meals() => FoodLog(
    GalleryShelf(media.gallery, mealsFolder, Directory('${dir.path}/scratch')),
    _CopyWriter(),
  );

  FoodLog body() => FoodLog(
    GalleryShelf(
      media.gallery,
      bodyFolder,
      Directory('${dir.path}/scratch'),
      deep: true,
    ),
    _CopyWriter(),
  );

  group('the gallery is the store', () {
    test('a meal photo is written once, into Pictures/Repsilon/Meals, under '
        'its time, and nothing stays in the app', () async {
      final log = meals();
      final cam = photo('plate');
      final meal = await log.add([cam, photo('side')], _noon);
      expect(media.namesIn(mealsFolder), ['$_base.jpg', '${_base}_2.jpg']);
      expect(cam.existsSync(), isFalse);
      expect(Directory('${dir.path}/scratch').listSync(), isEmpty);
      expect(meal.file.readAsStringSync(), 'plate');
      expect(log.meals(), [meal]);
      expect(media.calls.where((c) => c == 'galleryInsert'), hasLength(2));
    });

    test('a failed insert leaves no file behind and no meal', () async {
      media.failInsert.add('$_base.jpg');
      final log = meals();
      final cam = photo();
      await expectLater(log.add([cam], _noon), throwsA(anything));
      expect(log.meals(), isEmpty);
      expect(media.images, isEmpty);
      expect(Directory('${dir.path}/scratch').listSync(), isEmpty);
      expect(cam.existsSync(), isTrue, reason: 'the shot is kept to retry');
    });

    test('the list is read from the gallery: a photo deleted or moved out in '
        'the gallery app is gone after the next read', () async {
      final log = meals();
      final a = media.add(mealsFolder, '$_base.jpg', [1, 2]);
      media.add(mealsFolder, '20300314T183000-0700.jpg', [3]);
      media.add(mealsFolder, 'IMG_0001.jpg', [4]);
      media.add(oldMealsFolder, '20300313T183000-0700.jpg', [5]);
      media.add(galleryRoot, '20300312T183000-0700.jpg', [6]);
      await log.load();
      expect(
        [for (final m in log.meals()) m.at],
        [_noon, Stamp(_noon.date, 18 * 3600 + 30 * 60, _noon.offset)],
      );
      var told = 0;
      log.addListener(() => told++);
      media.images.remove(a);
      await log.load();
      expect(log.meals(), hasLength(1));
      expect(told, 1);
    });

    test('a failed read keeps the photos as they were', () async {
      final log = meals();
      media.add(mealsFolder, '$_base.jpg', [1]);
      await log.load();
      media
        ..add(mealsFolder, '20300314T183000-0700.jpg', [3])
        ..failList = true;
      var told = 0;
      log.addListener(() => told++);
      await log.load();
      expect(log.meals(), hasLength(1));
      expect(told, 0);
    });

    test('body photos list a folder per category, one level deep', () async {
      final log = body();
      media.add('$bodyFolder/Body', '$_base.jpg', [1]);
      media.add('$bodyFolder/Biceps', '20300315T080000-0700.jpg', [2]);
      media.add('$bodyFolder/Biceps/old', '20300316T080000-0700.jpg', [3]);
      media.add(galleryRoot, '20300317T080000-0700.jpg', [4]);
      await log.load();
      expect(
        [for (final m in log.meals()) log.folderOf(m.file)],
        ['Body', 'Biceps'],
      );
      await log.add([photo()], _noon.plusSeconds(3600), 'Back');
      expect(media.namesIn('$bodyFolder/Back'), ['20300314T133000-0700.jpg']);
    });

    test('deleting a photo this install wrote deletes its gallery item '
        'without asking', () async {
      final log = meals();
      final meal = await log.add([photo()], _noon);
      expect(await log.delete(meal), isTrue);
      expect(media.images, isEmpty);
      expect(media.asked, isEmpty);
      expect(log.meals(), isEmpty);
    });

    test('deleting a photo an earlier install wrote asks the user, and a '
        'refusal keeps it', () async {
      final log = meals();
      media
        ..access = GalleryAccess.full
        ..add(mealsFolder, '$_base.jpg', [1], owned: false);
      await log.load();
      media.consent = false;
      expect(await log.delete(log.meals().single), isFalse);
      expect(media.asked, hasLength(1));
      expect(log.meals(), hasLength(1));
      media.consent = true;
      expect(await log.delete(log.meals().single), isTrue);
      expect(media.asked, hasLength(2));
      expect(log.meals(), isEmpty);
    });

    test(
      'moving photos into another folder moves their gallery items',
      () async {
        final log = body();
        final shot = await log.add([photo()], _noon, 'Arms');
        expect(await log.move([shot], 'Biceps'), isTrue);
        expect(media.namesIn('$bodyFolder/Arms'), isEmpty);
        expect(media.namesIn('$bodyFolder/Biceps'), ['$_base.jpg']);
        expect(log.folderOf(log.meals().single.file), 'Biceps');
      },
    );

    test('access reads and asks through the channel', () async {
      media.grant = GalleryAccess.partial;
      expect(await media.gallery.access(), GalleryAccess.none);
      expect(await media.gallery.ask(), GalleryAccess.partial);
      expect(await media.gallery.access(), GalleryAccess.partial);
    });

    test('a category becomes a folder name a file system takes', () {
      expect(folderName(' Biceps '), 'Biceps');
      expect(folderName('Front/Back: AM?'), 'Front-Back- AM-');
      expect(folderName('..hidden'), 'hidden');
      expect(folderName('///'), '---');
      expect(folderName('  '), '-');
    });
  });

  group('the first start moves every photo into the gallery', () {
    late Directory food;
    late Directory progress;

    setUp(() {
      food = Directory('${dir.path}/food')..createSync();
      progress = Directory('${dir.path}/progress')..createSync();
    });

    File appPhoto(Directory d, String name, List<int> bytes) =>
        File('${d.path}/$name')..writeAsBytesSync(bytes);

    Future<Moved> move() => moveIntoGallery(
      media.gallery,
      food: food,
      progress: progress,
      firstCategory: 'Body',
      scratch: Directory('${dir.path}/scratch'),
    );

    test('meals into Meals and progress photos into their category, each '
        'app file deleted once its copy reads back the same', () async {
      appPhoto(food, '$_base.jpg', [1, 2, 3]);
      appPhoto(food, '${_base}_2.jpg', [4, 5]);
      File('${food.path}/$_base.jpg.uri').writeAsStringSync('content://x');
      appPhoto(food, 'notes.txt', [9]);
      appPhoto(progress, '20300101T080000-0700.jpg', [6]);
      appPhoto(progress, '20300201T080000-0700.jpg', [7, 7]);
      appPhoto(progress, '20300301T080000-0700.jpg.deleted', [8]);
      File('${progress.path}/categories.json').writeAsStringSync(
        jsonEncode({
          'categories': [
            {'id': 1, 'name': 'Body'},
            {'id': 2, 'name': 'Front/Back'},
          ],
          'photos': {'20300201T080000-0700.jpg': 2},
        }),
      );
      expect(await move(), (moved: 4, kept: 0, folded: 0));
      expect(media.namesIn(mealsFolder), ['$_base.jpg', '${_base}_2.jpg']);
      expect(media.namesIn('$bodyFolder/Body'), ['20300101T080000-0700.jpg']);
      expect(media.namesIn('$bodyFolder/Front-Back'), [
        '20300201T080000-0700.jpg',
      ]);
      expect(
        media.images
            .firstWhere((i) => i.name == '$_base.jpg')
            .file
            .readAsBytesSync(),
        [1, 2, 3, FakeMediaStore.timeMark],
      );
      expect(
        [for (final f in food.listSync()) f.uri.pathSegments.last],
        ['notes.txt'],
      );
      expect(
        [for (final f in progress.listSync()) f.uri.pathSegments.last],
        ['categories.json'],
      );
      expect(await move(), (moved: 0, kept: 0, folded: 0));
      expect(media.images, hasLength(4));
      expect(Directory('${dir.path}/scratch').listSync(), isEmpty);
    });

    test('each goes in with its name\'s time as its EXIF time when it has '
        'none; one with a time goes in as it is', () async {
      const t = FakeMediaStore.timeMark;
      appPhoto(food, '$_base.jpg', [1, 2]);
      appPhoto(food, '20300315T080000-0700.jpg', [3, t]);
      expect(await move(), (moved: 2, kept: 0, folded: 0));
      expect(
        {for (final i in media.images) i.name: i.file.readAsBytesSync()},
        {
          '$_base.jpg': [1, 2, t],
          '20300315T080000-0700.jpg': [3, t],
        },
      );
    });

    test('a failed insert keeps that app file for the next start and moves '
        'the rest', () async {
      appPhoto(food, '$_base.jpg', [1]);
      appPhoto(food, '20300315T080000-0700.jpg', [2]);
      media.failInsert.add('$_base.jpg');
      expect(await move(), (moved: 1, kept: 1, folded: 0));
      expect(File('${food.path}/$_base.jpg').existsSync(), isTrue);
      expect(media.namesIn(mealsFolder), ['20300315T080000-0700.jpg']);
      media.failInsert.clear();
      expect(await move(), (moved: 1, kept: 0, folded: 0));
      expect(food.listSync(), isEmpty);
      expect(media.namesIn(mealsFolder), hasLength(2));
    });

    test(
      'a copy that reads back short is deleted and the app file kept',
      () async {
        appPhoto(food, '$_base.jpg', [1, 2, 3]);
        media.shortInsert.add('$_base.jpg');
        expect(await move(), (moved: 0, kept: 1, folded: 0));
        expect(File('${food.path}/$_base.jpg').existsSync(), isTrue);
        expect(media.images, isEmpty);
      },
    );

    test('a copy a start inserted before it stopped is not inserted twice; '
        'one that differs keeps the app file', () async {
      appPhoto(food, '$_base.jpg', [1, 2]);
      appPhoto(food, '20300315T080000-0700.jpg', [3, 4]);
      media
        ..add(mealsFolder, '$_base.jpg', [1, 2, FakeMediaStore.timeMark])
        ..add(mealsFolder, '20300315T080000-0700.jpg', [9]);
      expect(await move(), (moved: 1, kept: 1, folded: 0));
      expect(media.namesIn(mealsFolder), hasLength(2));
      expect(File('${food.path}/$_base.jpg').existsSync(), isFalse);
      expect(
        File('${food.path}/20300315T080000-0700.jpg').existsSync(),
        isTrue,
      );
    });

    test('a meal Save to gallery copied to Pictures/Food is moved from '
        'there, never doubled', () async {
      appPhoto(food, '$_base.jpg', [1, 2, 3]);
      appPhoto(food, '20300315T080000-0700.jpg', [4, 5]);
      final same = media.add(oldMealsFolder, '$_base.jpg', [1, 2, 3]);
      media.add(oldMealsFolder, '20300315T080000-0700.jpg', [4]);
      media.add(oldMealsFolder, '20300316T080000-0700.jpg', [6]);
      expect(await move(), (moved: 2, kept: 0, folded: 2));
      expect(media.namesIn(mealsFolder), [
        '$_base.jpg',
        '20300315T080000-0700.jpg',
      ]);
      expect(media.namesIn(oldMealsFolder), ['20300316T080000-0700.jpg']);
      expect(same.folder, mealsFolder, reason: 'moved, not copied');
      expect(media.calls.where((c) => c == 'galleryInsert'), hasLength(1));
      expect(food.listSync(), isEmpty);
    });

    test(
      'a Pictures/Food copy an earlier install wrote is left alone',
      () async {
        appPhoto(food, '$_base.jpg', [1, 2, 3]);
        media
          ..access = GalleryAccess.full
          ..add(oldMealsFolder, '$_base.jpg', [1, 2, 3], owned: false);
        expect(await move(), (moved: 1, kept: 0, folded: 0));
        expect(media.namesIn(mealsFolder), ['$_base.jpg']);
        expect(media.asked, isEmpty);
      },
    );

    test('a gallery that cannot be read keeps every app file', () async {
      appPhoto(food, '$_base.jpg', [1]);
      media.failList = true;
      expect(await move(), (moved: 0, kept: 1, folded: 0));
      expect(File('${food.path}/$_base.jpg').existsSync(), isTrue);
    });
  });
}
