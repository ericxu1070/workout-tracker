import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show EditableText, Offset;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food_ui/photos.dart' show CopyPhotoWriter;
import 'package:repsilon/ui/components.dart' show PillButton;

import '../food/fake_media_store.dart';
import 'keep_fixtures.dart';

const _pick =
    'content://media/picker/0/com.android.providers.media.photopicker/media/';

const _byHand = (Offset(0.4, 0.3), Offset(0.6, 0.3));
const _byApp = (Offset(0.45, 0.35), Offset(0.55, 0.35));

final class _Killed implements Exception {}

/// Kills the app at its change number [left] to the disk: that change and
/// every later one never happen.
final class _Kill extends IOOverrides {
  _Kill(this.left);

  int left;
  var dead = false;

  void step() {
    if (dead || left-- == 0) {
      dead = true;
      throw _Killed();
    }
  }

  @override
  File createFile(String path) => _File(this, super.createFile(path));

  @override
  Directory createDirectory(String path) =>
      _Dir(this, super.createDirectory(path));
}

final class _File implements File {
  _File(this.kill, this.on);

  final _Kill kill;
  final File on;

  T _step<T>(T Function() run) {
    kill.step();
    return run();
  }

  @override
  String get path => on.path;
  @override
  Uri get uri => on.uri;
  @override
  Directory get parent => _Dir(kill, on.parent);
  @override
  bool existsSync() => on.existsSync();
  @override
  int lengthSync() => on.lengthSync();
  @override
  String readAsStringSync({Encoding encoding = utf8}) =>
      on.readAsStringSync(encoding: encoding);
  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) =>
      on.openSync(mode: mode);
  @override
  File renameSync(String to) => _step(() => _File(kill, on.renameSync(to)));
  @override
  File copySync(String to) => _step(() => _File(kill, on.copySync(to)));
  @override
  void deleteSync({bool recursive = false}) => _step(on.deleteSync);
  @override
  void writeAsStringSync(
    String text, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => _step(() => on.writeAsStringSync(text, flush: flush));

  @override
  Object? noSuchMethod(Invocation i) => throw UnsupportedError('$i');
}

final class _Dir implements Directory {
  _Dir(this.kill, this.on);

  final _Kill kill;
  final Directory on;

  @override
  String get path => on.path;
  @override
  bool existsSync() => on.existsSync();
  @override
  void createSync({bool recursive = false}) {
    if (existsSync()) return;
    kill.step();
    on.createSync(recursive: recursive);
  }

  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) => [
    for (final e in on.listSync(recursive: recursive))
      e is File ? _File(kill, e) : _Dir(kill, e as Directory),
  ];

  @override
  Object? noSuchMethod(Invocation i) => throw UnsupportedError('$i');
}

/// An Android phone's gallery and the app's storage.
final class _Phone {
  _Phone() {
    addTearDown(() => dir.deleteSync(recursive: true));
  }

  final dir = Directory.systemTemp.createTempSync('kill');
  final store = FakeMediaStore();
  var _n = 0;

  String get _progress => '${dir.path}/$progressFolder';

  /// A cold start.
  PhotoAlbum start() {
    final g = store.gallery;
    return PhotoAlbum(
      FoodLog(
        LinkedShelf(
          GalleryShelf(g, g.body, Directory('${dir.path}/scratch'), deep: true),
          g,
          copies: DirShelf(Directory('$_progress/$copiesFolder')),
          shown: Directory('$_progress/$linkedFolder'),
          file: File('$_progress/$linksFile'),
        ),
        const CopyPhotoWriter(),
      ),
      File('$_progress/$categoriesFile'),
    );
  }

  Future<PhotoAlbum> open() async {
    final a = start();
    await load(a);
    return a;
  }

  Future<void> load(PhotoAlbum a) async {
    await a.load();
    await (a.photos.shelf as LinkedShelf).checked;
    a.sync();
  }

  File _source() => File('${dir.path}/source.jpg')..writeAsBytesSync([++_n]);

