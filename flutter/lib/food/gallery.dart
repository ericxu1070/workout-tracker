import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../log/streak.dart';
import '../log/time.dart';
import 'exif.dart';
import 'food_log.dart';

/// The gallery folder every Repsilon photo lives under.
const galleryRoot = 'Pictures/Repsilon';

/// Meal photos' gallery folder.
const mealsFolder = '$galleryRoot/Meals';

/// Progress photos' gallery folder: one folder under it per category.
const bodyFolder = '$galleryRoot/Body';

/// Where the Kotlin app's Save to gallery copied meal photos.
const oldMealsFolder = 'Pictures/Food';

/// One gallery photo as `Gallery.kt` reads it back.
typedef GalleryItem = ({
  String uri,
  String name,
  String folder,
  int size,
  String path,
  bool owned,
});

GalleryItem _item(Object? raw) {
  final m = (raw! as Map<Object?, Object?>).cast<String, Object?>();
  return (
    uri: m['uri']! as String,
    name: m['name']! as String,
    folder: m['folder']! as String,
    size: (m['size']! as num).toInt(),
    path: m['path']! as String,
    owned: m['owned']! as bool,
  );
}

/// How much of the gallery the app may read beyond the photos this install
/// wrote: all of it, the photos the user picked (Android 14), or none. iOS is
/// [unasked] until it has put its question to the user; only then does Settings
/// have a Photos row for the app.
enum GalleryAccess { full, partial, none, unasked }

/// The official builds whose photos live under [galleryRoot].
const releasePackages = {
  'dev.gzclp.tracker',
  'dev.gzclp.tracker.flutter',
  'dev.gzclp.repsilon',
  'dev.gzclp.repsilon.free',
};

/// Where every other official build keeps its photos, so a test build never
/// lists, writes or moves the photos of the app in use.
const playtestRoot = 'Pictures/Repsilon Playtest';

/// The gallery folder the build [package] keeps its photos under. A fork's
/// is named by its app ID, so two apps on one phone never share photos.
String galleryRootOf(String? package) => switch (package) {
  _ when releasePackages.contains(package) => galleryRoot,
  final p? when !p.startsWith('dev.gzclp.') => 'Pictures/$p',
  _ => playtestRoot,
};

/// The phone's gallery through `Gallery.kt` on [channel], with this build's
/// photos under [root].
final class Gallery {
  const Gallery(this.channel, [this.root = galleryRoot]);

  final MethodChannel channel;
  final String root;

  /// Meal photos' folder: [mealsFolder] for the app in use.
  String get meals => '$root/Meals';

  /// Progress photos' folder: [bodyFolder] for the app in use.
  String get body => '$root/Body';

  /// Where Save video puts a timelapse: an album beside the photos' on iOS,
  /// the folder of the same name under Movies on Android.
  String get videos => defaultTargetPlatform == TargetPlatform.iOS
      ? '$root/Timelapses'
      : root.replaceFirst('Pictures/', 'Movies/');

  /// The photos right in [folder], or with [deep] in the folders under it.
  /// On iOS also the [known] ones, each in the folder last seen, while they
  /// are in Photos but in none of its albums.
  Future<List<GalleryItem>> list(
    String folder, {
    bool deep = false,
    Map<String, String>? known,
  }) async => [
    for (final raw
        in await channel.invokeListMethod<Object?>('galleryList', {
              'folder': folder,
              'deep': deep,
              'known': ?known,
            }) ??
            const [])
      _item(raw),
  ];

  /// A copy of [source] as [name] in [folder], taken at [at], read back
  /// with the same name, folder and length, or an error.
  Future<GalleryItem> insert(
    File source,
    String name,
    String folder,
    Stamp at,
  ) async => _item(
    await channel.invokeMethod<Object?>('galleryInsert', {
      'source': source.path,
      'name': name,
      'folder': folder,
      'takenMs': at.epochSecond * 1000,
    }),
  );

  /// The file [uri]'s item names, made now from the photo in the Photos
  /// library, downloaded when only iCloud has it; iOS only.
  Future<File> fetch(String uri) async =>
      File((await channel.invokeMethod<String>('galleryFetch', {'uri': uri}))!);

  /// [source] copied to [out], with [at] as its EXIF time when it is a JPEG
  /// with none, since MediaStore dates a photo only by its EXIF
  /// (`Files.kt` `timedCopy`).
  Future<File> timedCopy(File source, File out, Stamp at) async {
    out.parent.createSync(recursive: true);
    await channel.invokeMethod<String>('timedCopy', {
      'source': source.path,
      'out': out.path,
      ...exifTime(at),
    });
    return out;
  }

