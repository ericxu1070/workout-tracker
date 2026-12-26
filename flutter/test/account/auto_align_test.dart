import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/align.dart';
import 'package:repsilon/account/landmarks.dart';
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

  Future<Map<String, Landmark>> call(File photo, {required bool face}) async {
    asked.add(photo.path);
    if (broken.contains(photo.path)) throw StateError('no detector');
    if (nobody.contains(photo.path)) return const {};
    return face ? _eyes : _body();
  }
}

Future<void> _open(
  WidgetTester tester,
  Shelf shelf,
  _Finder finder, [
  String? group,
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
      expect(find.bySemanticsLabel(RegExp('^Not aligned')), findsNothing);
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

  testWidgets('the app looks for nothing in a group of another name, in no '
      'group, or in one of the five the user aligned by hand', (tester) async {
    for (final group in ['Arms', null, 'Torso']) {
      final shelf = Shelf().seeded(group)..album.sync();
      if (group == 'Torso') {
        shelf.album.anchor(shelf.album.shots.first.file, _hand);
      }
      final before = points(shelf);
      final finder = _Finder();
      await _open(tester, shelf, finder, group ?? 'No group');
      expect(finder.asked, isEmpty, reason: '$group');
      expect(points(shelf), before);
      expect(find.text('Not aligned'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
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
}