  /// A photo from the camera, two linked ones, one only in the cloud and,
  /// with [cover], a linked cover, each of one byte of its own, in [group].
  Future<void> fill(PhotoAlbum a, int group, {bool cover = true}) async {
    await a.add(group, _source(), day(today.minusDays(_n)));
    for (var i = 0; i < 2; i++) {
      final f = _source();
      store.phone['$_pick$_n'] = [_n];
      await a.pick(group, f, '$_pick$_n', day(today.minusDays(_n)));
    }
    final cloud = _source();
    await a.pick(
      group,
      cloud,
      'content://media/picker/0/cloud/media/$_n',
      day(today.minusDays(_n)),
    );
    if (!cover) return;
    final f = _source();
    store.phone['$_pick$_n'] = [_n];
    await a.choose(group, f, now, uri: '$_pick$_n');
  }
}

/// The byte of each photo that shows, in every group and none.
List<int> _bytes(PhotoAlbum a, [List<int?>? groups]) => [
  for (final g in groups ?? [null, for (final g in a.groups) g.id])
    for (final s in a.of(g)) s.file.readAsBytesSync().single,
]..sort();

List<int> _covers(PhotoAlbum a) =>
    [for (final g in a.groups) ?a.chosen(g.id)?.readAsBytesSync().single]
      ..sort();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Runs [run] on a new phone, killed at its first change to the disk, its
  /// second and so on until it finishes, and looks with [check] after the
  /// next start and the one after that.
  Future<void> atEveryStep(
    bool original,
    Future<bool> Function(PhotoAlbum a) run,
    Future<void> Function(PhotoAlbum a, bool finished) check, {
    Future<void> Function(PhotoAlbum a)? before,
  }) async {
    for (var step = 0; ; step++) {
      final phone = _Phone();
      final a = await phone.open();
      await phone.fill(a, a.create('Front').id);
      await phone.fill(a, a.create('Side').id);
      await before?.call(a);
      if (!original) phone.store.phone.clear();
      final kill = _Kill(step);
      await IOOverrides.runWithIOOverrides(() async {
        try {
          final b = await phone.open();
          expect(await run(b) || kill.dead, isTrue);
        } on _Killed {
          return;
        }
      }, kill);
      for (var i = 0; i < 2; i++) {
        await check(await phone.open(), !kill.dead);
      }
      if (!kill.dead) return expect(step, greaterThan(2));
    }
  }

  for (final original in [true, false]) {
    final with_ = original ? 'in the library' : 'gone from it';

    Future<void> allThere(PhotoAlbum a, bool finished) async {
      expect(_bytes(a), [1, 2, 3, 4, 6, 7, 8, 9]);
      expect(_covers(a), [5, 10]);
    }

    test('photos moved to another group are all there after a kill at any '
        'step, the originals $with_', () async {
      await atEveryStep(
        original,
        (a) {
          final [front, side] = a.groups;
          return a.moveTo(a.of(front.id), side.id);
        },
        (a, finished) async {
          await allThere(a, finished);
          if (finished) expect(a.of(a.groups.first.id), isEmpty);
        },
      );
    });

    for (final name in ['Face', 'front']) {
      test('photos of a group renamed $name are all there after a kill at any '
          'step, the originals $with_', () async {
        await atEveryStep(original, (a) => a.rename(a.groups.first.id, name), (
          a,
          finished,
        ) async {
          await allThere(a, finished);
          if (finished) {
            expect([for (final g in a.groups) g.name], [name, 'Side']);
            expect(a.of(a.groups.first.id), hasLength(4));
          }
        });
      });
    }

    /// Face and Legs, with points set by hand on photo 1 of Face, points the
    /// app found on 2 and 3, and no one found on 4.
    Future<void> aligned(PhotoAlbum a) async {
      final [front, side] = a.groups;
      expect(await a.rename(front.id, 'Face'), isTrue);
      expect(await a.rename(side.id, 'Legs'), isTrue);
      for (final s in a.of(front.id)) {
        switch (s.file.readAsBytesSync().single) {
          case 1:
            a.anchor(s.file, _byHand);
          case 4:
            a.placeFound(s.file, null);
          default:
            a.placeFound(s.file, _byApp);
        }
      }
    }

    Future<void> pointsFollow(PhotoAlbum a, bool finished) async {
      await allThere(a, finished);
      for (final s in a.photos.shelf.items) {
        final byte = s.file.readAsBytesSync().single;
        if (byte > 4) continue;
        final why = 'photo $byte in ${s.folder}';
        if (byte == 1) {
          expect(a.anchors(s.file), _byHand, reason: why);
          expect(a.setByHand(s.file), isTrue, reason: why);
        } else if (finished || s.folder != 'Face') {
          expect(a.anchors(s.file), isNull, reason: why);
          expect(a.passed(s.file), isFalse, reason: why);
        }
      }
    }

    test('a kill at any step of a rename to another body part keeps points set '
        'by hand and no others, the originals $with_', () async {
      await atEveryStep(
        original,
        (a) => a.rename(a.groups.first.id, 'Torso'),
        pointsFollow,
        before: aligned,
      );
    });

    test('a kill at any step of a move to another body part keeps points set '
        'by hand and no others, the originals $with_', () async {
      await atEveryStep(
        original,
        (a) {
          final [face, legs] = a.groups;
          return a.moveTo(a.of(face.id), legs.id);
        },
        pointsFollow,
        before: aligned,
      );
    });

    test('a group delete killed at any step leaves the other group whole and '
        'can be finished, the originals $with_', () async {
      await atEveryStep(original, (a) => a.delete(a.groups.first.id), (
        a,
        finished,
      ) async {
        final side = a.groups.last;
        expect(side.name, 'Side');
        expect(_bytes(a, [side.id]), [6, 7, 8, 9]);
        expect(_covers(a), contains(10));
        expect([1, 2, 3, 4, 6, 7, 8, 9], containsAll(_bytes(a)));
        if (finished) expect(a.groups, [side]);
        if (a.groups.length == 2) {
          expect(await a.delete(a.groups.first.id), isTrue);
        }
        expect(_bytes(a), [6, 7, 8, 9]);
      });
    });
  }

  test('a copy that either of two links of its name could have lost is kept '
      'as one of its own', () async {
    final phone = _Phone();
    final a = await phone.open();
    for (final name in ['Front', 'Side']) {
      await phone.fill(a, a.create(name).id);
    }
    final other = a.create('Other').id;
    phone.store.phone.clear();
    final [front, side] = [for (final g in a.groups) ?a.chosen(g.id)];
    side.deleteSync();
    final to = File('${front.parent.parent.path}/Other/$thumbnailName')
      ..parent.createSync();
    front.renameSync(to.path);
    for (var i = 0; i < 2; i++) {
      final b = await phone.open();
      expect(b.chosen(other)!.readAsBytesSync(), [5]);
      expect(_bytes(b), [1, 2, 3, 4, 6, 7, 8, 9]);
    }
  });

  group('names a disk may take for one, by how the accent is stored', () {
    final (one, two) = ('Caf\u00e9', 'Cafe\u0301');

    test('keep the photos of both groups', () async {
      final phone = _Phone();
      final a = await phone.open();
      final (g, h) = (a.create(one).id, a.create(two).id);
      await phone.fill(a, g);
      await phone.fill(a, h, cover: false);
      phone.store.phone.clear();
      for (var i = 0; i < 2; i++) {
        final b = await phone.open();
        expect(_bytes(b), [1, 2, 3, 4, 6, 7, 8, 9]);
        expect(_bytes(b, [g]), containsAll([1, 2, 3, 4]));
        expect(_bytes(b, [h]), containsAll([6, 7, 8]));
        expect(_covers(b), [5]);
      }
      expect(await (await phone.open()).delete(h), isTrue);
      expect(_bytes(await phone.open()), containsAll([1, 2, 3, 4]));
    });

    test('keep the photos of a group renamed from one to the other', () async {
      final phone = _Phone();
      final a = await phone.open();
      final g = a.create(one).id;
      await phone.fill(a, g);
      phone.store.phone.clear();
      expect(await (await phone.open()).rename(g, two), isTrue);
      for (var i = 0; i < 2; i++) {
        final b = await phone.open();
        expect(b.groups.first, (id: g, name: two));
        expect(_bytes(b), [1, 2, 3, 4]);
        expect(_covers(b), [5]);
      }
    });
  });

  group('groups that share a folder', () {
    const pairs = [
      ('A/B', 'A-B'),
      ('.Face', 'Face'),
      ('Face', ' fACE '),
      ('A:b', 'a?B'),
      ('...', '-'),
    ];

    test('a name is taken when its folder is', () {
      for (final (a, b) in pairs) {
        for (final (have, want) in [(a, b), (b, a)]) {
          final groups = [(id: 1, name: have), (id: 2, name: 'Arms')];
          expect(groupNameOk(groups, null, want), isFalse, reason: want);
          expect(groupNameOk(groups, 2, want), isFalse, reason: want);
          expect(groupNameOk(groups, 1, want), isTrue, reason: want);
        }
      }
      expect(groupNameTaken([(id: 1, name: '-')], null, ' '), isFalse);
      expect(groupNameOk([(id: 1, name: 'A-B')], null, 'A B'), isTrue);
    });

    testWidgets('Add group and Rename group refuse the name', (t) async {
      await screen(t);
      final shelf = Shelf().seeded('A-B');
      final album = shelf.album..create('Arms');
      await t.pumpWidget(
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
      await settle(t);
      await t.tap(find.bySemanticsLabel('Edit'));
      await settle(t);
      for (final (open, save) in [
        (find.text('Add group'), 'Add group'),
        (find.bySemanticsLabel(RegExp('^Rename Arms')), 'Save name'),
      ]) {
        await t.tap(open.first);
        await settle(t);
        PillButton button() => t.widget(find.widgetWithText(PillButton, save));
        await t.enterText(find.byType(EditableText), 'a/b');
        await settle(t);
        expect(find.text('A group has that name.'), findsOneWidget);
        expect(button().enabled, isFalse);
        await t.enterText(find.byType(EditableText), 'a b');
        await settle(t);
        expect(find.text('A group has that name.'), findsNothing);
        expect(button().enabled, isTrue);
        await t.tapAt(const Offset(180, 20));
        await settle(t);
      }
    });

    test('a rename into the other\'s folder moves nothing', () async {
      final phone = _Phone();
      final a = await phone.open();
      final (one, two) = (a.create('A-B'), a.create('Arms'));
      await phone.fill(a, one.id);
      await phone.fill(a, two.id);
      expect(await a.rename(two.id, 'A/B'), isFalse);
      expect(a.groups, [one, two]);
      expect(_bytes(a, [one.id]), [1, 2, 3, 4]);
      expect(_bytes(a, [two.id]), [6, 7, 8, 9]);
    });

    for (final first in [true, false]) {
      test('deleting the ${first ? 'first' : 'second'} of two that already '
          'share one keeps every photo in the other', () async {
        for (final (one, two) in pairs) {
          final phone = _Phone();
          final a = await phone.open();
          await phone.fill(a, a.create(one).id);
          await phone.fill(a, a.create(two).id, cover: false);
          await phone.fill(a, a.create('Arms').id);
          final b = await phone.open();
          final [g, h, arms] = b.groups;
          final (going, stays) = first ? (g, h) : (h, g);
          expect(await b.delete(going.id), isTrue);
          final c = await phone.open();
          expect(c.groups, [stays, arms], reason: '$one, $two');
          expect(_bytes(c, [stays.id]), [1, 2, 3, 4, 6, 7, 8, 9]);
          expect(_covers(c), [5, 14]);
          expect(await c.delete(stays.id), isTrue);
          expect(_bytes(c), [10, 11, 12, 13]);
        }
      });
    }
  });
}
