import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/account/timelapse.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart' show folderName;

import '../account/keep_fixtures.dart';
import 'vectors.dart';

double ratio(Object? q) {
  final [int n, int d] = (q! as List).cast<int>();
  return n / d;
}

List<PhotoGroup> album(Object? a) => [
  for (final c in (a! as List).cast<List>())
    (id: c[0] as int, name: c[1] as String),
];

void main() {
  final v = leanVectors('photos');
  final timer = v['timer']! as Map<String, Object?>;

  test('the self-timer\'s choices are the model\'s', () {
    expect(selfTimers, timer['timers']);
  });

  testWidgets('a group\'s name stops at the model\'s length', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: shelf.album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Add group'));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), 'Abcdefghij' * 3);
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      ('Abcdefghij' * 3).substring(0, v['nameMax']! as int),
    );
  });

  testWidgets('the camera draws the last photo and its outline at the '
      'model\'s opacities', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final edges = await tester.runAsync(
      () => createTestImage(width: 3, height: 4),
    );
    await tester.pumpWidget(
      host(
        CameraView(
          lens: FakeLens(shelf),
          ghost: shelf.photos.meals().last.file,
          onShot: (_) {},
          onBack: () {},
          outline: (_) async => edges,
        ),
      ),
    );
    await settle(tester);
    double opacityOver(Finder f) => tester
        .widget<Opacity>(
          find.ancestor(of: f, matching: find.byType(Opacity)).first,
        )
        .opacity;
    expect(
      opacityOver(find.bySemanticsLabel('Last progress photo')),
      ratio(v['ghostOpacity']),
    );
    expect(
      opacityOver(
        find.byWidgetPredicate(
          (w) => w is RawImage && (w.image?.isCloneOf(edges!) ?? false),
        ),
      ),
      ratio(v['outlineOpacity']),
    );
  });

  test('each timelapse speed holds each photo the model\'s milliseconds '
      'and reads as the model says', () {
    final slots = (v['slots']! as List).cast<Map>();
    expect(
      {for (final (name, loop) in timelapseSpeeds) name: loop.inMilliseconds},
      {for (final s in slots) s['speed']: s['loop']},
    );
    for (final s in slots) {
      final slot = timelapseSlot(
        Duration(milliseconds: s['loop'] as int),
        s['count'] as int,
      );
      expect(slot.inMilliseconds, s['ms'], reason: '$s');
      expect(slotSeconds(slot), s['label'], reason: '$s');
    }
  });

  test('a group name is taken, and can be saved, exactly when the '
      'model says', () {
    for (final c in (v['names']! as List).cast<Map>()) {
      final a = album(c['album']);
      final id = c['id'] as int?;
      final name = c['name'] as String;
      expect(groupNameTaken(a, id, name), c['taken'], reason: '$c');
      expect(groupNameOk(a, id, name), c['save'], reason: '$c');
    }
  });

  test('adding, deleting, moving and renaming groups gives the '
      'model\'s list after every step, read back from the file too', () async {
    for (final c in (v['albums']! as List).cast<Map>()) {
      final shelf = Shelf();
      final a = shelf.album;
      final ops = (c['ops'] as List).cast<List>();
      final after = (c['after'] as List).map(album).toList();
      for (final (k, o) in ops.indexed) {
        switch (o) {
          case ['create', final String n]:
            a.create(n);
          case ['delete', final int id]:
            await a.delete(id);
          case ['move', final int s, final int d]:
            a.move(s, d);
          case ['rename', final int id, final String n]:
            await a.rename(id, n);
        }
        final why = '${ops.take(k + 1).toList()}';
        expect(a.groups, after[k], reason: why);
        expect(shelf.album.groups, after[k], reason: why);
      }
    }
  });

  test('the guide and each group\'s thumbnail are the model\'s after '
      'every photo added, thumbnail chosen and choice cleared', () async {
    for (final c in (v['shelves']! as List).cast<Map>()) {
      final shelf = Shelf();
      final a = shelf.album;
      a
        ..create('Arms')
        ..create('Back');
      final events = (c['events'] as List).cast<List>();
      final after = (c['after'] as List).cast<Map>();
      var added = 0;
      String photo(Object? k) =>
          FoodLog.name(now.plusSeconds(60 * int.parse('$k')));
      for (final (k, e) in events.indexed) {
        switch (e) {
          case ['add', final int? g]:
            await a.add(g, shelf.picked(), now.plusSeconds(60 * added++));
          case ['choose', final int g]:
            await a.choose(g, shelf.picked(), now);
          case ['clear', final int g]:
            await a.clear(g);
        }
        final why = '${events.take(k + 1).toList()}';
        final want = after[k];
        expect(
          [
            for (final g in [null, 1, 2])
              a.of(g).lastOrNull?.file.uri.pathSegments.last,
          ],
          [for (final i in want['guide'] as List) i == null ? null : photo(i)],
          reason: why,
        );
        expect(
          [
            for (final g in [1, 2]) a.thumbnail(g)?.uri.pathSegments.last,
          ],
          [
            for (final t in want['thumb'] as List)
              switch (t) {
                null => null,
                'chosen' => thumbnailName,
                final k => photo(k),
              },
          ],
          reason: why,
        );
      }
    }
  });

  test('photos from before groups: an old Body with no photo goes and '
      'every other group stays, as the model migrates them', () async {
    for (final c in (v['migrations']! as List).cast<Map>()) {
      final shelf = Shelf();
      final groups = (c['groups'] as List).cast<List>();
      var at = 0;
      for (final [_, String name, int n] in groups) {
        for (var i = 0; i < n; i++) {
          await shelf.photos.add(
            [shelf.picked()],
            now.plusSeconds(60 * at++),
            folderName(name),
          );
        }
      }
      File('${shelf.folder.path}/$categoriesFile')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            if (c['version'] != 1) 'version': c['version'],
            'categories': [
              for (final [id, name, _] in groups) {'id': id, 'name': name},
            ],
            'photos': <String, Object?>{},
          }),
        );
      expect(shelf.album.groups, album(c['after']), reason: '$c');
      expect(shelf.album.groups, album(c['after']), reason: 'again: $c');
    }
  });

  testWidgets('the self-timer replays every Lean sequence: the chip, the '
      'count shown and the photos taken after every step', (tester) async {
    await screen(tester);
    final items = (timer['items']! as List).cast<String>();
    for (final (n, c) in (timer['cases']! as List).cast<Map>().indexed) {
      final lens = FakeLens(Shelf());
      await tester.pumpWidget(
        host(
          CameraView(lens: lens, ghost: null, onShot: (_) {}, onBack: () {}),
        ),
      );
      await settle(tester);
      var chip = 'Timer off';
      final events = (c['events'] as List).cast<List>();
      final after = (c['after'] as List).cast<Map>();
      for (final (k, e) in events.indexed) {
        switch (e) {
          case ['pick', final int s]:
            await tester.tap(find.text(chip));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            await tester.tap(find.text(items[selfTimers.indexOf(s)]).last);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
          case ['shutter']:
            final stop = find.text('Stop timer');
            await tester.tap(
              stop.evaluate().isEmpty ? find.text('Take photo') : stop,
            );
            await tester.pump();
          case ['second']:
            await tester.pump(const Duration(seconds: 1));
        }
        final why = 'case $n, event $k: ${events.take(k + 1).toList()}';
        final a = after[k];
        chip = a['chip'] as String;
        expect(find.text(chip), findsOneWidget, reason: why);
        final count = a['count'] as int?;
        expect(
          find.text(count == null ? 'Take photo' : 'Stop timer'),
          findsOneWidget,
          reason: why,
        );
        if (count != null) {
          expect(find.text('$count'), findsOneWidget, reason: why);
        }
        expect(lens.shots, a['shots'], reason: why);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    }
  });
}
