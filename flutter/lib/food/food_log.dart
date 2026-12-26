import 'dart:io';

import 'package:flutter/foundation.dart';

import '../log/kotlin.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../remind/habit.dart' show dayStartHour;

/// The day a meal or a scanned food counts toward: its own date, or the day
/// before for one eaten after midnight and before [dayStartHour], as Dinner.
/// Every place that shows a day of food reads it.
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

  static MealGroup of(Stamp at) => ofHour(at.hour);

  static MealGroup ofHour(int hour) => switch (hour) {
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

/// A photo where a [PhotoShelf] keeps it, and the folder under the shelf
/// that holds it: empty for the shelf's own top.
typedef Shelved = ({File file, String folder});

/// Where a [FoodLog]'s photos live: the phone's gallery on Android
/// (`gallery.dart`), the Photos library on iOS (`photos_shelf.dart`), a
/// folder in the app's storage elsewhere.
abstract interface class PhotoShelf {
  /// The photos as last read, every folder's.
  List<Shelved> get items;

  /// The photos known to be in the gallery that [items] lacks, because the
  /// app may not read them now or they are still in iCloud.
  List<({String name, String folder})> get unseen;

  /// Reads the photos again.
  Future<void> refresh();

  /// Where a photo named [name] is written before [put] shelves it.
  File scratch(String name);

  /// Shelves [photo], written at [scratch], as [name] in [folder], and
  /// returns where it lives; [photo] is gone either way.
  Future<File> put(File photo, String name, String folder, Stamp at);

  /// Deletes [photos], true when every one is gone.
  Future<bool> remove(List<File> photos);

  /// Moves [photos] into [folder], true when every one moved.
  Future<bool> move(List<File> photos, String folder);
}

/// Whether [photo] is there with something in it: a power cut can leave a
/// file empty that was not [flushed].
bool stored(File photo) => photo.existsSync() && photo.lengthSync() > 0;

/// [photo], its bytes on the disk and not only in memory, so a rename after
/// this never outlives them.
File flushed(File photo) {
  photo.openSync()
    ..flushSync()
    ..closeSync();
  return photo;
}

/// Photos in a folder of the app's own storage, one sub-folder each for
/// the named folders. While the app runs, a move never gives a photo the path
/// another one had, so a path a page or a batch still holds cannot lead to
/// the wrong photo.
final class DirShelf implements PhotoShelf {
  DirShelf(this.dir) {
    _clearPicked();
  }

  final Directory dir;

  /// Deletes the copies of picked photos that a killed app left at [scratch];
  /// the photos they were made from are still in the gallery.
  void _clearPicked() {
    if (!dir.existsSync()) return;
    for (final f in dir.listSync().whereType<File>()) {
      if (!_picked.hasMatch(_name(f))) continue;
      try {
        f.deleteSync();
      } on FileSystemException {
        continue;
      }
    }
  }

  static final _picked = RegExp(r'^picked-\d+\.jpg\.tmp');

  /// The photo each path last held, and the last path of each photo the user
  /// has not deleted.
  final _held = <String, Object>{};
  final _at = <Object, String>{};

  void _hold(String path, Object photo) {
    final before = _held[path];
    if (before != photo && _at[before] == path) _at.remove(before);
    _held[path] = photo;
    _at[photo] = path;
  }

  /// Where the photo that was at [photo]'s path is now, or [photo].
  File now(File photo) => switch (_at[_held[photo.path]]) {
    final path? => File(path),
    null => photo,
  };

  String _to(File photo, String folder) =>
      '${_in(folder).path}/${_name(photo)}';

  /// Whether [photos] can all move into [folder] without any taking the path
  /// of another photo, there now or, when named for its time, before.
  bool fits(List<File> photos, String folder) {
    final to = {for (final f in photos) _to(f, folder)};
    return to.length == photos.length &&
        photos.every((f) {
          final path = _to(f, folder);
          final before = _held[path];
          return f.existsSync() &&
              (!File(path).existsSync() ||
                  FileSystemEntity.identicalSync(f.path, path)) &&
              (before == null ||
                  before == _held[f.path] ||
                  mealTime(_name(f)) == null);
        });
  }

  /// Deletes the file of [photo], which lives on elsewhere, so its path stays
  /// its own.
  void drop(File photo) {
    photo.deleteSync();
    if (!_held.containsKey(photo.path)) _hold(photo.path, Object());
  }

  /// Ends [photo], which the user deleted. Its paths stay its own until a
  /// new photo of its name is added.
  void forget(File photo) => _at.remove(_held[photo.path] ??= Object());

  @override
  List<Shelved> get items => [
    if (dir.existsSync())
      for (final e in dir.listSync())
        if (e is File)
          (file: e, folder: '')
        else if (e is Directory)
          for (final f in e.listSync().whereType<File>())
            (file: f, folder: e.path.substring(dir.path.length + 1)),
  ];

  @override
  List<({String name, String folder})> get unseen => const [];

  @override
  Future<void> refresh() async {}

  Directory _in(String folder) =>
      folder.isEmpty ? dir : Directory('${dir.path}/$folder');

  @override
  File scratch(String name) {
    dir.createSync(recursive: true);
    return File('${dir.path}/$name.tmp');
  }

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) async {
    final to = File('${_in(folder).path}/$name');
    if (to.existsSync()) throw StateError('$name is there already');
    to.parent.createSync(recursive: true);
    final out = flushed(photo).renameSync(to.path);
    _held.removeWhere(
      (path, photo) => path.endsWith('/$name') && !_at.containsKey(photo),
    );
    _hold(out.path, Object());
    return out;
  }

  @override
  Future<bool> remove(List<File> photos) async {
    var all = true;
    for (final f in photos) {
      if (f.existsSync()) {
        f.deleteSync();
        forget(f);
      } else if (now(f).existsSync()) {
        all = false;
      }
    }
    return all;
  }

  @override
  Future<bool> move(List<File> photos, String folder) async {
    if (!fits(photos, folder)) return false;
    _in(folder).createSync(recursive: true);
    for (final f in photos) {
      final out = f.renameSync(_to(f, folder));
      _hold(out.path, _held[f.path] ??= Object());
    }
    return true;
  }
}

