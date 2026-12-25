import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/app/startup.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food_ui/food_screen.dart' show FoodScreen;
import 'package:repsilon/food_ui/photos.dart' show CopyPhotoWriter;
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';

import '../stretch_ui/harness.dart' show FakeCoach;
import 'fakes.dart';

final now = Stamp.parse('2030-03-11T06:00:00-08:00');

DateTime wall(int day, int hour, int minute) =>
    DateTime.utc(2030, 3, day, hour, minute);

/// The Kotlin app's settings files as the legacy channel sends them.
Future<Object?> Function(String) kotlinFiles(
  Map<String, Map<String, List<Object?>>?> files,
) =>
    (file) async => files[file];

/// Photos in a folder, not seen before they are listed.
final class _Shelf implements PhotoShelf {
  _Shelf(Directory dir) : _dir = DirShelf(dir);

  final DirShelf _dir;
  var reads = 0;
  var broken = false;
  var _items = <Shelved>[];

  @override
  List<Shelved> get items => _items;

  @override
  Future<void> refresh() async {
    reads++;
    if (broken) throw const FileSystemException('unreadable');
    _items = _dir.items;
  }

  @override
  List<({String name, String folder})> get unseen => const [];

  @override
  File scratch(String name) => _dir.scratch(name);

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) =>
      _dir.put(photo, name, folder, at);

  @override
  Future<bool> remove(List<File> photos) => _dir.remove(photos);

  @override
  Future<bool> move(List<File> photos, String folder) =>
      _dir.move(photos, folder);
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('start'));
  tearDown(() => dir.delete(recursive: true));

  final log = Store();
  log.dispatch(
    now.minusDays(30),
    (_) =>
        Commands.setup({for (final l in Lift.values) l: 135}, Programs.gzclp),
  );
  log.dispatch(
    now.minusDays(1),
    (_) => [
      const CardioStart(entryId: 'c1', activity: 'running', name: 'Running'),
    ],
  );

  test('opens on the carried-over settings, the log, its reminders and '
      'the folder synced', () async {
    await File('${dir.path}/$logName').writeAsBytes(log.bytes);
    final stores = memoryStores();
    final alarms = FakeAlarms();
    final folder = FakeFolder();
    final model = await startApp(
      stores: stores,
      dir: dir,
      alarms: alarms,
      folder: folder,
      read: kotlinFiles({
        'gzclp': {
          'weigh_in_minutes': ['Int', 6 * 60 + 30],
          'stretch_reminder': ['Boolean', true],
          'stretch_reminder_minutes': ['Int', 21 * 60 + 15],
          'folder_uri': ['String', tree],
          'onboarding': ['String', 'done'],
        },
      }),
      clock: () => now,
      offsetOf: (_) => now.offset,
    );
    await pumpEventQueue();
    expect(stores.carryover['migrated'], isTrue);
    expect(model.prefs.weighInMinutes, 6 * 60 + 30);
    expect(model.prefs.folderUri, tree);
    expect(model.state.started, isTrue);
    expect(model.state.cardioActive?.id, 'c1');
    expect(alarms.cardio?.id, 'c1');
    expect(alarms.reminders[HabitKind.weighIn]!.first, wall(11, 6, 30));
    expect(alarms.reminders[HabitKind.stretch]!.first, wall(11, 21, 15));
    expect(alarms.reminders[HabitKind.weighIn], hasLength(14));
    await model.syncLater();
    expect(folder.log, File('${dir.path}/$logName').readAsBytesSync());
    expect(model.folderName, 'Sync');
  });

  test('a first launch with nothing to carry over starts empty, with every '
      'reminder off (Eric 2026-12-17), and writes no log', () async {
    final stores = memoryStores();
    final alarms = FakeAlarms();
    final model = await startApp(
      stores: stores,
      dir: dir,
      alarms: alarms,
      read: kotlinFiles({}),
      clock: () => now,
      offsetOf: (_) => now.offset,
    );
    expect(model.state.started, isFalse);
    expect(alarms.reminders, isEmpty);
    expect(File('${dir.path}/$logName').existsSync(), isFalse);
  });

  group('the meal photos', () {
    late _Shelf shelf;
    late FoodLog food;
    late FakeAlarms alarms;

    setUp(() async {
      final photos = await Directory('${dir.path}/food').create();
      for (final name in [
        '20300225T120000-0800.jpg',
        '20300225T120000-0800_2.jpg',
        '20300304T120000-0800.jpg',
        '20300218T120000-0800.jpg',
        '20300218T120000-0800_x.jpg',
        'notes.txt',
      ]) {
        await File('${photos.path}/$name').create();
      }
      shelf = _Shelf(photos);
      food = FoodLog(shelf, const CopyPhotoWriter());
      alarms = FakeAlarms();
    });

    Future<AppModel> start() async {
      final stores = memoryStores();
      Prefs(stores.gzclp).mealReminder = true;
      await File('${dir.path}/$logName').writeAsBytes(log.bytes);
      final model = await startApp(
        stores: stores,
        dir: dir,
        alarms: alarms,
        food: food,
        read: kotlinFiles({}),
        clock: () => now,
        offsetOf: (_) => now.offset,
      );
      await pumpEventQueue();
      return model;
    }

    final meals = [
      for (final d in [18, 25]) Stamp(Day(2030, 2, d), 12 * 3600, now.offset),
      Stamp(Day(2030, 3, 4), 12 * 3600, now.offset),
    ];

    test('are not listed before the app opens, and set no meal reminder '
        'until they are', () async {
      final model = await start();
      expect(shelf.reads, 0);
      expect(model.meals, isNull);
      expect(alarms.reminders, contains(HabitKind.weighIn));
      expect(alarms.reminders, isNot(contains(HabitKind.meal)));
      food.notifyListeners();
      model.changeSettings((p) => p.mealReminder = true);
      await pumpEventQueue();
      expect(model.meals, isNull);
      expect(alarms.reminders, isNot(contains(HabitKind.meal)));

      await readMeals(model, food);
      await pumpEventQueue();
      expect(shelf.reads, 1);
      expect(model.meals, meals);
      expect(model.prefs.lastMeals, meals);
      expect(alarms.reminders[HabitKind.meal], [
        for (final d in [11, 18]) wall(d, 12, 20),
      ]);
    });

    test(
      'not listed yet, still let the meal reminder be switched off',
      () async {
        alarms.reminders[HabitKind.meal] = [wall(11, 12, 20)];
        final model = await start();
        expect(alarms.reminders[HabitKind.meal], hasLength(1));
        model.changeSettings((p) => p.mealReminder = false);
        await pumpEventQueue();
        expect(alarms.reminders[HabitKind.meal] ?? const [], isEmpty);
      },
    );

    test('that cannot be listed are the ones already known', () async {
      final model = await start();
      shelf.broken = true;
      await readMeals(model, food);
      await pumpEventQueue();
      expect(model.meals, isEmpty);
      expect(alarms.reminders[HabitKind.meal], hasLength(3 * 14));
    });
  });

  testWidgets('progress photos and food open once, after the photos are '
      'listed', (tester) async {
    final folder = Directory('${dir.path}/progress');
    for (final group in ['Body', 'Face']) {
      File('${folder.path}/$group/20300304T120000-0800.jpg')
          .createSync(recursive: true);
    }
    final groups = File('${folder.path}/$categoriesFile')
      ..writeAsStringSync(
        jsonEncode({
          'version': 1,
          'categories': [
            {'id': 1, 'name': 'Body'},
            {'id': 2, 'name': 'Face'},
          ],
          'photos': <String, Object?>{},
        }),
      );
    final before = groups.readAsStringSync();
    final shelf = _Shelf(folder);
    final meals = _Shelf(Directory('${dir.path}/food')..createSync());
    final kit = tempAccountKit();
    final kept = (
      pass: kit.pass,
      album: PhotoAlbum(FoodLog(shelf, const CopyPhotoWriter()), groups),
      gallery: kit.gallery,
      photos: kit.photos,
      scan: kit.scan,
      saveVideo: kit.saveVideo,
      makeVideo: kit.makeVideo,
      lens: kit.lens,
      findLandmarks: kit.findLandmarks,
      brighten: kit.brighten,
    );
    final model = AppModel.memory(now, [])..prefs.onboarding = Onboarding.done;
    Pages pages() => Pages(model, (_) => FakeCoach(), kept: kept);
    final (one, other) = (pages(), pages());
    final frame = Completer<void>();
    listPhotos(
      model,
      shown: frame.future,
      food: FoodLog(meals, const CopyPhotoWriter()),
      album: kept.album.photos,
    );
    await tester.pumpWidget(Repsilon(model: model, kept: kept));
    final home = tester.element(find.byType(HomeScreen));
    unawaited(one.progress(home));
    unawaited(one.progress(home));
    unawaited(other.food(home));
    await tester.pump(const Duration(seconds: 1));
    expect((shelf.reads, meals.reads), (0, 0));
    expect(find.byType(ProgressScreen, skipOffstage: false), findsNothing);
    expect(find.byType(FoodScreen, skipOffstage: false), findsNothing);
    expect(groups.readAsStringSync(), before);

    frame.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(meals.reads, 1);
    expect(model.photosRead, isNull);
    expect(find.byType(ProgressScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(FoodScreen, skipOffstage: false), findsOneWidget);
    expect(kept.album.groups, [(id: 1, name: 'Body'), (id: 2, name: 'Face')]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a streak milestone waits for the meal photos', (tester) async {
    final week = Store();
    for (var i = 1; i <= 8; i++) {
      final at = now.minusDays(i);
      week.dispatch(
        at,
        (_) => [
          BodyWeightLogged(entryId: 'b$i', at: at.format(), weight: 180),
          WaterLogged(id: 'w$i', at: at.format(), ml: 500),
          if (i < 8)
            FoodEstimate(
              meal: FoodLog.name(at),
              label: 'rice',
              kcalLow: 200,
              kcalHigh: 300,
            ),
        ],
      );
    }
    final model = AppModel(
      week,
      prefs: Prefs(MemoryStore())..onboarding = Onboarding.done,
      alarms: FakeAlarms(),
      clock: () => now,
      offsetOf: (_) => now.offset,
      meals: null,
    );
    final prefs = CelebrationPrefs(MemoryStore());
    final celebrations = Celebrations(prefs);
    await tester.pumpWidget(Repsilon(model: model, celebrations: celebrations));
    model.changeSettings((_) {});
    await tester.pump();
    expect(streak(model.state, const [], now.date).days, 7);
    expect(celebrations.queue, isEmpty);
    expect(prefs.milestone, isNull);
    expect(find.text('7 day streak').hitTestable(), findsNothing);

    model.meals = [now.minusDays(8)];
    await tester.pump();
    expect(celebrations.queue, isEmpty);
    expect(find.text('8 day streak').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home shows over an empty log once the setup is over', (
    tester,
  ) async {
    final model = AppModel.memory(now, [])..prefs.onboarding = Onboarding.done;
    await tester.pumpWidget(Repsilon(model: model));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('March 11'), findsOneWidget);
  });
}
