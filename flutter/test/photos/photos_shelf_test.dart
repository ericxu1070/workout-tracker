import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/photos_shelf.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/log/time.dart';

const channel = MethodChannel('test/photos');
final noon = Stamp(Day(2030, 3, 14), 12 * 3600 + 30 * 60, -7 * 3600);
const base = '20300314T123000-0700';

class Asset {
  Asset(this.id, this.name, this.folder, this.bytes, this.takenMs);
  final String id;
  final String name;
  String? folder;
  final List<int> bytes;
  final int takenMs;
}

class FakePhotos {
  FakePhotos(this.cache) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handle);
  }
  final Directory cache;
  final assets = <Asset>[];
  final calls = <String>[];
  var access = 'full';
  var grant = 'full';
  var asked = 0;
  var agrees = true;
  var offline = false;
  var corrupt = false;
  var links = false;
  Future<void>? gate;
  final fail = <String>{};
  final hangBefore = <String>{};
  final hangAfter = <String>{};
  var n = 0;

  Asset? at(String uri) =>
      assets.where((a) => 'ph://${a.id}' == uri).firstOrNull;
  String path(Asset a) => '${cache.path}/${a.id}/${a.name}';
  Map<String, Object?> row(Asset a, String folder) => {
    'uri': 'ph://${a.id}',
    'name': a.name,
    'folder': folder,
    'size': 0,
    'path': path(a),
    'owned': true,
  };

  Future<Object?> handle(MethodCall c) async {
    calls.add(c.method);
    if (hangBefore.contains(c.method)) await Completer<void>().future;
    if (c.method == 'galleryList' && gate != null) await gate;
    if (fail.contains(c.method)) throw PlatformException(code: 'photos');
    final r = answer(
      c.method,
      (c.arguments as Map?)?.cast<String, Object?>() ?? {},
    );
    if (hangAfter.contains(c.method)) await Completer<void>().future;
    return r;
  }

  Object? answer(String m, Map<String, Object?> a) {
    final full = access == 'full';
    switch (m) {
      case 'galleryAccess':
        return access;
      case 'askGalleryAccess':
        if (access == 'undetermined') {
          asked++;
          access = grant;
        }
        return access;
      case 'galleryList':
        if (!full) throw PlatformException(code: 'photos');
        final f = a['folder']! as String;
        final known = (a['known'] as Map?)?.cast<String, String>() ?? {};
        final inAlbums = [
          for (final x in assets)
            if (x.folder == f ||
                a['deep'] == true && (x.folder?.startsWith('$f/') ?? false))
              x,
        ];
        return [
          for (final x in inAlbums) row(x, x.folder!),
          for (final k in known.keys)
            if (at(k) case final x? when !inAlbums.contains(x))
              row(x, known[k]!),
        ];
      case 'galleryInsert':
        if (!full) throw PlatformException(code: 'photos');
        final x = Asset(
          'A${++n}',
          a['name']! as String,
          a['folder']! as String,
          File(a['source']! as String).readAsBytesSync(),
          a['takenMs']! as int,
        );
        assets.add(x);
        return row(x, x.folder!);
      case 'galleryFetch':
        final x = at(a['uri']! as String);
        if (!full || offline || x == null) {
          throw PlatformException(code: 'photos');
        }
        File(path(x))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(corrupt ? [0] : x.bytes);
        return path(x);
      case 'galleryDelete':
        if (!full || !agrees) return false;
        assets.removeWhere(
          (x) => (a['uris']! as List).contains('ph://${x.id}'),
        );
        return true;
      case 'galleryMove':
        if (!full) return false;
        for (final u in a['uris']! as List) {
          at(u as String)?.folder = a['folder']! as String;
        }
        return true;
      case 'linkHold':
        return links;
      case 'linkOpen':
        return !full || at(a['uri']! as String) != null;
    }
    return null;
  }
}

