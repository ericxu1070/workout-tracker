import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/photos_shelf.dart';
import 'package:repsilon/food_ui/photos.dart';

import 'photos_shelf_test.dart' show FakePhotos, channel, noon;

const g = Gallery(channel);
String nm(int i) => FoodLog.name(noon.plusSeconds(i));

class Watch extends FakePhotos {
  Watch(super.cache);
  void Function(String method)? onCall;
  @override
  Object? answer(String m, Map<String, Object?> a) {
    onCall?.call(m);
    return super.answer(m, a);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Watch photos;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('third');
    photos = Watch(Directory('${dir.path}/cache'));
    addTearDown(() => dir.deleteSync(recursive: true));
  });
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
  void seed(int n) {
    for (var i = 0; i < n; i++) {
      File('${dir.path}/progress/${i.isEven ? 'Front/' : ''}${nm(i)}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([i, i ~/ 256, 7]);
    }
  }

  int own() =>
      Directory('${dir.path}/progress')
          .listSync(recursive: true)
          .where((f) => f.path.endsWith('.jpg'))
          .length;
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 2000 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(done(), isTrue);
  }

  test('no open page ever holds the path of a deleted file, and it is told in batches', () async {
    seed(100);
    final a = album();
    await a.load();
    a.sync();
    var page = a.shots;
    var told = 0, dead = 0, checks = 0;
    a.photos.addListener(() {
      told++;
      page = a.shots;
      expect(page, hasLength(100));
    });
    photos.onCall = (_) {
      checks++;
      dead += page.where((s) => !s.file.existsSync()).length;
    };
    await until(() => own() == 0);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect((dead, checks > 100), (0, true));
    expect(told, inInclusiveRange(5, 8));
    expect(photos.assets, hasLength(100));
  });

  test(
    'an old path is held, is known where it went, and still deletes',
    () async {
      seed(3);
      final a = album();
      final old = a.shots;
      await a.load();
      await until(() => own() == 0);
      final l = a.library!;
      for (final s in old) {
        expect(s.file.existsSync(), isFalse);
        expect(l.holds(s.file), isTrue);
        expect(l.current(s.file).existsSync(), isTrue);
      }
      expect(await a.remove([old.first]), isTrue);
      expect(photos.assets, hasLength(2));
      expect(l.holds(old.first.file), isFalse);
      expect(l.current(old.first.file).path, old.first.file.path);
    },
  );

  test('nothing is deleted while a video saves', () async {
    seed(30);
    final a = album();
    await a.load();
    final gate = Completer<void>();
    final saving = a.library!.still(() async {
      final paths = [for (final s in a.shots) s.file];
      await gate.future;
      expect(paths.every((f) => f.existsSync()), isTrue);
    });
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(own(), 30);
    gate.complete();
    await saving;
    await until(() => own() == 0);
  });

  for (final lost in [
    'the asset is gone',
    'access is off',
    'the check fails',
  ]) {
    test('$lost when the batch ends: the app keeps its files', () async {
      seed(4);
      photos.onCall = (m) {
        if (m != 'linkOpen' && m != 'galleryAccess' ||
            photos.assets.length < 4) {
          return;
        }
        switch (lost) {
          case 'the asset is gone':
            photos.assets.clear();
          case 'access is off':
            photos.access = 'none';
          case _:
            throw Exception(m);
        }
      };
      final a = album();
      await a.load();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(own(), 4);
      expect(a.shots, hasLength(4));
      photos.onCall = null;
      photos.access = 'full';
      final b = album();
      await b.load();
      await until(() => own() == 0);
      expect(photos.assets, hasLength(4));
      expect(b.shots, hasLength(4));
    });
  }

  for (final at in ['before', 'after']) {
    test(
      'killed $at the check that ends a batch: nothing lost or doubled',
      () async {
        seed(30);
        (at == 'before' ? photos.hangBefore : photos.hangAfter).add('linkOpen');
        final a = album();
        await a.load();
        await until(() => photos.assets.length >= 24);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(own(), 30);
        photos.hangBefore.clear();
        photos.hangAfter.clear();
        final b = album();
        await b.load();
        expect(b.shots, hasLength(30));
        await until(() => own() == 0);
        expect(photos.assets, hasLength(30));
        expect({for (final x in photos.assets) x.name}, hasLength(30));
      },
    );
  }

  test('deleting or renaming in the middle of a batch', () async {
    seed(20);
    photos.hangBefore.clear();
    final a = album();
    await a.load();
    a.sync();
    await until(() => photos.assets.length >= 5);
    final one = a.shots.first;
    expect(await a.remove([one]), isTrue);
    expect(await a.rename(a.groups.single.id, 'Side'), isTrue);
    await until(() => own() == 0);
    await a.load();
    a.sync();
    expect(a.shots, hasLength(19));
    expect(photos.assets, hasLength(19));
    expect(a.groups.single.name, 'Side');
    expect(
      {for (final x in photos.assets) x.folder},
      {'${g.body}/Side', g.body},
    );
  });

  for (final how in ['one onto another', 'two at once']) {
    test('a move never writes over another photo of that name: $how', () async {
      photos.access = 'none';
      File('${dir.path}/progress/${nm(1)}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([1]);
      File('${dir.path}/progress/Front/${nm(1)}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([2]);
      final a = album();
      await a.load();
      a.sync();
      final all = a.shots;
      expect(all, hasLength(2));
      final front = all.where((s) => s.file.path.contains('/Front/')).toList();
      final l = a.library!;
      expect(
        await l.move([
          for (final s in how == 'two at once' ? all : front) s.file,
        ], how == 'two at once' ? 'Side' : ''),
        isFalse,
      );
      expect(
        {for (final s in a.shots) s.file.readAsBytesSync().single},
        {1, 2},
      );
    });
  }

  test(
    'a photo moved within the app during its batch still goes to Photos once',
    () async {
      seed(40);
      final a = album();
      Future<bool>? moving;
      File? old;
      photos.onCall = (m) {
        if (moving != null || photos.assets.length < 5) return;
        final s = a.shots
            .where(
              (s) =>
                  a.library!.holds(s.file) &&
                  s.file.path.contains('/progress/'),
            )
            .firstOrNull;
        if (s == null) return;
        old = s.file;
        moving = a.library!.move([s.file], 'Side');
      };
      await a.load();
      a.sync();
      await until(() => moving != null);
      expect(await moving, isTrue);
      final bytes = a.library!.current(old!).readAsBytesSync();
      await a.load();
      await until(() => own() == 0);
      expect(photos.assets, hasLength(40));
      expect(a.shots, hasLength(40));
      expect(a.library!.current(old!).readAsBytesSync(), bytes);
    },
  );
}