  /// Deletes [uris], asking the user for those an earlier install wrote;
  /// true when every one is gone.
  Future<bool> delete(List<String> uris) async =>
      uris.isEmpty ||
      await channel.invokeMethod<bool>('galleryDelete', {'uris': uris}) == true;

  /// Moves [uris] into [folder], asking the user as [delete] does.
  Future<bool> move(List<String> uris, String folder) async =>
      uris.isEmpty ||
      await channel.invokeMethod<bool>('galleryMove', {
            'uris': uris,
            'folder': folder,
          }) ==
          true;

  /// The content URIs of the photos picked in the system Photo Picker,
  /// none when it was closed.
  Future<List<String>> pick() async =>
      await channel.invokeListMethod<String>('pickPhotos') ?? const [];

  /// Whether [uri] still opens: false once its photo is gone from the
  /// phone or the app may no longer read it.
  Future<bool> open(String uri) async =>
      await channel.invokeMethod<bool>('linkOpen', {'uri': uri}) == true;

  /// Makes [out] a copy of the photo at [uri], shrunk as `shrinkPhoto`
  /// does; throws when it cannot.
  Future<void> copy(String uri, File out) =>
      channel.invokeMethod<String>('linkCopy', {'uri': uri, 'out': out.path});

  /// Keeps the app's read access to [uri] past this run; true when
  /// Android granted it.
  Future<bool> hold(String uri) async =>
      await channel.invokeMethod<bool>('linkHold', {'uri': uri}) == true;

  /// Gives back the access [hold] kept.
  Future<void> release(String uri) =>
      channel.invokeMethod<void>('linkRelease', {'uri': uri});

  Future<GalleryAccess> access() async =>
      _access(await channel.invokeMethod<String>('galleryAccess'));

  /// Asks Android for the photos from an earlier install, or iOS for the
  /// Photos library. iOS asks once; after that this opens the app's page in
  /// Settings, unless [settings] is false.
  Future<GalleryAccess> ask({bool settings = true}) async => _access(
    await channel.invokeMethod<String>('askGalleryAccess', {
      'settings': settings,
    }),
  );

  static GalleryAccess _access(String? s) =>
      GalleryAccess.values.asNameMap()[s] ?? GalleryAccess.none;
}

/// A [PhotoShelf] in the gallery under [root]: its photos, and with [deep]
/// a folder of them per name under it. Photos are written to [scratchDir]
/// first, and read through the file path MediaStore gives each one.
final class GalleryShelf implements PhotoShelf {
  GalleryShelf(this.gallery, this.root, this.scratchDir, {this.deep = false});

  final Gallery gallery;
  final String root;
  final Directory scratchDir;
  final bool deep;
  var _items = <GalleryItem>[];

  /// The gallery item behind each photo's path.
  final _uris = <String, String>{};

  @override
  List<Shelved> get items => [
    for (final i in _items) (file: File(i.path), folder: _folder(i.folder)),
  ];

  @override
  List<({String name, String folder})> get unseen => const [];

  String _folder(String folder) =>
      folder == root ? '' : folder.substring(root.length + 1);

  String _under(String folder) => folder.isEmpty ? root : '$root/$folder';

  /// The gallery item behind [photo], or null.
  String? uriOf(File photo) => _uris[photo.path];

  @override
  Future<void> refresh() async {
    final all = await gallery.list(root, deep: deep);
    _items = [
      for (final i in all)
        if (i.folder == root ||
            deep && !i.folder.substring(root.length + 1).contains('/'))
          i,
    ];
    _uris
      ..clear()
      ..addEntries([for (final i in _items) MapEntry(i.path, i.uri)]);
  }

  @override
  File scratch(String name) {
    scratchDir.createSync(recursive: true);
    return File('${scratchDir.path}/$name');
  }

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) async {
    try {
      final item = await gallery.insert(photo, name, _under(folder), at);
      _items = [..._items, item];
      _uris[item.path] = item.uri;
      return File(item.path);
    } finally {
      if (photo.existsSync()) photo.deleteSync();
    }
  }

  @override
  Future<bool> remove(List<File> photos) async {
    final uris = [for (final f in photos) ?_uris[f.path]];
    final done = await gallery.delete(uris);
    await refresh();
    return done && uris.length == photos.length;
  }

  @override
  Future<bool> move(List<File> photos, String folder) async {
    final uris = [for (final f in photos) ?_uris[f.path]];
    return await gallery.move(uris, _under(folder)) &&
        uris.length == photos.length;
  }
}

/// A category's gallery folder name: its name without the characters a
/// file name cannot hold, and never empty or hidden.
String folderName(String category) {
  final s = category
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '-')
      .replaceFirst(RegExp(r'^\.+'), '');
  return s.isEmpty ? '-' : s;
}

