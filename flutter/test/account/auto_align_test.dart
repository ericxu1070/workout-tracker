import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/align.dart';
import 'package:repsilon/account/landmarks.dart';
import 'package:repsilon/account/progress_camera.dart' show Lens;
import 'package:repsilon/account/progress_photos.dart';

import 'keep_fixtures.dart';

const _eyes = {
  'leftEye': (Offset(0.6, 0.2), 0.9),
  'rightEye': (Offset(0.4, 0.2), 0.9),
};

Map<String, Landmark> _body() => {
  for (final (part, y) in [
    ('Ear', 0.2),
    ('Shoulder', 0.35),
    ('Hip', 0.6),
    ('Ankle', 0.85),
  ])
    for (final (side, x) in [('left', 0.6), ('right', 0.4)])
      '$side$part': (Offset(x, y), 0.9),
};

final _face = anchorsFor(Fixed.face, _eyes)!;
final _torso = anchorsFor(Fixed.torso, _body())!;
final _legs = anchorsFor(Fixed.legs, _body())!;
const _hand = (Offset(0.45, 0.3), Offset(0.55, 0.7));

/// Finds the same person on every photo but those in [nobody], and keeps
/// count of the photos it was asked about.
final class _Finder {
  final asked = <String>[];
  final nobody = <String>{};
  final broken = <String>{};
  Completer<void>? gate;

  Future<Map<String, Landmark>> call(File photo, {required bool face}) async {
    asked.add(photo.path);
    await gate?.future;
    if (broken.contains(photo.path)) throw StateError('no detector');
    if (nobody.contains(photo.path)) return const {};
    return face ? _eyes : _body();
  }
}

/// Makes [shelf]'s file one saved before the app aligned by a group's name.
void _asBefore(Shelf shelf) => _edit(shelf, (json) => json.remove('settled'));

void _edit(Shelf shelf, void Function(Map<String, Object?> json) edit) {
  final file = File('${shelf.folder.path}/$categoriesFile');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  edit(json);
  file.writeAsStringSync(jsonEncode(json));
}

/// Adds a photo a day older than the oldest to the group [name].
File _addOld(Shelf shelf, String name) {
  final photo = shelf.shot(today.minusDays(90), 60);
  return photo.renameSync(
    '${shelf.folder.path}/$name/${photo.uri.pathSegments.last}',
  );
}

Future<void> _open(
  WidgetTester tester,
  Shelf shelf,
  _Finder finder, [
  String? group,
  Lens? lens,
]) async {
  await screen(tester);
  await tester.pumpWidget(
    host(
      ProgressScreen(
        album: shelf.album,
        source: shelf.source,
        now: () => now,
        takenAt: (_) async => null,
        findLandmarks: finder.call,
        lens: lens,
        onBack: () {},
      ),
    ),
  );
  await settle(tester);
  if (group == null) return;
  await openGroup(tester, group);
  await _found(tester);
}

/// Lets the photos' sizes, read from their files, arrive.
Future<void> _found(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}

