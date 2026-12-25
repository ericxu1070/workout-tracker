import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/startup.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food_ui/photos.dart' show CopyPhotoWriter;
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/store.dart';

import 'fakes.dart';

final now = Stamp.parse('2030-03-11T06:00:00-08:00');

DateTime wall(int day, int hour, int minute) =>
    DateTime.utc(2030, 3, day, hour, minute);

/// The Kotlin app's settings files as the legacy channel sends them.
Future<Object?> Function(String) kotlinFiles(
  Map<String, Map<String, List<Object?>>?> files,
) =>
    (file) async => files[file];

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

  test('the meal photos teach the meal reminder', () async {
    final food = await Directory('${dir.path}/food').create();
    for (final name in [
      '20300225T120000-0800.jpg',
      '20300225T120000-0800_2.jpg',
      '20300304T120000-0800.jpg',
      '20300218T120000-0800.jpg',
      '20300218T120000-0800_x.jpg',
      'notes.txt',
    ]) {
      await File('${food.path}/$name').create();
    }
    final model = await startApp(
      stores: memoryStores(),
      dir: dir,
      alarms: FakeAlarms(),
      food: FoodLog(DirShelf(food), const CopyPhotoWriter()),
      read: kotlinFiles({}),
      clock: () => now,
      offsetOf: (_) => now.offset,
    );
    expect(model.meals, [
      for (final d in [18, 25]) Stamp(Day(2030, 2, d), 12 * 3600, now.offset),
      Stamp(Day(2030, 3, 4), 12 * 3600, now.offset),
    ]);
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