/// What one start's [moveIntoGallery] did: photos moved, photos kept in
/// the app for the next start, and old `Pictures/Food` copies folded in.
typedef Moved = ({int moved, int kept, int folded});

/// Moves every photo the app kept in its own storage into the gallery:
/// meals in [food] into [Gallery.meals], progress photos in
/// [progress] into their category's folder under [Gallery.body], by the
/// categories in [categories]. Each goes in as a copy in [scratch] with its
/// name's time as its EXIF time when it has none ([Gallery.timedCopy]). An
/// app file is deleted only once its gallery item is inserted and read back
/// with its name and that copy's length; on any failure it stays for the
/// next start. A meal the Kotlin app also saved to
/// [oldMealsFolder] is moved from there instead of copied, or that copy is
/// deleted once the meal is in, so a meal is never in the gallery twice.
Future<Moved> moveIntoGallery(
  Gallery gallery, {
  required Directory food,
  required Directory progress,
  required String firstCategory,
  required Directory scratch,
}) async {
  var (moved, kept, folded) = (0, 0, 0);
  Future<void> one(File f, String folder, GalleryItem? old) async {
    final name = f.uri.pathSegments.last;
    final at = mealTime(name)!;
    final size = f.lengthSync();
    final copy = await gallery.timedCopy(f, File('${scratch.path}/$name'), at);
    try {
      final timed = copy.lengthSync();
      final there = (await gallery.list(folder))
          .where((i) => i.name == name)
          .firstOrNull;
      if (there != null && there.size != timed) {
        kept++;
        return;
      }
      if (there == null) {
        if (old != null && old.owned && old.size == size) {
          if (!await gallery.move([old.uri], folder)) throw StateError('move');
          final back = (await gallery.list(folder))
              .where((i) => i.uri == old.uri)
              .firstOrNull;
          if (back == null || back.name != name || back.size != size) {
            throw StateError('moved $name');
          }
          folded++;
        } else {
          final item = await gallery.insert(copy, name, folder, at);
          if (item.name != name || item.size != timed) {
            await gallery.delete([item.uri]);
            throw StateError('inserted $name');
          }
          if (old != null && old.owned && await gallery.delete([old.uri])) {
            folded++;
          }
        }
      }
    } finally {
      if (copy.existsSync()) copy.deleteSync();
    }
    f.deleteSync();
    if (File('${f.path}.uri') case final sidecar when sidecar.existsSync()) {
      sidecar.deleteSync();
    }
    moved++;
  }

  Future<void> each(File f, String folder, GalleryItem? old) async {
    try {
      await one(f, folder, old);
    } on Object {
      kept++;
    }
  }

  final meals = _photos(food);
  if (meals.isNotEmpty) {
    final old = {
      for (final i in await _listOr(gallery, oldMealsFolder)) i.name: i,
    };
    for (final f in meals) {
      await each(f, gallery.meals, old[f.uri.pathSegments.last]);
    }
  }
  if (progress.existsSync()) {
    for (final f in progress.listSync().whereType<File>()) {
      if (f.path.endsWith('.deleted')) f.deleteSync();
    }
  }
  final shots = _photos(progress);
  if (shots.isNotEmpty) {
    final names = _categoryNames(progress, firstCategory);
    for (final f in shots) {
      final c = names.of[f.uri.pathSegments.last] ?? names.first;
      await each(f, '${gallery.body}/${folderName(c)}', null);
    }
  }
  return (moved: moved, kept: kept, folded: folded);
}

Future<List<GalleryItem>> _listOr(Gallery g, String folder) async {
  try {
    return await g.list(folder);
  } on Object {
    return const [];
  }
}

List<File> _photos(Directory dir) => !dir.existsSync()
    ? const []
    : [
        for (final f in dir.listSync().whereType<File>())
          if (mealTime(f.uri.pathSegments.last) != null) f,
      ];

/// The category names the progress photos' old `categories.json` gave each
/// photo by file name, and the first category's.
({Map<String, String> of, String first}) _categoryNames(
  Directory progress,
  String fallback,
) {
  try {
    final json = jsonDecode(
      File('${progress.path}/categories.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final names = {
      for (final c in json['categories']! as List<Object?>)
        if (c case {'id': final int id, 'name': final String name}) id: name,
    };
    return (
      of: {
        for (final MapEntry(:key, :value)
            in (json['photos']! as Map<String, Object?>).entries)
          key: ?names[value],
      },
      first: names.values.firstOrNull ?? fallback,
    );
  } on Object {
    return (of: const {}, first: fallback);
  }
}