void main() {
  List<Anchors?> points(Shelf shelf) => [
    for (final s in shelf.album.shots) shelf.album.anchors(s.file),
  ];

  testWidgets('a photo in one of the five groups gets its points from the '
      'group\'s name, with nothing to pick', (tester) async {
    for (final (name, at) in [('Face', _face), ('legs', _legs)]) {
      final shelf = Shelf().seeded(name);
      await _open(tester, shelf, _Finder(), name);
      expect(points(shelf), [at, at, at], reason: name);
      expect(find.text('Not aligned'), findsNothing);
      await tester.tap(find.text('Align'));
      await settle(tester);
      expect(find.text('Keep fixed'), findsNothing);
      expect(find.semantics.byLabel(RegExp('Not aligned')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a photo no one is found on stays unaligned, says so, and is '
      'not looked at again', (tester) async {
    final shelf = Shelf().seeded('Torso');
    final finder = _Finder()..nobody.add(shelf.album.shots.last.file.path);
    await _open(tester, shelf, finder, 'Torso');
    expect(points(shelf), [_torso, _torso, null]);
    expect(find.text('Not aligned'), findsOneWidget);
    finder.asked.clear();
    await openGroups(tester);
    await openGroup(tester, 'Torso');
    await _found(tester);
    expect(finder.asked, isEmpty);
  });

  testWidgets('a photo the search fails on says so, and is looked at again '
      'when its group opens next', (tester) async {
    final shelf = Shelf().seeded('Torso');
    final finder = _Finder()..broken.add(shelf.album.shots.last.file.path);
    await _open(tester, shelf, finder, 'Torso');
    expect(points(shelf), [_torso, _torso, null]);
    expect(find.text('Not aligned'), findsOneWidget);
    finder.broken.clear();
    await openGroups(tester);
    await openGroup(tester, 'Torso');
    await _found(tester);
    expect(points(shelf), [_torso, _torso, _torso]);
    expect(find.text('Not aligned'), findsNothing);
  });

  testWidgets('a failed search is not repeated until the group opens next', (
    tester,
  ) async {
    final shelf = Shelf().seeded('Torso');
    final finder = _Finder()..broken.add(shelf.album.shots.last.file.path);
    await _open(tester, shelf, finder, 'Torso');
    finder.asked.clear();
    await tester.runAsync(shelf.photos.load);
    await _found(tester);
    expect(finder.asked, isEmpty);
    expect(find.text('Not aligned'), findsOneWidget);
  });

  testWidgets('the app looks for nothing in a group of another name or in no '
      'group', (tester) async {
    for (final group in ['Arms', null]) {
      final shelf = Shelf().seeded(group)..album.sync();
      final before = points(shelf);
      final finder = _Finder();
      await _open(tester, shelf, finder, group ?? 'No group');
      expect(finder.asked, isEmpty, reason: '$group');
      expect(points(shelf), before);
      expect(find.text('Not aligned'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('in a group aligned by hand before, the photos there stay as '
      'they are and say so, and a new one is aligned unless it would jump', (
    tester,
  ) async {
    final near = (_torso.$1 + const Offset(0.02, 0), _torso.$2);
    final swapped = (near.$2, near.$1);
    for (final (mine, theirs) in [
      (near, _torso),
      (swapped, _torso),
      (_hand, null),
    ]) {
      final shelf = Shelf().seeded('Torso');
      shelf.album.anchor(shelf.album.shots.first.file, mine);
      _asBefore(shelf);
      final finder = _Finder();
      await _open(tester, shelf, finder, 'Torso');
      expect(finder.asked, isEmpty);
      expect(points(shelf), [mine, null, null]);
      expect(find.text('Not aligned'), findsOneWidget);
      _addOld(shelf, 'Torso');
      await tester.runAsync(shelf.photos.load);
      await _found(tester);
      expect(points(shelf), [theirs, mine, null, null]);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('correcting the one photo the app placed does not stop it from '
      'placing the next', (tester) async {
    final shelf = Shelf().seeded('Torso')..album.sync();
    final [_, _, last] = shelf.album.shots;
    shelf.album
      ..placeFound(last.file, _torso)
      ..anchor(last.file, _hand);
    await _open(tester, shelf, _Finder(), 'Torso');
    expect(points(shelf), [_torso, _torso, _hand]);
  });

  testWidgets('Align opens on the photo that shows when it is not aligned', (
    tester,
  ) async {
    final shelf = Shelf().seeded('Torso');
    final finder = _Finder()..nobody.add(shelf.album.shots.last.file.path);
    await _open(tester, shelf, finder, 'Torso');
    expect(find.text('Not aligned'), findsOneWidget);
    await tester.tap(find.text('Align'));
    await settle(tester);
    expect(find.textContaining('3 of 3'), findsOneWidget);
  });

  testWidgets('a photo taken plays the timelapse once it is aligned itself, '
      'and never in a group opened meanwhile', (tester) async {
    for (final leaves in [false, true]) {
      final shelf = Shelf().seeded('Face');
      Directory('${shelf.folder.path}/Arms').createSync();
      for (final d in [3, 4, 5]) {
        final f = shelf.shot(today.minusDays(d), 60);
        f.renameSync('${shelf.folder.path}/Arms/${f.uri.pathSegments.last}');
      }
      final finder = _Finder();
      final playing = find.semantics.byLabel(RegExp('^Stop|^Pause'));
      await _open(tester, shelf, finder, 'Face', FakeLens(shelf));
      finder.gate = Completer<void>();
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('Take')).first);
      await _found(tester);
      expect(finder.asked, isNotEmpty);
      expect(playing, findsNothing);
      if (leaves) {
        await openGroups(tester);
        await openGroup(tester, 'Arms');
      }
      finder.gate!.complete();
      await _found(tester);
      expect(playing, leaves ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('one bad entry in the file costs only itself', () {
    final shelf = Shelf().seeded('Face')..album.sync();
    final [first, second, last] = shelf.album.shots;
    shelf.album
      ..anchor(first.file, _hand)
      ..anchor(second.file, _hand)
      ..placeFound(last.file, _face);
    _edit(shelf, (json) {
      json['references'] = [7];
      json['passed'] = 'x';
      (json['anchors']! as Map)[second.file.uri.pathSegments.last] = [1];
    });
    expect(points(shelf), [_hand, null, _face]);
    expect(shelf.album.setByHand(last.file), isFalse);
  });

  testWidgets('points set by hand among found ones stay', (tester) async {
    final shelf = Shelf().seeded('Torso')..album.sync();
    final [first, second, _] = shelf.album.shots;
    shelf.album
      ..placeFound(first.file, _torso)
      ..anchor(second.file, _hand);
    await _open(tester, shelf, _Finder(), 'Torso');
    expect(points(shelf), [_torso, _hand, _torso]);
    expect(shelf.album.setByHand(second.file), isTrue);
  });

  testWidgets('a group aligned by another part than its name keeps that, and '
      'its new photos follow it', (tester) async {
    final shelf = Shelf().seeded('Torso')..album.sync();
    final [first, second, _] = shelf.album.shots;
    shelf.album
      ..placeFound(first.file, _legs)
      ..placeFound(second.file, _legs);
    await _open(tester, shelf, _Finder(), 'Torso');
    expect(points(shelf), [_legs, _legs, _legs]);
  });

  testWidgets('Skip leaves a photo unaligned for good, and leaving one '
      'without points sets none', (tester) async {
    final shelf = Shelf().seeded('Torso');
    final finder = _Finder()..nobody.add(shelf.album.shots.first.file.path);
    await _open(tester, shelf, finder, 'Torso');
    await tester.tap(find.text('Align'));
    await settle(tester);
    await _found(tester);
    expect(find.text('Not aligned until you drag 1 and 2.'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await settle(tester);
    await tester.tap(find.text('Skip'));
    await settle(tester);
    await tester.tap(find.text('Done'));
    await _found(tester);
    expect(points(shelf), [null, null, _torso]);
  });

  test('a new name out of the five keeps the points; one of the five looks '
      'again, but keeps those set by hand', () async {
    final shelf = Shelf().seeded('Torso');
    final album = shelf.album..sync();
    final id = album.groups.single.id;
    final [a, b, c] = album.shots;
    album
      ..placeFound(a.file, _torso)
      ..placeFound(b.file, null)
      ..anchor(c.file, _hand);
    expect(await album.rename(id, 'Front'), isTrue);
    expect(points(shelf), [_torso, null, _hand]);
    expect(album.toPlace(id), isEmpty);
    album.placeFound(album.shots.last.file, null);
    expect(await album.rename(id, 'Legs'), isTrue);
    expect(points(shelf), [null, null, _hand]);
    expect(album.fixedIn(id), Fixed.legs);
    expect(album.toPlace(id), hasLength(2));
  });

  test('a photo moved into another group is looked at there; points set by '
      'hand go with it', () async {
    final shelf = Shelf().seeded('Torso');
    final album = shelf.album..sync();
    final [a, b, _] = album.shots;
    album
      ..placeFound(a.file, _torso)
      ..placeFound(b.file, null)
      ..anchor(b.file, _hand);
    final legs = album.create('Legs').id;
    expect(await album.moveTo(album.shots, legs), isTrue);
    expect(points(shelf), [null, _hand, null]);
  });

  test('a photo aligned by hand, moved or renamed into one of the five, does '
      'not keep the others from being looked at', () async {
    final shelf = Shelf().seeded('Front');
    final album = shelf.album..sync();
    final front = album.groups.single.id;
    album.anchor(album.shots.first.file, _hand);
    final face = album.create('Face').id;
    await album.moveTo([album.shots.first], face);
    await album.moveTo([album.shots.last], face);
    expect(album.toPlace(face), hasLength(1));
    expect(await album.rename(front, 'Legs'), isTrue);
    expect(album.toPlace(front), hasLength(1));
    expect(points(shelf), [_hand, null, null]);
  });

  test('photos that could not move keep what the app found on them', () async {
    final shelf = Shelf().seeded('Torso');
    final album = shelf.album..sync();
    final id = album.groups.single.id;
    for (final s in album.shots) {
      album.placeFound(s.file, _torso);
    }
    final legs = album.create('Legs').id;
    File('${shelf.folder.path}/Legs').writeAsStringSync('in the way');
    expect(await album.moveTo(album.shots, legs), isFalse);
    expect(points(shelf), [_torso, _torso, _torso]);
    File('${shelf.folder.path}/Face').writeAsStringSync('in the way');
    expect(await album.rename(id, 'Face'), isFalse);
    expect(points(shelf), [_torso, _torso, _torso]);
    expect(shelf.album.toPlace(id), isEmpty);
  });
}
