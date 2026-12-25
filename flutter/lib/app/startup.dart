import 'dart:io';

import 'package:flutter/foundation.dart';

import '../food/food_log.dart';
import '../log/time.dart';
import '../platform/alarms.dart';
import '../remind/habit.dart';
import '../settings/carryover.dart';
import '../settings/prefs.dart';
import '../settings/store.dart';
import 'app_model.dart';
import 'log_file.dart';
import 'mirror.dart';

/// The phone's clock, to the second, in the zone it is in now.
Stamp wallClock() {
  final t = DateTime.now();
  return Stamp(
    Day(t.year, t.month, t.day),
    t.hour * 3600 + t.minute * 60 + t.second,
    t.timeZoneOffset.inSeconds,
  );
}

/// The phone's zone offset at [epochSecond].
int zoneOffset(int epochSecond) =>
    DateTime.fromMillisecondsSinceEpoch(epochSecond * 1000)
        .timeZoneOffset
        .inSeconds;

/// Where the log lives. On Android it is the folder the Kotlin app kept it
/// in, `Context.getFilesDir`, so the update finds it; a failed lookup is an
/// error, never another folder, where an empty log would look like a fresh
/// install. On iOS it is the app's Application Support folder, which the
/// channel creates. Elsewhere it is the app's support folder.
Future<Directory> filesDir() async {
  if (Platform.isAndroid || Platform.isIOS) {
    return Directory((await filesChannel.invokeMethod<String>('filesDir'))!);
  }
  final home = Platform.environment['HOME'] ?? '';
  final data = Platform.environment['XDG_DATA_HOME'] ?? '';
  return Directory(
    '${data.isEmpty ? '$home/.local/share' : data}/dev.gzclp.repsilon',
  ).create(recursive: true);
}

/// Opens the app as `AppModel.kt` does: the Kotlin app's settings carried
/// over before anything reads them, then the log in [dir] loaded and
/// folded, the reminders and the cardio notification set from it, and the
/// sync folder synced. [food]'s meals are not known until [readMeals].
Future<AppModel> startApp({
  required Stores stores,
  required Directory dir,
  required Alarms alarms,
  SyncFolder? folder,
  FoodLog? food,
  LegacyRead read = readLegacy,
  Stamp Function() clock = wallClock,
  OffsetOf offsetOf = zoneOffset,
}) async {
  await carryOver(stores, read);
  final prefs = Prefs(stores.gzclp);
  final log = LogFile(File('${dir.path}/$logName'));
  final model = AppModel(
    await log.open(),
    log: log,
    prefs: prefs,
    alarms: alarms,
    folder: folder,
    clock: clock,
    offsetOf: offsetOf,
    meals: food == null ? const [] : null,
  );
  food?.addListener(() {
    if (model.meals case final known?) {
      final times = food.times;
      if (!listEquals(times, known)) model.meals = times;
    }
  });
  await model.open();
  return model;
}

/// Lists the photos once [shown], the first frame, is up.
void listPhotos(
  AppModel model, {
  required Future<void> shown,
  required FoodLog food,
  required FoodLog album,
}) => model.photosRead = shown
    .then((_) => Future.wait([album.load(), readMeals(model, food)]))
    .whenComplete(() => model.photosRead = null);

/// Reads the list of meal photos and tells [model] the meals, those it
/// already knew of when the list cannot be read.
Future<void> readMeals(AppModel model, FoodLog food) async {
  await food.load();
  model.meals = food.times;
}
