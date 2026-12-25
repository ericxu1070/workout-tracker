import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/photos_shelf.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';

import '../food_ui/fixtures.dart' show Kit, Recorder, food;
import '../home/harness.dart' as home;
import '../stretch_ui/harness.dart' show app, surface, whole;
import 'photos_shelf_test.dart' show Asset, FakePhotos, base, channel, noon;

const g = Gallery(channel);
const name = '$base.jpg';

void main() {
  final state = AppState(
    foodEstimates: {
      name: FoodEstimate(
        meal: name,
        label: 'Soup',
        kcalLow: 80,
        kcalHigh: 200,
        confirmed: true,
      ),
    },
  );

  for (final (how, row) in [
    ('there', '1 meal'),
    ('there, access taken away', '1 meal'),
    ('there, access taken away and the app restarted', '1 meal'),
    ('there, only some photos allowed', '1 meal'),
    ('there, the list fails to load', '1 meal'),
    ('still in the app, never asked', '1 meal'),
    ('deleted in Photos', 'No meals yet'),
    ('deleted in Photos, then recovered', '1 meal'),
  ]) {
    testWidgets("Home counts a meal with its photo $how: $row", (tester) async {
      final dir = Directory.systemTemp.createTempSync('meals_row');
      addTearDown(() => dir.deleteSync(recursive: true));
      final photos = FakePhotos(Directory('${dir.path}/cache'));
      final own = Directory('${dir.path}/food');
      FoodLog open() => FoodLog(
        PhotosShelf(g, g.meals, DirShelf(own)),
        const CopyPhotoWriter(),
      );
      final asset = Asset('A', name, g.meals, [1], 0);
      if (how.contains('never asked')) {
        photos.access = 'unasked';
        File('${own.path}/$name')
          ..createSync(recursive: true)
          ..writeAsBytesSync([1]);
      } else {
        photos.assets.add(asset);
      }
      var log = open();
      await tester.runAsync(() async {
        await log.load();
        expect(log.times, [noon]);
        if (how.contains('taken away')) photos.access = 'none';
        if (how.contains('only some')) photos.access = 'partial';
        if (how.contains('fails')) photos.fail.add('galleryList');
        if (how.contains('deleted')) photos.assets.clear();
        if (how.contains('restarted')) log = open();
        await log.load();
        if (how.contains('recovered')) {
          expect(log.times, isEmpty);
          photos.assets.add(asset);
          await log.load();
        }
      });
      await home.pumpWhole(tester, home.home(state, meals: log.times), 360);
      expect([
        for (final w in tester.widgetList<RichText>(find.byType(RichText)))
          w.text.toPlainText().replaceAll('\u00a0', ' '),
      ], contains(row));
    });
  }

  for (final (access, says) in [
    ('none', true),
    ('partial', true),
    ('unasked', false),
    ('full', false),
  ]) {
    testWidgets('Food with $access access to Photos '
        '${says ? 'says' : 'does not say'} to allow it in Settings', (
      tester,
    ) async {
      final kit = Kit(
        gallery: g,
        shelf: (dir) {
          FakePhotos(Directory('${dir.path}/cache')).access = access;
          return PhotosShelf(
            g,
            g.meals,
            DirShelf(Directory('${dir.path}/food')),
          );
        },
      );
      surface(tester, 360, 800);
      await tester.pumpWidget(app(food(kit, Recorder(() => noon))));
      await tester.pumpAndSettle();
      await whole(tester);
      expect(find.text(allowInSettings), says ? findsOneWidget : findsNothing);
    });
  }
}