/// Meal photos on a [PhotoShelf], named for the meal's time, so the shelf is
/// the log: `<time>.jpg`, then `<time>_2.jpg`, `<time>_3.jpg`. Never
/// mirrored or synced. Progress photos use one too, a folder per category.
/// It tells its listeners when the photos change.
final class FoodLog extends ChangeNotifier {
  FoodLog(this.shelf, this.writer) {
    if (shelf case final Listenable l) l.addListener(notifyListeners);
  }

  static const shortSide = 1080;
  static const longLimit = 4096;

  final PhotoShelf shelf;
  final MealPhotoWriter writer;

  /// The meals in [folder], or in every folder; a meal's photos share one.
  List<Meal> meals([String? folder]) {
    final byTime = <Stamp, List<File>>{};
    for (final s in shelf.items) {
      if (folder != null && s.folder != folder) continue;
      final at = parse(_name(s.file));
      if (at != null) (byTime[at] ??= []).add(s.file);
    }
    return sortedBy<Meal, Stamp>([
      for (final MapEntry(key: at, value: files) in byTime.entries)
        if (sortedBy<File, num>(files, (f) => _index(_name(f))) case final s)
          Meal(s.first, at, s),
    ], (m) => m.at);
  }

  /// When each meal was, those whose photos are [PhotoShelf.unseen]
  /// included.
  List<Stamp> get times => sortedBy<Stamp, Stamp>(
    {
      for (final m in meals()) m.at,
      for (final u in shelf.unseen) ?parse(u.name),
    }.toList(),
    (t) => t,
  );

  /// The folder [photo] is in.
  String folderOf(File photo) =>
      shelf.items.where((s) => s.file.path == photo.path).firstOrNull?.folder ??
      '';

  /// Reads the photos again, as after one is deleted or moved elsewhere.
  /// A failed read keeps the photos as they were.
  Future<bool> load() async {
    try {
      await shelf.refresh();
    } on Object {
      return false;
    }
    notifyListeners();
    return true;
  }

  /// The seconds of the photos being saved now.
  final _saving = <int>{};

  /// Runs [save] with the second [free] gives, which no other save then gets.
  Future<T> claim<T>(Stamp at, Future<T> Function(Stamp at) save) async {
    final t = free(at);
    _saving.add(t.epochSecond);
    try {
      return await save(t);
    } finally {
      _saving.remove(t.epochSecond);
    }
  }

  /// [at], or the first second after it that no meal holds or is being saved
  /// at.
  Stamp free(Stamp at) {
    final taken = {for (final t in times) t.epochSecond, ..._saving};
    var t = at;
    while (taken.contains(t.epochSecond)) {
      t = t.plusSeconds(1);
    }
    return t;
  }

  /// Saves [photos] as one meal at [at] in [folder], a second later while
  /// another meal holds that second, then deletes the sources.
  Future<Meal> add(List<File> photos, Stamp at, [String folder = '']) async {
    if (photos.isEmpty) throw ArgumentError('A meal needs a photo');
    return claim(at, (t) async {
      Meal? meal;
      try {
        for (final (i, photo) in photos.indexed) {
          meal = await _save(photo, t, i + 1, meal, folder);
        }
      } finally {
        notifyListeners();
      }
      return meal!;
    });
  }

  Future<Meal> _save(
    File photo,
    Stamp at,
    int index,
    Meal? meal,
    String folder,
  ) async {
    final tmp = shelf.scratch(name(at, index));
    try {
      await writer.write(photo, tmp, at);
    } on Object {
      if (tmp.existsSync()) tmp.deleteSync();
      rethrow;
    }
    final out = await shelf.put(tmp, name(at, index), folder, at);
    if (photo.existsSync()) photo.deleteSync();
    return meal == null
        ? Meal(out, at)
        : Meal(meal.file, meal.at, [...meal.photos, out]);
  }

  /// Deletes one of a meal's photos.
  Future<bool> removePhoto(Meal meal, File photo) => _remove([photo]);

  /// Deletes every photo of [meal].
  Future<bool> delete(Meal meal) => _remove(meal.photos);

  /// Deletes every photo of [meals], and [also].
  Future<bool> deleteAll(List<Meal> meals, {File? also}) =>
      _remove([for (final m in meals) ...m.photos, ?also]);

  Future<bool> _remove(List<File> photos) async {
    try {
      return await shelf.remove(photos);
    } on Object {
      return false;
    } finally {
      notifyListeners();
    }
  }

  /// Moves every photo of [meals] into [folder].
  Future<bool> move(List<Meal> meals, String folder) async {
    try {
      return await shelf.move([for (final m in meals) ...m.photos], folder);
    } on Object {
      return false;
    } finally {
      await shelf.refresh().onError((_, _) {});
      notifyListeners();
    }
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