/// Waits until the background work under [dir] has stopped: 25 looks in a row
/// with no new call to Photos and no file added or gone. A slow machine slows
/// the looks as much as the work.
Future<void> quiet(FakePhotos photos, Directory dir) async {
  String now() => [
    '${photos.calls.length}',
    for (final e in dir.listSync(recursive: true)) e.path,
  ].join('|');
  var last = now();
  for (var same = 0, looks = 0; same < 25; looks++) {
    if (looks > 4000) fail('still busy after ${photos.calls.length} calls');
    await Future<void>.delayed(const Duration(milliseconds: 4));
    final next = now();
    same = next == last ? same + 1 : 0;
    last = next;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakePhotos photos;
  const g = Gallery(channel);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('shelf');
    photos = FakePhotos(Directory('${dir.path}/cache'));
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  Directory food() => Directory('${dir.path}/food');
  Directory progress() => Directory('${dir.path}/progress');
  PhotosShelf meals() => PhotosShelf(g, g.meals, DirShelf(food()));
  PhotosShelf body() =>
      PhotosShelf(g, g.body, DirShelf(progress()), deep: true);
  FoodLog logOf(PhotoShelf s) => FoodLog(s, const CopyPhotoWriter());
  File shot(List<int> b) =>
      File('${dir.path}/cam${b.hashCode}.jpg')..writeAsBytesSync(b);
  File old(String path, List<int> b) => File('${dir.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(b);
  List<String> own(Directory d) => [
    for (final f
        in d.existsSync()
            ? d.listSync(recursive: true).whereType<File>()
            : <File>[])
      if (f.path.endsWith('.jpg')) f.path.substring(d.path.length + 1),
  ]..sort();
  Future<void> settle() => quiet(photos, dir);

  /// The one photo is safe somewhere, shown once, and in Photos at most once.
  Future<void> whole(FoodLog log, List<int> bytes) async {
    expect(log.meals(), hasLength(1));
    expect(log.meals().single.photos, hasLength(1));
    expect(log.meals().single.file.readAsBytesSync(), bytes);
    expect(photos.assets.length, lessThanOrEqualTo(1));
  }

  test('a new meal goes to Photos, reads back, and leaves the app', () async {
    final log = logOf(meals());
    final m = await log.add([
      shot([1, 2]),
    ], noon);
    expect(photos.assets.single.name, '$base.jpg');
    expect(photos.assets.single.folder, 'Pictures/Repsilon/Meals');
    expect(photos.assets.single.takenMs, noon.epochSecond * 1000);
    expect(own(food()), isEmpty);
    expect(m.file.readAsBytesSync(), [1, 2]);
    await whole(log, [1, 2]);
  });

  final kills = <String, void Function(FakePhotos)>{
    'before the insert': (p) => p.hangBefore.add('galleryInsert'),
    'after the insert, before it answers': (p) =>
        p.hangAfter.add('galleryInsert'),
    'before the read back': (p) => p.hangBefore.add('galleryFetch'),
    'after the read back, before the delete': (p) =>
        p.hangAfter.add('galleryFetch'),
    'while listing': (p) => p.hangBefore.add('galleryList'),
  };
  for (final MapEntry(key: at, value: hang) in kills.entries) {
    test('killed $at: a rerun neither loses nor doubles it', () async {
      old('food/$base.jpg', [1, 2]);
      hang(photos);
      final first = logOf(meals());
      unawaited(first.load());
      await settle();
      expect(own(food()), ['$base.jpg'], reason: 'the app copy is still there');
      photos.hangBefore.clear();
      photos.hangAfter.clear();
      final second = logOf(meals());
      await second.load();
      await whole(second, [1, 2]);
      await settle();
      expect(own(food()), isEmpty);
      expect(photos.assets, hasLength(1));
      await whole(second, [1, 2]);
    });
  }

  for (final step in [
    'galleryList',
    'galleryInsert',
    'galleryFetch',
    'galleryAccess',
  ]) {
    test('$step fails: the app copy stays and shows, then moves', () async {
      old('food/$base.jpg', [1, 2]);
      photos.fail.add(step);
      final log = logOf(meals());
      await log.load();
      await settle();
      expect(own(food()), ['$base.jpg']);
      await whole(log, [1, 2]);
      photos.fail.clear();
      await log.load();
      await settle();
      expect(own(food()), isEmpty);
      await whole(log, [1, 2]);
    });
  }

  test('a read back with other bytes keeps the app copy', () async {
    old('food/$base.jpg', [1, 2]);
    photos.corrupt = true;
    final log = logOf(meals());
    await log.load();
    await settle();
    expect(own(food()), ['$base.jpg']);
  });

  test(
    'a name Photos holds with other bytes: both show, neither goes',
    () async {
      old('food/$base.jpg', [1, 2]);
      photos.assets.add(Asset('X', '$base.jpg', g.meals, [9], 0));
      final log = logOf(meals());
      await log.load();
      await settle();
      await log.load();
      await settle();
      expect(photos.assets, hasLength(1));
      expect(own(food()), ['$base.jpg']);
      expect(
        [for (final f in log.meals().single.photos) f.readAsBytesSync()],
        [
          [1, 2],
          [9],
        ],
      );
      expect(
        await log.removePhoto(
          log.meals().single,
          log.meals().single.photos.first,
        ),
        isTrue,
      );
      expect(photos.assets, hasLength(1), reason: 'only the one deleted goes');
      expect(log.meals().single.file.readAsBytesSync(), [9]);
    },
  );

  test(
    'refused or limited: the app keeps working from its own storage',
    () async {
      for (final a in ['none', 'partial']) {
        photos.access = 'undetermined';
        photos.grant = a;
        final log = logOf(meals());
        final at = noon.plusSeconds(a == 'none' ? 0 : 60);
        final m = await log.add([
          shot([a.length]),
        ], at);
        expect(m.file.existsSync(), isTrue);
        expect(photos.assets, isEmpty);
        expect(await log.move([m], ''), isTrue);
      }
      expect(photos.asked, 2);
      final log = logOf(meals());
      expect(log.meals(), hasLength(2));
      expect(await log.delete(log.meals().first), isTrue);
      expect(log.meals(), hasLength(1));
    },
  );

  test('an empty readable copy, as a power cut leaves, is made again from '
      'Photos', () async {
    final log = logOf(meals());
    await log.load();
    final m = await log.add([
      shot([1, 2]),
    ], noon);
    m.file.writeAsBytesSync(const []);
    final again = logOf(meals());
    await again.load();
    await settle();
    await whole(again, [1, 2]);
  });

  test('allowed at the first photo: older ones move as well', () async {
    photos.access = 'undetermined';
    old('food/20300101T080000-0700.jpg', [5]);
    final log = logOf(meals());
    await log.load();
    expect(photos.asked, 0, reason: 'never asked at start');
    await log.add([
      shot([1]),
    ], noon);
    await settle();
    expect(photos.assets, hasLength(2));
    expect(own(food()), isEmpty);
    expect(log.meals(), hasLength(2));
  });

  test('access cut half way, then back: nothing is lost or doubled', () async {
    for (var i = 0; i < 6; i++) {
      old('food/2030010${i + 1}T080000-0700.jpg', [i]);
    }
    final log = logOf(meals());
    photos.hangAfter.add('galleryFetch');
    unawaited(log.load());
    await settle();
    photos.hangAfter.clear();
    photos.access = 'none';
    final cut = logOf(meals());
    await cut.load();
    expect(cut.times, hasLength(6));
    expect(cut.meals(), hasLength(6));
    photos.access = 'full';
    final back = logOf(meals());
    await back.load();
    await settle();
    expect(back.meals(), hasLength(6));
    expect(photos.assets, hasLength(6));
    expect(own(food()), isEmpty);
  });

  test(
    'access lost after the move: unavailable, and every record stays',
    () async {
      old('progress/Arms/$base.jpg', [1]);
      old('progress/Arms/thumbnail.jpg', [7]);
      old('progress/20300315T080000-0700.jpg', [2]);
      PhotoAlbum album() => PhotoAlbum(
        logOf(
          LinkedShelf(
            body(),
            g,
            copies: DirShelf(Directory('${dir.path}/picked/copies')),
            shown: Directory('${dir.path}/picked/linked'),
            file: File('${dir.path}/picked/links.json'),
          ),
        ),
        File('${progress().path}/categories.json'),
      );
      final a = album()..sync();
      final id = a.groups.single.id;
      a.frame(a.of(id).single.file, (x: 0.1, y: 0.2, zoom: 2.0));
      await a.load();
      await settle();
      expect(
        {for (final x in photos.assets) x.folder},
        {'${g.body}/Arms', g.body},
      );
      expect(own(progress()), ['Arms/thumbnail.jpg']);
      expect(a.of(id), hasLength(1));
      expect(a.of(null), hasLength(1));
      final categories = File('${progress().path}/categories.json')
          .readAsStringSync();
      for (final lost in ['none', 'partial']) {
        photos.access = lost;
        final b = album()..sync();
        await b.load();
        b.sync();
        expect(b.library!.inPhotos, isFalse);
        expect(b.of(id), isEmpty);
        expect(b.photos.shelf.unseen, hasLength(2));
        expect(b.photos.times, hasLength(2));
        expect(b.photos.free(noon), noon.plusSeconds(1));
        expect(await b.rename(id, 'Legs'), isFalse);
        expect(await b.delete(id), isFalse);
        expect(
          File('${progress().path}/categories.json').readAsStringSync(),
          categories,
        );
        expect(own(progress()), ['Arms/thumbnail.jpg']);
      }
      photos.access = 'full';
      final c = album()..sync();
      await c.load();
      expect(c.of(id), hasLength(1));
      expect(c.framing(c.of(id).single.file).zoom, 2.0);
      expect(await c.rename(id, 'Legs'), isTrue);
      expect(photos.assets.map((x) => x.folder), contains('${g.body}/Legs'));
      expect(c.of(id), hasLength(1));
      expect(own(progress()), ['Legs/thumbnail.jpg']);
    },
  );

  test(
    'its album deleted or renamed in Photos: the photo stays in the app',
    () async {
      final log = logOf(meals());
      await log.add([
        shot([1]),
      ], noon);
      photos.assets.single.folder = null;
      final again = logOf(meals());
      await again.load();
      await whole(again, [1]);
    },
  );

  test('new identifiers after a restore are found by album and name', () async {
    old('food/$base.jpg', [1, 2]);
    File('${food().path}/photos.json').writeAsStringSync(
      jsonEncode({
        'ph://gone': {'name': '$base.jpg', 'folder': g.meals},
      }),
    );
    photos.assets.add(Asset('NEW', '$base.jpg', g.meals, [1, 2], 0));
    final log = logOf(meals());
    await log.load();
    await settle();
    expect(own(food()), isEmpty);
    await whole(log, [1, 2]);
  });

  test(
    'a refused delete keeps the entry; an agreed one drops both copies',
    () async {
      old('food/$base.jpg', [1, 2]);
      photos.hangAfter.add('galleryFetch');
      unawaited(logOf(meals()).load());
      await settle();
      photos.hangAfter.clear();
      photos.fail.add('galleryFetch');
      final log = logOf(meals());
      await log.load();
      await settle();
      photos.fail.clear();
      photos.agrees = false;
      expect(await log.delete(log.meals().single), isFalse);
      await whole(log, [1, 2]);
      photos.agrees = true;
      expect(await log.delete(log.meals().single), isTrue);
      expect(photos.assets, isEmpty);
      expect(own(food()), isEmpty);
      expect(log.meals(), isEmpty);
      expect(log.times, isEmpty);
    },
  );

  test('a path from before the move still deletes the photo', () async {
    old('food/$base.jpg', [1, 2]);
    final log = logOf(meals());
    final stale = log.meals().single;
    await log.load();
    await settle();
    expect(await log.delete(stale), isTrue);
    expect(photos.assets, isEmpty);
    expect(log.meals(), isEmpty);
  });

  test('only in iCloud: counted, then shown once it downloads', () async {
    photos.assets.add(Asset('C', '$base.jpg', g.meals, [3], 0));
    photos.offline = true;
    final log = logOf(meals());
    await log.load();
    await settle();
    expect(log.meals(), isEmpty);
    expect(log.times, [noon]);
    photos.offline = false;
    var told = 0;
    log.addListener(() => told++);
    await log.load();
    await settle();
    expect(told, greaterThan(1));
    await whole(log, [3]);
  });

  test(
    'Photos never answers: start goes on after 3 s with the app copy',
    () async {
      old('food/$base.jpg', [1]);
      photos.hangBefore.add('galleryAccess');
      final log = logOf(meals());
      final t = Stopwatch()..start();
      await log.load();
      expect(t.elapsedMilliseconds, greaterThanOrEqualTo(2900));
      await whole(log, [1]);
    },
  );
}
