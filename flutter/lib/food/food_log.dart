import 'dart:io';

import '../log/kotlin.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../remind/habit.dart' show dayStartHour;

/// The day a meal or a scanned food counts toward: its own date, or the day
/// before for one eaten after midnight and before [dayStartHour], as Dinner.
/// Every place that shows a day of food reads it (ADR 65).
Day foodDay(Stamp at) =>
    at.hour < dayStartHour ? at.date.minusDays(1) : at.date;

/// The part of the day a meal falls in, for display only: Breakfast from
/// 04:00 to 10:59, Lunch from 11:00 to 15:59, Dinner from 16:00 to 03:59.
enum MealGroup {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner');

  const MealGroup(this.label);

  final String label;

  static MealGroup of(Stamp at) => switch (at.hour) {
    final h when h >= dayStartHour && h < 11 => breakfast,
    final h when h >= 11 && h < 16 => lunch,
    _ => dinner,
  };
}

/// One meal: its photos, oldest first, all named for the meal's time. [file]
/// is the first photo still there and keys the meal.
final class Meal {
  Meal(this.file, this.at, [List<File>? photos]) : photos = photos ?? [file];

  final File file;
  final Stamp at;
  final List<File> photos;

  @override
  bool operator ==(Object other) =>
      other is Meal &&
      other.file.path == file.path &&
      other.at == at &&
      other.photos.length == photos.length &&
      [
        for (var i = 0; i < photos.length; i++)
          other.photos[i].path == photos[i].path,
      ].every((same) => same);

  @override
  int get hashCode => Object.hash(file.path, at, photos.length);

  @override
  String toString() => 'Meal(${file.path}, $at, ${photos.length} photos)';
}

/// Saves a picked or camera photo as a meal photo: decoded upright, its short
/// side at most [FoodLog.shortSide] (see `downscale` in `classifier.dart`),
/// a JPEG at quality 82 with the meal's time as its EXIF capture time.
abstract interface class MealPhotoWriter {
  Future<void> write(File source, File out, Stamp at);
}

/// The copy of each meal photo in the system gallery, under
/// [GalleryExport.relativePath]. The app's own file stays the meal's source
/// of truth; the Kotlin app records each copy's content URI beside the photo
/// in [uriFileFor].
abstract interface class GalleryExport {
  static const relativePath = 'Pictures/Food';

  static File uriFileFor(File mealFile) =>
      File('${mealFile.parent.path}/${_name(mealFile)}.uri');

  Future<void> export(Meal meal);

  /// Deletes [meal]'s gallery copy, true when there was one.
  Future<bool> delete(Meal meal);
}

/// No gallery: the photos stay only in the app.
final class NoGalleryExport implements GalleryExport {
  const NoGalleryExport();

  @override
  Future<void> export(Meal meal) async {}

  @override
  Future<bool> delete(Meal meal) async => false;
}

/// Meal photos in app-private storage (`filesDir/food`), named for the meal's
/// time, so the folder is the log: `<time>.jpg`, then `<time>_2.jpg`,
/// `<time>_3.jpg`. Never mirrored or synced.
final class FoodLog {
  FoodLog(this.dir, this.writer, {this.export = const NoGalleryExport()});

  static const shortSide = 1080;
  static const longLimit = 4096;

  final Directory dir;
  final MealPhotoWriter writer;
  final GalleryExport export;

  List<Meal> meals() {
    if (!dir.existsSync()) return [];
    final byTime = <Stamp, List<File>>{};
    for (final f in dir.listSync().whereType<File>()) {
      final at = parse(_name(f));
      if (at != null) (byTime[at] ??= []).add(f);
    }
    return sortedBy<Meal, Stamp>([
      for (final MapEntry(key: at, value: files) in byTime.entries)
        if (sortedBy<File, num>(files, (f) => _index(_name(f))) case final s)
          Meal(s.first, at, s),
    ], (m) => m.at);
  }

  /// Saves [photos] as one meal at [at], a second later while another meal
  /// holds that second, then deletes the sources.
  Future<Meal> add(List<File> photos, Stamp at) async {
    if (photos.isEmpty) throw ArgumentError('A meal needs a photo');
    dir.createSync(recursive: true);
    final taken = {for (final m in meals()) m.at.epochSecond};
    var t = at;
    while (taken.contains(t.epochSecond)) {
      t = t.plusSeconds(1);
    }
    Meal? meal;
    for (final (i, photo) in photos.indexed) {
      meal = await _save(photo, t, i + 1, meal);
    }
    return meal!;
  }

  Future<Meal> _save(File photo, Stamp at, int index, Meal? meal) async {
    dir.createSync(recursive: true);
    final out = File('${dir.path}/${name(at, index)}');
    final tmp = File('${out.path}.tmp');
    await writer.write(photo, tmp, at);
    tmp.renameSync(out.path);
    if (photo.existsSync()) photo.deleteSync();
    await export.export(Meal(out, at)).onError((_, _) {});
    return meal == null
        ? Meal(out, at)
        : Meal(meal.file, meal.at, [...meal.photos, out]);
  }

  /// Deletes one of a meal's photos and its gallery copy.
  Future<bool> removePhoto(Meal meal, File photo) async {
    await export.delete(Meal(photo, meal.at)).onError((_, _) => false);
    if (!photo.existsSync()) return false;
    photo.deleteSync();
    return true;
  }

  /// Deletes every photo of [meal] and every gallery copy.
  Future<bool> delete(Meal meal) async {
    var all = true;
    for (final p in meal.photos) {
      all = await removePhoto(meal, p) && all;
    }
    return all;
  }

  /// The [index]th photo of the meal at [at]; the first has no suffix.
  static String name(Stamp at, [int index = 1]) =>
      '${_format(at)}${index > 1 ? '_$index' : ''}.jpg';

  /// The time of the meal a photo named [name] belongs to, or null.
  static Stamp? parse(String name) => mealTime(name);

  /// The `food_estimate` name of a food scanned at [at]; only the log has it.
  static String scanName(Stamp at) => '${_format(at)}.scan';
}

String _name(File f) => f.uri.pathSegments.last;

int _index(String name) {
  final base = name.endsWith('.jpg')
      ? name.substring(0, name.length - 4)
      : name;
  final cut = base.indexOf('_');
  if (cut < 0) return 1;
  final suffix = base.substring(cut + 1);
  final n = int.tryParse(suffix);
  return n != null && '$n' == suffix && n >= 2 && n <= 0x7fffffff ? n : 0;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _format(Stamp at) {
  final y = at.date.year;
  final year = y > 9999
      ? '+$y'
      : y < 0
      ? '-${(-y).toString().padLeft(4, '0')}'
      : y.toString().padLeft(4, '0');
  final o = at.offset.abs();
  return '$year${_two(at.date.month)}${_two(at.date.day)}T'
      '${_two(at.hour)}${_two(at.minute)}${_two(at.second)}'
      '${at.offset < 0 ? '-' : '+'}${_two(o ~/ 3600)}${_two(o ~/ 60 % 60)}';
}
