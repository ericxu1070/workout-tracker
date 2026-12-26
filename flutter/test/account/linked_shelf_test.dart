import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food_ui/photos.dart' show CopyPhotoWriter;

import '../food/fake_media_store.dart';
import '../food_ui/fixtures.dart' show FakePhotos, SyncWriter;
import 'keep_fixtures.dart' show host, now, openGroup, screen, settle;

const _local =
    'content://media/picker/0/com.android.providers.media.photopicker/media/41';
const _cloud =
    'content://media/picker/0/com.google.android.apps.photos.cloudpicker/media/9';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Choose photo links the photo picked on this phone, the viewer '
      'offers Remove, and once the original is gone it still shows the '
      'app\'s copy and says so', (tester) async {
    await screen(tester);
    final store = FakeMediaStore();
    final dir = Directory.systemTemp.createTempSync('linked');
    addTearDown(() => dir.deleteSync(recursive: true));
    final g = store.gallery;
    final album = PhotoAlbum(
      FoodLog(
        LinkedShelf(
          GalleryShelf(g, g.body, Directory('${dir.path}/scratch'), deep: true),
          g,
          copies: DirShelf(Directory('${dir.path}/progress/copies')),
          shown: Directory('${dir.path}/progress/$linkedFolder'),
          file: File('${dir.path}/progress/$linksFile'),
        ),
        const SyncWriter(),
      ),
      File('${dir.path}/progress/$categoriesFile'),
    );
    store
      ..phone[_local] = [1, 2, 3]
      ..pickable = [_local];
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: album,
          source: FakePhotos(),
          gallery: g,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester, 'Face');
    await tester.tap(find.bySemanticsLabel('Add photo'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Choose photo').last);
    await settle(tester);
    expect(store.images, isEmpty);
    final [shot] = album.photos.meals();
    expect(album.linked(shot.file), isTrue);
    await tester.tap(find.bySemanticsLabel('Edit'));
    await settle(tester);
    expect(find.text('Remove this photo'), findsOneWidget);
    await tester.tap(find.text('All photos'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Progress photo, ')).last);
    await settle(tester);
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('This photo is no longer on this phone.'), findsNothing);

    store.phone.remove(_local);
    await album.photos.load();
    await (album.photos.shelf as LinkedShelf).checked;
    await tester.pump();
    await settle(tester);
    expect(
      find.text('The original is no longer on this phone.'),
      findsOneWidget,
    );
    expect(find.text('This photo is no longer on this phone.'), findsNothing);
    expect(shot.file.readAsBytesSync(), [1, 2, 3]);
    expect(find.text('Frame'), findsOneWidget);

    shot.file.deleteSync();
    await album.photos.load();
    await (album.photos.shelf as LinkedShelf).checked;
    await tester.pump();
    await settle(tester);
    expect(find.text('This photo is no longer on this phone.'), findsOneWidget);
    expect(find.text('Frame'), findsNothing);
    expect(find.text('Remove'), findsOneWidget);
  });

  testWidgets('Choose photo adds every picked photo it can copy and says how '
      'many it could not', (tester) async {
    await screen(tester);
    final store = FakeMediaStore();
    final dir = Directory.systemTemp.createTempSync('linked');
    addTearDown(() => dir.deleteSync(recursive: true));
    final g = store.gallery;
    final album = PhotoAlbum(
      FoodLog(
        LinkedShelf(
          GalleryShelf(g, g.body, Directory('${dir.path}/scratch'), deep: true),
          g,
          copies: DirShelf(Directory('${dir.path}/progress/copies')),
          shown: Directory('${dir.path}/progress/$linkedFolder'),
          file: File('${dir.path}/progress/$linksFile'),
        ),
        const SyncWriter(),
      ),
      File('${dir.path}/progress/$categoriesFile'),
    );
    final uris = [
      for (final i in [41, 42, 43])
        '${_local.substring(0, _local.length - 2)}$i',
    ];
    store
      ..phone.addAll({
        for (final u in uris) u: [1],
      })
      ..failCopy.addAll(uris.skip(1))
      ..pickable = uris;
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: album,
          source: FakePhotos(),
          gallery: g,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester, 'Face');
    await tester.tap(find.bySemanticsLabel('Add photo'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Choose photo').last);
    await settle(tester);
    expect(album.photos.meals(), hasLength(1));
    expect(find.text('2 photos not added.'), findsOneWidget);
  });

  test('a photo picked on this phone links; a cloud-only one copies', () {
    expect(onPhone(_local), isTrue);
    expect(
      onPhone(
        'content://media/picker_get_content/0/'
        'com.android.providers.media.photopicker/media/41',
      ),
      isTrue,
    );
    expect(
      onPhone(
        'content://com.android.providers.media.documents/document/image%3A41',
      ),
      isTrue,
    );
    expect(onPhone(_cloud), isFalse);
    expect(
      onPhone('content://com.google.android.apps.photos.contentprovider/0/1'),
      isFalse,
    );
  });

  group('picked progress photos', () {
    late FakeMediaStore store;
    late Directory dir;
    late PhotoAlbum album;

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
          const CopyPhotoWriter(),
        ),
        File('${dir.path}/progress/$categoriesFile'),
      );
    }

    File picked(List<int> bytes) =>
        File('${dir.path}/picked-${bytes.first}.jpg')..writeAsBytesSync(bytes);

    List<File> copies() {
      final d = Directory('${dir.path}/progress/copies');
      return d.existsSync()
          ? d.listSync(recursive: true).whereType<File>().toList()
          : const [];
    }

    Future<void> load(PhotoAlbum a) async {
      await a.photos.load();
      await (a.photos.shelf as LinkedShelf).checked;
    }

    File linksJson() =>
        File('${dir.path}/progress/$linksFile')
          ..parent.createSync(recursive: true);

    void oldLink([String folder = '']) => linksJson().writeAsStringSync(
      jsonEncode({
        'version': 1,
        'links': [
          {'uri': _local, 'name': FoodLog.name(now), 'folder': folder},
        ],
      }),
    );

    Map<String, Object?> links() =>
        jsonDecode(File('${dir.path}/progress/$linksFile').readAsStringSync())
            as Map<String, Object?>;

    setUp(() async {
      store = FakeMediaStore();
      dir = Directory.systemTemp.createTempSync('linked');
      addTearDown(() => dir.deleteSync(recursive: true));
      album = open();
      await load(album);
    });

    test('one on this phone is linked: no gallery row, no copy, listed in '
        'its group and named in links.json', () async {
      store.phone[_local] = [1, 2, 3];
      final front = album.create('Front');
      await album.pick(front.id, picked([1, 2, 3]), _local, now);
      expect(store.images, isEmpty);
      expect(store.calls, isNot(contains('galleryInsert')));
      expect(copies(), isEmpty);
      expect(store.held, {_local});
      final [shot] = album.of(front.id);
      expect(album.linked(shot.file), isTrue);
      expect(album.missing(shot.file), isFalse);
      expect(shot.file.readAsBytesSync(), [1, 2, 3]);
      expect(links()['links'], [
        {'uri': _local, 'name': FoodLog.name(now), 'folder': 'Front'},
      ]);
    });

    test('a cloud-only one, or one Android will not let the app keep, is '
        'copied into the app, never the gallery', () async {
      store.refuse.add(_local);
      await album.pick(null, picked([4]), _cloud, now);
      await album.pick(null, picked([5]), _local, now);
      expect(store.images, isEmpty);
      expect(copies(), hasLength(2));
      expect(album.photos.meals(), hasLength(2));
      expect(album.photos.meals().any((m) => album.linked(m.file)), isFalse);
    });

    test('removing a linked photo drops the link and its grant, never the '
        'original', () async {
      store.phone[_local] = [1];
      await album.pick(null, picked([1]), _local, now);
      final [shot] = album.photos.meals();
      expect(shot.file.existsSync(), isTrue);
      expect(await album.photos.delete(shot), isTrue);
      expect(album.photos.meals(), isEmpty);
      expect(shot.file.existsSync(), isFalse);
      expect(store.phone, contains(_local));
      expect(store.released, [_local]);
      expect(links()['links'], isEmpty);
    });

    test('renaming a group moves its links', () async {
      store.phone[_local] = [1];
      final front = album.create('Front');
      await album.pick(front.id, picked([1]), _local, now);
      expect(await album.rename(front.id, 'Face'), isTrue);
      final [shot] = album.of(front.id);
      expect(shot.file.readAsBytesSync(), [1]);
      expect((links()['links']! as List<Object?>).single, {
        'uri': _local,
        'name': FoodLog.name(now),
        'folder': 'Face',
      });
    });

    test('a link whose original left the phone keeps the app\'s copy, '
        'shows as gone, after a restart too, and is still a group '
        'thumbnail', () async {
      store.phone[_local] = [1];
      final front = album.create('Front');
      await album.pick(front.id, picked([1]), _local, now);
      store.phone.remove(_local);
      await load(album);
      for (final a in [album, open()]) {
        final [shot] = a.of(front.id);
        expect(a.gone(shot.file), isTrue);
        expect(a.missing(shot.file), isFalse);
        expect(shot.file.readAsBytesSync(), [1]);
        expect(a.thumbnail(front.id)?.path, shot.file.path);
      }
      expect(links()['gone'], [_local]);
      store.phone[_local] = [1];
      await load(album);
      expect(album.gone(album.of(front.id).single.file), isFalse);
      expect(links()['gone'], isEmpty);
    });

    test('a link Android will no longer open keeps its copy and shows as '
        'gone', () async {
      store.phone[_local] = [1];
      await album.pick(null, picked([1]), _local, now);
      store.broken.add(_local);
      await load(album);
      final [shot] = album.photos.meals();
      expect(album.gone(shot.file), isTrue);
      expect(album.missing(shot.file), isFalse);
      expect(shot.file.readAsBytesSync(), [1]);
    });

    test('a link made before the app kept copies gets one on load while its '
        'original opens', () async {
      store.phone[_local] = [7, 8];
      oldLink();
      final a = open();
      final [shot] = a.photos.meals();
      expect(a.missing(shot.file), isTrue);
      await load(a);
      expect(a.missing(shot.file), isFalse);
      expect(shot.file.readAsBytesSync(), [7, 8]);
    });

    test('an empty copy, as a power cut leaves, is missing and made again '
        'from its original on load', () async {
      store.phone[_local] = [7, 8];
      oldLink();
      final a = open();
      final [shot] = a.photos.meals();
      shot.file
        ..parent.createSync(recursive: true)
        ..createSync();
      expect(a.missing(shot.file), isTrue);
      await load(a);
      expect(a.missing(shot.file), isFalse);
      expect(shot.file.readAsBytesSync(), [7, 8]);
    });

    test('an empty copy whose original is gone, or does not copy, stays as it '
        'is and shows as missing', () async {
      oldLink();
      final a = open();
      final [shot] = a.photos.meals();
      shot.file
        ..parent.createSync(recursive: true)
        ..createSync();
      await load(a);
      expect(a.gone(shot.file), isTrue);
      expect(a.missing(shot.file), isTrue);
      expect(shot.file.existsSync(), isTrue);
      store.phone[_local] = [7];
      store.failCopy.add(_local);
      await load(a);
      expect(a.missing(shot.file), isTrue);
      expect(shot.file.existsSync(), isTrue);
      expect(links()['links'], hasLength(1));
    });

    test('a copy cut off half written never shows, and the next start makes it '
        'whole', () async {
      store.phone[_local] = [7, 8];
      oldLink();
      final half = File(
        '${dir.path}/progress/$linkedFolder/${FoodLog.name(now)}.copy.part',
      );
      half
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([7]);
      final a = open();
      final [shot] = a.photos.meals();
      expect(a.missing(shot.file), isTrue);
      await load(a);
      expect(shot.file.readAsBytesSync(), [7, 8]);
      expect(half.existsSync(), isFalse);
    });

    test('a link removed while its check runs leaves no copy behind', () async {
      store.phone[_local] = [7];
      oldLink();
      final a = open();
      store.stall = Completer();
      await a.photos.load();
      final [shot] = a.photos.meals();
      expect(await a.photos.delete(shot), isTrue);
      store.stall!.complete();
      await (a.photos.shelf as LinkedShelf).checked;
      expect(shot.file.existsSync(), isFalse);
      expect(store.released, [_local]);
    });

    test(
      'a links.json that does not read is kept aside, not overwritten',
      () async {
        final f = linksJson()..writeAsStringSync('{"links": [');
        final a = open();
        store.phone[_local] = [1];
        await a.pick(null, picked([1]), _local, now);
        final [aside] = f.parent
            .listSync()
            .whereType<File>()
            .where((e) => e.path.contains('$linksFile.bad-'))
            .toList();
        expect(aside.readAsStringSync(), '{"links": [');
        expect(links()['links'], hasLength(1));
      },
    );

    test('a copy that fails while the original opens never marks the link '
        'gone', () async {
      store.phone[_local] = [7];
      store.failCopy.add(_local);
      oldLink();
      final a = open();
      await load(a);
      final [shot] = a.photos.meals();
      expect(a.gone(shot.file), isFalse);
      expect(a.missing(shot.file), isTrue);
      store.failCopy.clear();
      await load(a);
      expect(a.missing(shot.file), isFalse);
      expect(shot.file.readAsBytesSync(), [7]);
    });

    test('a load clears files in the copies folder that no link names, and '
        'keeps every one a link names', () async {
      store.phone[_local] = [1];
      final front = album.create('Front');
      await album.pick(front.id, picked([1]), _local, now);
      final [shot] = album.of(front.id);
      final linked = Directory('${dir.path}/progress/$linkedFolder');
      final stray = [
        File('${shot.file.path}.part'),
        File('${shot.file.path}.raw'),
        File('${linked.path}/Front/20200101T000000-0800.jpg'),
        File('${linked.path}/Gone/20200101T000000-0800.jpg'),
      ];
      for (final f in stray) {
        f
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync([9]);
      }
      await load(album);
      expect(stray.where((f) => f.existsSync()), isEmpty);
      expect(shot.file.readAsBytesSync(), [1]);
    });

    test('copies stay when links.json did not read or is missing, after '
        'a restart too', () async {
      final kept =
          File(
              '${dir.path}/progress/$linkedFolder/Front/20200101T000000-0800.jpg',
            )
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync([5]);
      final parts = [
        for (final end in [
          'part',
          'copy.part.raw',
          'copy.part.part',
          'copy.part.part-a1B2c3',
        ])
          File('${kept.path}.$end')..writeAsBytesSync([6]),
      ];
      linksJson().writeAsStringSync('{"links": [');
      store.phone[_local] = [1];
      final a = open();
      await a.pick(null, picked([1]), _local, now);
      await load(a);
      await load(open());
      expect(kept.readAsBytesSync(), [5]);
      expect(parts.where((f) => f.existsSync()), isEmpty);
      linksJson().deleteSync();
      final b = open();
      await load(b);
      expect(kept.readAsBytesSync(), [5]);
      expect(b.photos.meals(), hasLength(2));
    });

    File keptCopy(String folder, [List<int> bytes = const [5]]) =>
        File('${dir.path}/progress/$linkedFolder/$folder/${FoodLog.name(now)}')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(bytes);

    test('a kept copy whose links.json did not read shows after a restart, '
        'as a photo whose original is gone, and Remove deletes it', () async {
      final kept = keptCopy('Front');
      linksJson().writeAsStringSync('{"links": [');
      await load(open());
      final a = open();
      await load(a);
      final [shot] = a.photos.meals();
      expect(shot.file.path, kept.path);
      expect(a.linked(shot.file), isTrue);
      expect(a.gone(shot.file), isTrue);
      expect(a.missing(shot.file), isFalse);
      expect(a.of(a.create('Front').id).single.file.path, kept.path);
      expect(await a.photos.delete(shot), isTrue);
      expect(kept.existsSync(), isFalse);
      expect(store.released, isEmpty);
      expect(links()['links'], isEmpty);
    });

    test('a kept copy is linked again to the uri and group the newest set-'
        'aside links.json still gives for it', () async {
      final kept = keptCopy('Front');
      final name = FoodLog.name(now);
      final progress = '${dir.path}/progress';
      File('$progress/$linksFile.bad-1').writeAsStringSync(
        jsonEncode({
          'links': [
            {'uri': _cloud, 'name': name, 'folder': 'Front'},
          ],
        }),
      );
      File('$progress/$linksFile.bad-2').writeAsStringSync(
        '{"version":1,"links":[{"uri":"${_local.replaceAll('/', r'\/')}",'
        '"name":"$name","folder":"Front"},{"uri":"content://x","na',
      );
      store.phone[_local] = [5];
      final a = open();
      await load(a);
      final [shot] = a.of(a.create('Front').id);
      expect(shot.file.path, kept.path);
      expect(a.gone(shot.file), isFalse);
      expect(links()['links'], [
        {'uri': _local, 'name': name, 'folder': 'Front'},
      ]);
      expect(await a.photos.delete(shot), isTrue);
      expect(store.released, [_local]);
    });

    test('a set-aside entry cut off before its folder gives no uri to a '
        'kept copy at the root', () async {
      keptCopy('');
      File('${dir.path}/progress/$linksFile.bad-1').writeAsStringSync(
        '{"links":[{"uri":"${_local.replaceAll('/', r'\/')}",'
        '"name":"${FoodLog.name(now)}","fol',
      );
      final a = open();
      await load(a);
      expect(a.gone(a.photos.meals().single.file), isTrue);
      expect(links()['links'], [
        {'uri': '', 'name': FoodLog.name(now), 'folder': ''},
      ]);
    });

    test('a kept copy in a group renamed after the set-aside links.json '
        'gets its uri by name, so Remove releases the grant', () async {
      final name = FoodLog.name(now);
      keptCopy('Face');
      File('${dir.path}/progress/$linksFile.bad-1').writeAsStringSync(
        jsonEncode({
          'links': [
            {'uri': _local, 'name': name, 'folder': 'Front'},
          ],
        }),
      );
      store.phone[_local] = [5];
      final a = open();
      await load(a);
      expect(links()['links'], [
        {'uri': _local, 'name': name, 'folder': 'Face'},
      ]);
      final [shot] = a.of(a.create('Face').id);
      expect(await a.photos.delete(shot), isTrue);
      expect(store.released, [_local]);
    });

    test('a name in two set-aside groups with different uris gives a kept '
        'copy in a third group no uri', () async {
      final name = FoodLog.name(now);
      keptCopy('Side');
      File('${dir.path}/progress/$linksFile.bad-1').writeAsStringSync(
        jsonEncode({
          'links': [
            {'uri': _local, 'name': name, 'folder': 'Front'},
            {'uri': _cloud, 'name': name, 'folder': 'Back'},
          ],
        }),
      );
      await load(open());
      expect(links()['links'], [
        {'uri': '', 'name': name, 'folder': 'Side'},
      ]);
    });

    test('restoring kept copies deletes no file', () async {
      keptCopy('Front');
      keptCopy('');
      File('${dir.path}/progress/$linkedFolder/a/b/${FoodLog.name(now)}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([1]);
      File('${dir.path}/progress/$linksFile.bad-1').writeAsStringSync('{');
      linksJson().writeAsStringSync('[');
      List<String> files() => [
        for (final f in dir.listSync(recursive: true).whereType<File>())
          if (!f.path.endsWith(linksFile)) f.path,
      ];
      final before = files();
      await load(open());
      await load(open());
      expect(files(), containsAll(before));
    });

    test('keepStrays clears once every kept copy shows, and a file nested '
        'deeper than a group is left alone', () async {
      keptCopy('Front');
      final deep =
          File('${dir.path}/progress/$linkedFolder/a/b/${FoodLog.name(now)}')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync([1]);
      linksJson().writeAsStringSync('{"links": [');
      await load(open());
      expect(links()['keepStrays'], isNull);
      await load(open());
      expect(deep.existsSync(), isTrue);
      expect(open().photos.meals(), hasLength(1));
    });

    test('a group renamed while a link\'s first copy is written keeps the '
        'copy with the moved link', () async {
      store.phone[_local] = [7];
      final front = album.create('Front');
      oldLink('Front');
      final a = open();
      store.stall = Completer();
      await a.photos.load();
      await store.copying.future;
      expect(await a.rename(front.id, 'Face'), isTrue);
      store.stall!.complete();
      await (a.photos.shelf as LinkedShelf).checked;
      final [shot] = a.of(front.id);
      expect(shot.file.path, contains('/Face/'));
      expect(shot.file.readAsBytesSync(), [7]);
      expect(
        File(shot.file.path.replaceFirst('/Face/', '/Front/')).existsSync(),
        isFalse,
      );
    });

    test('the start-up move into the gallery leaves the app copies', () async {
      store.phone[_local] = [3];
      await album.pick(null, picked([3]), _local, now);
      await album.pick(null, picked([4]), _cloud, now);
      final moved = await moveIntoGallery(
        store.gallery,
        food: Directory('${dir.path}/food'),
        progress: Directory('${dir.path}/progress'),
        firstCategory: firstCategory,
        scratch: Directory('${dir.path}/scratch'),
      );
      expect(moved.moved, 0);
      expect(copies(), hasLength(1));
      expect(
        album.photos
            .meals()
            .where((m) => album.linked(m.file))
            .single
            .file
            .existsSync(),
        isTrue,
      );
      expect(store.images, isEmpty);
    });
  });
}
