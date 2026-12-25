import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/photos_shelf.dart';
import 'package:repsilon/food_ui/photos.dart';

import 'photos_shelf_test.dart' show Asset, FakePhotos, channel, noon;

const g = Gallery(channel);
String nm(int i) => FoodLog.name(noon.plusSeconds(i));

List<Meal> shots(PhotoAlbum a) => [
  for (final i in [null, for (final g in a.groups) g.id]) ...a.of(i),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakePhotos photos;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('second');
    photos = FakePhotos(Directory('${dir.path}/cache'));
    addTearDown(() => dir.deleteSync(recursive: true));
  });
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));
  PhotoAlbum album() => PhotoAlbum(
    FoodLog(
      LinkedShelf(
        PhotosShelf(
          g,
          g.body,
          DirShelf(Directory('${dir.path}/progress')),
          deep: true,
        ),
        g,
        copies: DirShelf(Directory('${dir.path}/picked/copies')),
        shown: Directory('${dir.path}/picked/linked'),
        file: File('${dir.path}/picked/links.json'),
      ),
      const CopyPhotoWriter(),
    ),
    File('${dir.path}/progress/categories.json'),
  );
  Map<String, String> map(String d) => {
    if (Directory('${dir.path}/$d').existsSync())
      for (final f in Directory(
        '${dir.path}/$d',
      ).listSync(recursive: true).whereType<File>())
        f.path.substring(dir.path.length): base64Encode(f.readAsBytesSync()),
  };
  String files(String d) => jsonEncode([
    for (final e in (map(
      d,
    ).entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
      if (!e.key.endsWith('links.json')) '${e.key} ${e.value}',
  ]);
  File put(String path, List<int> b) => File('${dir.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(b);
  Asset asset(int i, String folder, List<int> b, [String? id]) =>
      Asset(id ?? 'X$i', nm(i), folder, b, 0);

  /// Front: one in Photos, one linked, one copied, and a chosen thumbnail.
  Future<(PhotoAlbum, int)> mixed() async {
    photos.assets.addAll([
      asset(1, '${g.body}/Front', [1]),
      asset(2, '${g.body}/Front', [2]),
      Asset('U', 'IMG_1.JPG', null, [3], 0),
    ]);
    final a = album();
    await a.load();
    await settle();
    a.sync();
    final id = a.groups.single.id;
    photos.links = true;
    await a.pick(id, put('src3', [3]), 'ph://U', noon.plusSeconds(3));
    await a.pick(id, put('src4', [4]), 'picked://0', noon.plusSeconds(4));
    put('progress/Front/thumbnail.jpg', [9]);
    await a.load();
    await settle();
    a.frame(a.of(id).last.file, (x: .1, y: .1, zoom: 2.0));
    expect(a.of(id), hasLength(4));
    expect(
      [for (final s in a.of(id)) a.linked(s.file)].where((l) => l),
      hasLength(1),
    );
    return (a, id);
  }

  for (final how in [
    'a mixed selection',
    'the link and one of Photos',
    'the whole group',
  ]) {
    test("Don't Allow for $how changes nothing; allowed deletes it", () async {
      final (a, id) = await mixed();
      List<Meal> chosen(PhotoAlbum a) => how == 'the link and one of Photos'
          ? [
              for (final s in a.of(id))
                if (a.linked(s.file) ||
                    a.library!.holds(s.file) && s.at == noon.plusSeconds(1))
                  s,
            ]
          : a.of(id);
      final n = chosen(a).length;
      Future<bool> run(PhotoAlbum a) =>
          how == 'the whole group' ? a.delete(id) : a.remove(chosen(a));
      final before = (files('picked'), files('progress'));
      photos.agrees = false;
      expect(await run(a), isFalse);
      expect((files('picked'), files('progress')), before);
      expect(photos.assets, hasLength(3));
      expect(a.of(id), hasLength(4));
      expect(a.groups, hasLength(1));
      photos.agrees = true;
      expect(await run(a), isTrue);
      expect(photos.assets.map((x) => x.id), contains('U'));
      if (how == 'the whole group') {
        expect(a.groups, isEmpty);
        expect(map('progress').keys.where((k) => k.endsWith('.jpg')), isEmpty);
      } else {
        expect(a.of(id), hasLength(4 - n));
        expect(map('progress'), contains('/progress/Front/thumbnail.jpg'));
      }
    });

    for (final when in ['while iOS asks', 'right after the user agrees']) {
      test(
        'killed $when for $how: nothing else is gone, and it can go on',
        () async {
          final (a, id) = await mixed();
          final before = (
            files('picked'),
            map('progress')['/progress/Front/thumbnail.jpg'],
          );
          final n = photos.assets.length;
          (when == 'while iOS asks' ? photos.hangBefore : photos.hangAfter).add(
            'galleryDelete',
          );
          List<Meal> chosen(PhotoAlbum a) => how == 'the link and one of Photos'
              ? [
                  for (final s in a.of(id))
                    if (a.linked(s.file) || a.library!.holds(s.file)) s,
                ]
              : a.of(id);
          unawaited(
            how == 'the whole group' ? a.delete(id) : a.remove(chosen(a)),
          );
          await settle();
          photos.hangBefore.clear();
          photos.hangAfter.clear();
          final b = album();
          await b.load();
          await settle();
          b.sync();
          expect((
            files('picked'),
            map('progress')['/progress/Front/thumbnail.jpg'],
          ), before);
          expect(
            photos.assets,
            hasLength(when == 'while iOS asks' ? n : n - 2),
          );
          expect(b.of(id), hasLength(when == 'while iOS asks' ? 4 : 2));
          expect(await b.delete(id), isTrue);
          expect(b.groups, isEmpty);
          expect(map('picked').keys.where((k) => k.endsWith('.jpg')), isEmpty);
          expect(photos.assets.single.id, 'U');
        },
      );
    }
  }

  test(
    'a move that fails in Photos leaves links and copies where they were',
    () async {
      final (a, id) = await mixed();
      final before = files('picked');
      photos.fail.add('galleryMove');
      expect(await a.rename(id, 'Side'), isFalse);
      expect(files('picked'), before);
      expect(a.of(id), hasLength(4));
      photos.fail.clear();
      expect(await a.rename(id, 'Side'), isTrue);
      expect(a.of(id), hasLength(4));
      expect(a.groups.single.name, 'Side');
    },
  );

  for (final where in ['both in Photos', 'in two groups', 'one in the app']) {
    test(
      'same name, other bytes, $where: both show, and only the shown one is deleted',
      () async {
        if (where == 'one in the app') {
          put('progress/${nm(1)}', [7]);
        } else {
          photos.assets.add(
            asset(1, where == 'in two groups' ? '${g.body}/Front' : g.body, [
              7,
            ], 'A'),
          );
        }
        photos.assets.add(asset(1, g.body, [8], 'B'));
        final a = album();
        await a.load();
        await settle();
        a.sync();
        List<int> bytes(Meal m) => m.file.readAsBytesSync();
        final all = [
          for (final i in [null, for (final g in a.groups) g.id]) ...a.of(i),
        ];
        expect({for (final s in all) bytes(s).single}, {7, 8});
        expect(all.every((s) => s.photos.length == 1), isTrue);
        expect(
          await a.remove([all.firstWhere((s) => bytes(s).single == 7)]),
          isTrue,
        );
        expect(photos.assets.single.bytes, [8]);
        await a.load();
        expect(bytes(shots(a).single), [8]);
      },
    );
  }

  test('a stale path never reaches another photo of that name', () async {
    photos.assets.addAll([
      asset(1, g.body, [7], 'A'),
      asset(1, g.body, [8], 'B'),
    ]);
    final a = album();
    await a.load();
    await settle();
    final gone = shots(a)
        .firstWhere((s) => s.file.readAsBytesSync().single == 7);
    photos.assets.removeWhere((x) => x.id == 'A');
    await a.load();
    expect(await a.remove([gone]), isFalse);
    expect(photos.assets.single.id, 'B');
  });

  for (final edit in ['rename', 'delete']) {
    for (final mode in ['failed', 'loading']) {
      for (final index in ['kept', 'lost']) {
        test('$edit of a group while the list $mode, index $index', () async {
          await mixed();
          if (index == 'lost') {
            File('${dir.path}/progress/photos.json').deleteSync();
          }
          final b = album();
          final id = b.groups.single.id;
          final gate = Completer<void>();
          if (mode == 'failed') {
            photos.fail.add('galleryList');
          } else {
            photos.gate = gate.future;
          }
          final loading = b.load();
          await settle();
          final before = (files('picked'), files('progress'));
          final done = edit == 'rename' ? b.rename(id, 'Side') : b.delete(id);
          await settle();
          expect((files('picked'), files('progress')), before);
          expect(photos.assets, hasLength(3));
          if (mode == 'failed') {
            expect(await done, isFalse);
            expect(b.groups.single, (id: id, name: 'Front'));
            expect(b.hidden(), 0);
            photos.fail.clear();
            await b.load();
            await settle();
            expect(b.of(id), hasLength(4));
            expect(
              edit == 'rename'
                  ? await b.rename(id, 'Side')
                  : await b.delete(id),
              isTrue,
            );
          } else {
            photos.gate = null;
            gate.complete();
            await loading;
            expect(await done, isTrue);
          }
          await b.load();
          await settle();
          b.sync();
          if (edit == 'rename') {
            expect(b.groups.single, (id: id, name: 'Side'));
            expect(b.of(id), hasLength(4));
            expect(b.chosen(id), isNotNull);
          } else {
            expect(b.groups, isEmpty);
            expect(photos.assets.single.id, 'U');
          }
        });
      }
    }
  }

  test(
    'hidden in Photos: the record stays, and the photo is back once shown',
    () async {
      photos.assets.addAll([
        asset(1, '${g.body}/Front', [1], 'A'),
        asset(2, g.body, [2], 'B'),
      ]);
      final a = album();
      await a.load();
      await settle();
      a.sync();
      final hidden = photos.assets.removeAt(0);
      await a.load();
      expect(shots(a), hasLength(1));
      expect(a.photos.shelf.unseen, isEmpty);
      final b = album();
      await b.load();
      photos.access = 'none';
      await b.load();
      expect(b.hidden(), 1);
      photos.access = 'full';
      hidden.folder = null;
      photos.assets.add(hidden);
      await b.load();
      await settle();
      expect(shots(b), hasLength(2));
      expect(b.of(b.groups.single.id).single.file.readAsBytesSync(), [1]);
      expect(
        File('${dir.path}/progress/photos.json').readAsStringSync(),
        isNot(contains('away')),
      );
    },
  );
}
