import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../food/gallery.dart'
    show Gallery, GalleryAccess, GalleryShelf, bodyFolder, folderName;
import '../food/photos_shelf.dart';
import '../food_ui/meal_sheet.dart' show MealPhoto;
import '../food_ui/photos.dart' as picker;
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'account_tab.dart' show LatestPhoto, TileOutline, photoCount;
import 'align.dart';
import 'film.dart';
import 'framing.dart';
import 'landmarks.dart';
import 'linked_shelf.dart';
import 'progress_camera.dart';
import 'timelapse.dart';

/// The folder under the app's files that holds [categoriesFile], and on a
/// phone without a gallery the progress photos too.
const progressFolder = 'progress';

/// The file that names the progress photos' groups in their order;
/// a photo's group is the folder it is in.
const categoriesFile = 'categories.json';

/// The category every photo went into before groups were the user's to
/// add; one that still has photos stays a group.
const firstCategory = 'Body';

/// A group's chosen thumbnail, in the group's own folder; not a progress
/// photo, as its name holds no time.
const thumbnailName = 'thumbnail.jpg';

typedef PhotoGroup = ({int id, String name});

/// Whether a group other than [id] already keeps its photos in the folder
/// that [name] would get.
bool groupNameTaken(List<PhotoGroup> groups, int? id, String name) =>
    name.trim().isNotEmpty &&
    groups.any(
      (g) =>
          g.id != id &&
          PhotoAlbum._key(folderName(g.name)) ==
              PhotoAlbum._key(folderName(name)),
    );

/// Whether [name] can be saved for the group [id], or a new one: not blank
/// and not [groupNameTaken].
bool groupNameOk(List<PhotoGroup> groups, int? id, String name) =>
    name.trim().isNotEmpty && !groupNameTaken(groups, id, name);

/// The progress photos in [photos]: ungrouped, or sorted into groups the
/// user names and orders, which [file] holds in order. Ungrouped photos sit
/// in the top folder. A grouped photo is in its group's folder, named for
/// it ([folderName]), and a folder no group names becomes a group
/// at the end, so a reinstall finds every one. A photo in the top folder
/// that [file] names by file name keeps that group. A group's
/// thumbnail is the [thumbnailName] photo in its folder, else its newest
/// photo. Each photo's [framing] is kept in [file] too, by file name.
/// Nothing is written until [sync], which the page runs as it opens.
final class PhotoAlbum with ChangeNotifier {
  PhotoAlbum(this.photos, this.file) {
    var json = <String, Object?>{};
    try {
      json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      _version = json['version'] as int? ?? 1;
      for (final c in json['categories']! as List<Object?>) {
        final m = c! as Map<String, Object?>;
        _groups.add((id: m['id']! as int, name: m['name']! as String));
      }
      for (final MapEntry(:key, :value)
          in (json['photos']! as Map<String, Object?>).entries) {
        _of[key] = value! as int;
      }
    } on Object {
      _groups.clear();
      _of.clear();
    }
    try {
      for (final MapEntry(:key, :value)
          in (json['frames'] as Map<String, Object?>? ?? {}).entries) {
        if (value case [final num x, final num y, final num zoom]) {
          _frames[key] = clampFraming((
            x: x.toDouble(),
            y: y.toDouble(),
            zoom: zoom.toDouble(),
          ));
        }
      }
    } on Object {
      _frames.clear();
    }
    if (json['anchors'] case final Map<String, Object?> all) {
      for (final MapEntry(:key, :value) in all.entries) {
        if (value case [
          final num x1,
          final num y1,
          final num x2,
          final num y2,
        ]) {
          _anchors[key] = (
            Offset(x1.clamp(0, 1).toDouble(), y1.clamp(0, 1).toDouble()),
            Offset(x2.clamp(0, 1).toDouble(), y2.clamp(0, 1).toDouble()),
          );
        }
      }
    }
    for (final (names, key) in [
      (_references, 'references'),
      (_found, 'found'),
      (_passed, 'passed'),
    ]) {
      if (json[key] case final List<Object?> all) {
        names.addAll(all.whereType<String>());
      }
    }
    _settled = json.isEmpty || json['settled'] == true;
  }

  static const version = 2;

  final FoodLog photos;
  final File file;
  final _groups = <PhotoGroup>[];
  final _of = <String, int>{};
  final _frames = <String, Framing>{};
  final _anchors = <String, Anchors>{};
  final _references = <String>{};
  final _found = <String>{};
  final _passed = <String>{};

  /// Whether [_settle] ran on this album.
  late bool _settled;
  var _version = version;
  var _renaming = false;

  static String _name(File f) => f.uri.pathSegments.last;

  /// What [folder] is compared by. An album renamed in Photos can have a name
  /// [folderName] would change, and still belongs to the group shown for it.
  static String _key(String folder) => folder.isEmpty
      ? ''
      : folderName(folder.replaceFirst(RegExp(r'^[\s.]+'), '')).toLowerCase();

  /// Every progress photo on its own, oldest first, two of the same second
  /// and name included.
  List<Meal> get shots => [
    for (final m in photos.meals())
      for (final f in m.photos) Meal(f, m.at),
  ];

  String _folderOf(Meal shot) => photos.folderOf(shot.file);

  /// Each photo's folder by its path, for every photo at once.
  Map<String, String> get _folders => {
    for (final s in photos.shelf.items) s.file.path: s.folder,
  };

  /// Drops the "Body" every album had before groups (id 1) when it holds
  /// no photo, adds a group for each folder no group names, and saves the
  /// list when it changed or was never saved. It waits while [rename]
  /// moves photos, whose new folder no group names yet.
  void sync() {
    if (_renaming) return;
    var changed = !file.existsSync();
    if (_version < version && photos.shelf.unseen.isEmpty) {
      _groups.removeWhere(
        (g) => g == (id: 1, name: firstCategory) && of(g.id).isEmpty,
      );
      _version = version;
      changed = true;
    }
    final named = {for (final g in _groups) _key(folderName(g.name))};
    final folders = _folders;
    for (final shot in shots) {
      final f = folders[shot.file.path] ?? '';
      if (f.isNotEmpty && !named.contains(_key(f))) {
        _groups.add((id: _next, name: f));
        named.add(_key(f));
        changed = true;
      }
    }
    if (changed) _save();
  }

  Future<bool> get _known async => await library?.known() ?? true;

  /// Whether [group] has photos the app cannot show now, so it can be
  /// neither renamed nor deleted whole.
  bool _unseen(int group) {
    final key = _key(_folder(group));
    return photos.shelf.unseen.any((u) => _key(u.folder) == key);
  }

  /// How many photos of [group], or with null of the whole album, are in
  /// Photos but need access to show.
  int hidden([int? group]) => [
    for (final h in library?.hidden ?? const [])
      if (group == null || _key(h.folder) == _key(_folder(group))) h,
  ].length;

  /// The Photos library behind the album on iOS, or null.
  PhotosShelf? get library => switch (photos.shelf) {
    LinkedShelf(:final PhotosShelf inner) => inner,
    _ => null,
  };

  /// Lists [photos] again, then forgets the framings and groups of photos
  /// deleted outside the app, but only from a listing known complete: the
  /// gallery's with full access, read and not empty.
  Future<void> load() async {
    final shelf = photos.shelf;
    final full =
        shelf is LinkedShelf &&
        shelf.inner is GalleryShelf &&
        await shelf.gallery.access().then(
          (a) => a == GalleryAccess.full,
          onError: (_) => false,
        );
    if (!await photos.load() || _renaming) return;
    _settle();
    if (!full) return;
    if (shelf.inner.items.isEmpty) return;
    final keep = {
      for (final s in photos.shelf.items) _name(s.file),
      if (shelf.shown.existsSync())
        for (final f in shelf.shown.listSync(recursive: true))
          if (f is File) _name(f),
    };
    int count() =>
        _frames.length +
        _of.length +
        _anchors.length +
        _references.length +
        _passed.length;
    final before = count();
    _frames.removeWhere((k, _) => !keep.contains(k));
    _of.removeWhere((k, _) => !keep.contains(k));
    _anchors.removeWhere((k, _) => !keep.contains(k));
    _references.removeWhere((k) => !keep.contains(k));
    _found.removeWhere((k) => !keep.contains(k));
    _passed.removeWhere((k) => !keep.contains(k));
    if (count() != before) _save();
  }

  /// Once per album: in a group of one of the five names that the user aligned
  /// by hand before the app found points in it, passes the photos already there
  /// that have none, so only new ones are looked at.
  void _settle() {
    if (_settled) return;
    for (final g in _groups.where((g) => Fixed.named(g.name) != null)) {
      final key = _key(_folder(g.id));
      final names = {
        for (final s in of(g.id)) _name(s.file),
        for (final u in photos.shelf.unseen)
          if (_key(u.folder) == key) u.name,
      };
      if (names.any(_found.contains)) continue;
      final (placed, bare) = (
        names.where(_anchors.containsKey),
        names.where((n) => !_anchors.containsKey(n)),
      );
      if (placed.any((n) => !_passed.contains(n))) _passed.addAll(bare);
    }
    _settled = true;
    _save();
  }

  int get _next => _groups.fold(0, (m, g) => math.max(m, g.id)) + 1;

  List<PhotoGroup> get groups => List.unmodifiable(_groups);

  PhotoGroup _group(int id) => _groups.firstWhere((g) => g.id == id);

  String _folder(int? group) =>
      group == null ? '' : folderName(_group(group).name);

  int? _looseGroup(Meal shot) => switch (_of[_name(shot.file)]) {
    final id? when _groups.any((g) => g.id == id) => id,
    _ => null,
  };

  /// [group]'s photos, or with null the ungrouped ones, oldest first.
  List<Meal> of(int? group) {
    final key = _key(_folder(group));
    final folders = _folders;
    return [
      for (final shot in shots)
        if (folders[shot.file.path] ?? '' case final f
            when f.isEmpty
                ? _looseGroup(shot) == group
                : group != null && _key(f) == key)
          shot,
    ];
  }

  /// The thumbnail chosen for [group], or null.
  File? chosen(int group) {
    final key = _key(_folder(group));
    return photos.shelf.items
        .where((s) => _key(s.folder) == key && _name(s.file) == thumbnailName)
        .firstOrNull
        ?.file;
  }

  /// How [photo] sits in its tiles: [whole] until the user frames it.
  Framing framing(File photo) => _frames[_name(photo)] ?? whole;

  /// Keeps [to] as [photo]'s framing; the photo itself stays as it is.
  void frame(File photo, Framing to) {
    if (to == whole) {
      _frames.remove(_name(photo));
    } else {
      _frames[_name(photo)] = clampFraming(to);
    }
    _save();
    notifyListeners();
  }

  /// The two points set on [photo] to align it in the timelapse, or null
  /// when it shows as it is.
  Anchors? anchors(File photo) => _anchors[_name(photo)];

  /// Whether the user set [photo]'s points.
  bool setByHand(File photo) =>
      _anchors.containsKey(_name(photo)) && !_found.contains(_name(photo));

  /// Whether the app has looked for [photo]'s points, found or not.
  bool passed(File photo) => _passed.contains(_name(photo));

  /// Keeps [to] as [photo]'s points, set by hand unless they are the ones it
  /// has, or with null leaves it unaligned; the photo itself stays as it is.
  void anchor(File photo, Anchors? to) {
    if (to != null && to == anchors(photo)) return;
    _found.remove(_name(photo));
    if (to == null) {
      _anchors.remove(_name(photo));
    } else {
      _anchors[_name(photo)] = to;
    }
    _save();
  }

  /// The part [group]'s photos align by without a question, from its name;
  /// null for a name of the user's own.
  Fixed? fixedIn(int? group) =>
      switch (_groups.where((g) => g.id == group).firstOrNull) {
        final g? => Fixed.named(g.name),
        null => null,
      };

  /// [group]'s photos whose points the user set without the app having looked
  /// there first, so they can mark other places than the app's do.
  List<File> ownPoints(int? group) => [
    for (final s in of(group))
      if (setByHand(s.file) && !passed(s.file) && !missing(s.file)) s.file,
  ];

  /// A photo of [group] whose points the app found, or null.
  File? found(int? group) =>
      of(group)
          .map((s) => s.file)
          .where((f) => _found.contains(_name(f)) && !missing(f))
          .firstOrNull;

  /// [group]'s photos to look for points on, newest first.
  List<Meal> toPlace(int? group) => [
    if (_settled && fixedIn(group) != null)
      for (final s in of(group).reversed)
        if (!passed(s.file) && anchors(s.file) == null && !missing(s.file)) s,
  ];

  /// Keeps [to] as the points found on [photo], or with null that none were;
  /// points it has stay.
  void placeFound(File photo, Anchors? to) {
    _passed.add(_name(photo));
    if (to != null && anchors(photo) == null) {
      _anchors[_name(photo)] = to;
      _found.add(_name(photo));
    }
    _save();
  }

  /// Forgets what the app found on the photos [names], so it looks again, and
  /// returns it; points set by hand stay.
  Map<String, Anchors> _dropFound(Iterable<String> names) {
    final dropped = <String, Anchors>{};
    for (final n in names) {
      _passed.remove(n);
      if (!_found.remove(n)) continue;
      if (_anchors.remove(n) case final a?) dropped[n] = a;
    }
    return dropped;
  }

  /// Gives the photos [names] that did not move after all what [_dropFound]
  /// took from them.
  void _giveBack(Map<String, Anchors> dropped, Set<String> names) {
    for (final MapEntry(:key, :value) in dropped.entries) {
      if (!names.contains(key) || _anchors.containsKey(key)) continue;
      _anchors[key] = value;
      _found.add(key);
      _passed.add(key);
    }
  }

  /// The photo of [shots] the others align to: the one made the reference
  /// with points, else the first with points.
  File? reference(List<Meal> shots) {
    final placed = [
      for (final s in shots)
        if (_anchors.containsKey(_name(s.file))) s.file,
    ];
    return placed.where((f) => _references.contains(_name(f))).firstOrNull ??
        placed.firstOrNull;
  }

  /// Makes [photo] the one the rest of [shots] align to.
  void makeReference(List<Meal> shots, File photo) {
    for (final s in shots) {
      _references.remove(_name(s.file));
    }
    _references.add(_name(photo));
    _save();
  }

  /// What [group]'s tile shows: its chosen thumbnail, else its newest
  /// photo, passing over links whose photo is gone.
  File? thumbnail(int group) => switch (chosen(group)) {
    final f? when !missing(f) => f,
    _ => newest(of(group)),
  };

  /// The newest of [shots] with something to show.
  File? newest(List<Meal> shots) =>
      shots.reversed.map((s) => s.file).where((f) => !missing(f)).firstOrNull;

  /// Whether [photo] is a link to a photo in the phone's gallery.
  bool linked(File photo) =>
      photos.shelf is LinkedShelf &&
      (photos.shelf as LinkedShelf).linked(photo);

  /// Whether [photo] is a link with nothing to show.
  bool missing(File photo) =>
      photos.shelf is LinkedShelf &&
      (photos.shelf as LinkedShelf).missing(photo);

  /// Whether [photo] is a link whose original is gone from the phone.
  bool gone(File photo) =>
      photos.shelf is LinkedShelf && (photos.shelf as LinkedShelf).gone(photo);

  /// Makes [photo], any photo at all, [group]'s thumbnail in its folder,
  /// after deleting the one chosen before; one picked at [uri] is kept as
  /// [pick] keeps it.
  Future<void> choose(int group, File photo, Stamp at, {String? uri}) async {
    if (!await clear(group)) throw StateError('The old thumbnail stayed');
    final tmp = photos.shelf.scratch('$group-$thumbnailName');
    try {
      await photos.writer.write(photo, tmp, at);
      if ((photos.shelf, uri) case (final LinkedShelf shelf, final uri?)) {
        await shelf.keep(tmp, thumbnailName, _folder(group), uri, at);
      } else {
        await photos.shelf.put(tmp, thumbnailName, _folder(group), at);
      }
      if (photo.existsSync()) photo.deleteSync();
    } finally {
      if (tmp.existsSync()) tmp.deleteSync();
      await photos.load();
    }
  }

  /// Deletes [group]'s chosen thumbnail, so its newest photo shows; true
  /// when there is none left.
  Future<bool> clear(int group) async {
    final old = chosen(group);
    if (old == null) return true;
    try {
      return await photos.shelf.remove([old]);
    } on Object {
      return false;
    } finally {
      await photos.load();
    }
  }

  /// Saves [photo] at [at] into [group], or with null ungrouped.
  Future<void> add(int? group, File photo, Stamp at) =>
      photos.add([photo], at, _folder(group));

  /// Keeps the photo picked at [uri], read into [photo], at [at] in
  /// [group]: a link to it, or a copy in the app, as [LinkedShelf.keep]
  /// decides; on a shelf without links, saved as [add] saves it.
  Future<void> pick(int? group, File photo, String uri, Stamp at) async {
    final shelf = photos.shelf;
    if (shelf is! LinkedShelf) return add(group, photo, at);
    await photos.claim(at, (t) async {
      final name = FoodLog.name(t);
      final tmp = shelf.scratch(name);
      try {
        await photos.writer.write(photo, tmp, t);
        await shelf.keep(tmp, name, _folder(group), uri, t);
        if (photo.existsSync()) photo.deleteSync();
      } finally {
        if (tmp.existsSync()) tmp.deleteSync();
        await photos.load();
      }
    });
  }

  /// A new group named [name], last in the order.
  PhotoGroup create(String name) {
    final g = (id: _next, name: name.trim());
    _groups.add(g);
    _save();
    return g;
  }

  /// Renames [id] and moves its photos and thumbnail into the new name's
  /// folder; false, with the old name kept, when they could not all move or
  /// another group has the folder.
  Future<bool> rename(int id, String name) async {
    if (groupNameTaken(_groups, id, name)) return false;
    if (!await _known) return false;
    final to = folderName(name);
    if (_folder(id) != to && _unseen(id)) return false;
    final moving = [
      for (final s in of(id))
        if (_folderOf(s) != to) ...s.photos,
      if (chosen(id) case final t? when _folder(id) != to) t,
    ];
    final part = Fixed.named(name);
    final again = part != null && part != fixedIn(id)
        ? {for (final s in of(id)) _name(s.file)}
        : <String>{};
    final dropped = _dropFound(again);
    if (again.isNotEmpty) _save();
    _renaming = true;
    var moved = false;
    try {
      moved = moving.isEmpty || await photos.shelf.move(moving, to);
    } on Object {
      moved = false;
    } finally {
      if (moving.isNotEmpty) await photos.load();
      _renaming = false;
    }
    if (moved) {
      final i = _groups.indexWhere((g) => g.id == id);
      _groups[i] = (id: id, name: name.trim());
      _dropFound(again);
      _save();
    } else if (dropped.isNotEmpty) {
      _giveBack(dropped, {for (final s in of(id)) _name(s.file)});
      _save();
    }
    sync();
    return moved;
  }

  void move(int from, int to) {
    _groups.insert(to, _groups.removeAt(from));
    _save();
  }

  /// Moves [shots] into [group], or with null out of every group; one new to
  /// it loses points the app found, not those set by hand.
  Future<bool> moveTo(List<Meal> shots, int? group) async {
    final to = _folder(group);
    final before = {for (final s in of(group)) _name(s.file)};
    final moving = [
      for (final s in shots)
        if (_folderOf(s) != to) s,
    ];
    final fresh = {
      for (final s in shots)
        for (final f in s.photos)
          if (!before.contains(_name(f))) _name(f),
    };
    final dropped = _dropFound(fresh);
    if (fresh.isNotEmpty) _save();
    final moved = moving.isEmpty || await photos.move(moving, to);
    final there = {
      for (final s in photos.shelf.items)
        if (_key(s.folder) == _key(to)) _name(s.file),
    };
    for (final f in [for (final s in shots) ...s.photos]) {
      if (!there.contains(_name(f))) continue;
      _of.remove(_name(f));
    }
    _dropFound(fresh.where(there.contains));
    _giveBack(dropped, fresh.difference(there));
    _save();
    return moved;
  }

  /// Deletes [shots], and with them their framings and groups.
  Future<bool> remove(List<Meal> shots) async {
    final gone = await photos.deleteAll(shots);
    if (gone) _forget(shots);
    return gone;
  }

  /// Deletes [id] with its photos and thumbnail; one whose photos could not
  /// all be deleted stays. Photos in a folder another group shares, as two
  /// names could before [groupNameTaken] compared folders, stay with it.
  Future<bool> delete(int id) async {
    if (!await _known || _unseen(id)) return false;
    final shared = groupNameTaken(_groups, id, _group(id).name);
    final shots = [
      for (final s in of(id))
        if (!shared || _folderOf(s).isEmpty) s,
    ];
    final cover = shared ? null : chosen(id);
    if (!await photos.deleteAll(shots, also: cover)) return false;
    _groups.removeWhere((g) => g.id == id);
    _forget(shots);
    return true;
  }

  void _forget(List<Meal> shots) {
    for (final f in [for (final s in shots) ...s.photos]) {
      _frames.remove(_name(f));
      _of.remove(_name(f));
      _anchors.remove(_name(f));
      _references.remove(_name(f));
      _found.remove(_name(f));
      _passed.remove(_name(f));
    }
    _save();
  }

  void _save() {
    final grouped = {
      for (final s in photos.shelf.items)
        if (s.folder.isNotEmpty) _name(s.file),
    };
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'version': version,
          'categories': [
            for (final g in _groups) {'id': g.id, 'name': g.name},
          ],
          'photos': {
            for (final MapEntry(:key, :value) in _of.entries)
              if (!grouped.contains(key)) key: value,
          },
          'frames': {
            for (final MapEntry(:key, :value) in _frames.entries)
              key: [value.x, value.y, value.zoom],
          },
          'anchors': {
            for (final MapEntry(:key, value: (a, b)) in _anchors.entries)
              key: [a.dx, a.dy, b.dx, b.dy],
          },
          'references': [..._references],
          'found': [..._found],
          'passed': [..._passed],
          'settled': _settled,
        }),
        flush: true,
      );
    tmp.renameSync(file.path);
  }
}

/// The progress photos of [album], each named for its time (as meal photos
/// are) in the phone's gallery, never in the log or a sync. It opens on the
/// groups: the user's, then the photos in no group, then the ones offered
/// ([Fixed]) that the user does not have yet. A group opens the player: its
/// photo large, its weeks as a strip of film under it, and Compare, the
/// shutter and Play in the bottom row. A photo is only ever added inside a
/// group; one in no group moves into one. The shutter opens [lens] in the
/// same frame with the last photo of the group over it as a guide, or asks
/// between the system camera and the library where there is no [lens]; a
/// photo it took plays the timelapse once. Edit holds the rest: the open
/// photo's frame, group and delete, the group's cover and name, and every
/// photo in a grid to select from. With a [gallery], an empty album says how
/// to show photos an earlier install saved.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.album,
    required this.source,
    required this.now,
    required this.onBack,
    this.gallery,
    this.saveVideo,
    this.makeVideo,
    this.send,
    this.lens,
    this.findLandmarks,
    this.takenAt = picker.takenAt,
  });

  final PhotoAlbum album;
  final picker.PhotoSource source;
  final Stamp Function() now;
  final VoidCallback onBack;
  final Gallery? gallery;

  /// Null where the phone has no gallery to save to.
  final Future<void> Function(TimelapseVideo video)? saveVideo;

  /// Makes a timelapse to [send]; null where the phone cannot.
  final Future<File> Function(TimelapseVideo video)? makeVideo;

  /// Hands a file to another app; null hides Share.
  final Future<void> Function(File file, {bool made})? send;
  final Lens? lens;

  /// Null where the phone cannot place the timelapse's points itself.
  final FindLandmarks? findLandmarks;
  final Future<Stamp?> Function(File photo) takenAt;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

/// What the photos in no group are listed as.
const _noGroup = 'No group';

/// The pages over the photo: the groups, and every photo in a grid.
enum _Page { photos, groups }

class _ProgressScreenState extends State<ProgressScreen>
    with SingleTickerProviderStateMixin {
  PhotoAlbum get _album => widget.album;
  int? _group;
  late List<Meal> _shots = _list();
  var _adding = false;
  var _editing = false;
  var _thumbing = false;
  ({int? id, String name, List<Meal>? shots})? _naming;
  int? _viewing;
  Framing? _framing;

  /// Whether Frame was opened from the page, not from the open photo.
  var _frameOnly = false;
  List<Meal>? _selected;
  List<Meal>? _moving;
  _Page? _page = _Page.groups;
  var _menu = false;
  var _access = false;
  var _comparing = false;
  var _shooting = false;
  var _forThumbnail = false;
  var _aligning = false;

  /// The photo on the page; null for the latest.
  Meal? _on;

  late final Ticker _ticker = createTicker(_tick);

  /// The photo the timelapse is at, and when it came on; null until it shows.
  var _step = 0;
  Duration? _since;

  /// The timelapse's photos asked to decode, and whether each has.
  final _decoded = <TileImage, bool>{};

  /// The photo's frame in physical pixels.
  var _box = Size.zero;
  var _speed = 1;

  /// Whether the shared video crossfades; the page always cuts.
  var _fade = false;

  /// Whether the timelapse began by itself, so any touch stops it.
  var _auto = false;

  var _sharing = false;

  /// Counts the times Share was opened, so work asked for in one opening
  /// never sends from, or closes, a later one.
  var _opened = 0;
  var _kind = Shared.timelapse;
  var _busy = false;
  String? _shareNote;
  String? _note;
  var _noteBad = false;
  List<Meal>? _deleted;

  /// The photos Photos was asked to delete, until it has.
  List<Meal>? _going;

  /// What the open photo, Compare, Align or the timelapse started with. It pages through these
  /// alone, so photos that arrive meanwhile never move it to another one.
  List<Meal>? _kept;
  Timer? _undoTimer;
  Timer? _twice;
  var _pages = PageController();

  @override
  void initState() {
    super.initState();
    _album.sync();
    _album.photos.addListener(_changed);
    _load();
    _readSizes();
  }

  Future<void> _load() async {
    await _album.load();
    if (mounted) _changed();
  }

  Future<void> _readSizes() async {
    final film = _film;
    if (!film.any((s) => knownSize(s.file) == null)) return;
    await readSizes(film);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _album.photos.removeListener(_changed);
    _ticker.dispose();
    _twice?.cancel();
    _forget();
    _pages.dispose();
    super.dispose();
  }

  void _changed() {
    _album.sync();
    if (_group != null && _groupName == null) _toGroups();
    final open = _open == null ? null : _now(_open!);
    setState(() {
      _kept = _kept?.map(_now).toList();
      _going = _going?.map(_now).toList();
      _deleted = _deleted?.map(_now).toList();
      _on = _on == null ? null : _now(_on!);
      _moving = _moving?.map(_now).toList();
      _selected = _selected?.map(_now).toList();
      _shots = _list();
      if (open != null) _show(open, next: _going?.contains(open) ?? false);
      if (_film.length < 2) {
        if (_comparing) _leave();
        _halt();
      }
      if (_group == null && _shots.isEmpty && _deleted == null) _toGroups();
    });
    _readSizes();
    _alignNew();
  }

  bool _unaligned(Meal shot) =>
      _album.fixedIn(_group) != null &&
      (_album.passed(shot.file) || _unread.contains(shot.file.path)) &&
      _album.anchors(shot.file) == null;

  /// Photos the search failed on, to be looked at again when their group
  /// opens next.
  final _unread = <String>{};

  Future<void>? _finding;

  /// The search on the one photo [_finding] is at.
  Future<void>? _looking;

  /// Places the points on the open group's photos that have none, one after
  /// another, while Align is not open.
  Future<void> _alignNew() =>
      _finding ??= _findPoints().whenComplete(() => _finding = null);

  Future<void> _findPoints() async {
    final find = widget.findLandmarks;
    if (find == null) return;
    final parts = <(int?, Fixed), Fixed?>{};
    final tried = <String>{};
    while (mounted && !_aligning) {
      final group = _group;
      final shot = _album
          .toPlace(group)
          .where((s) => !tried.contains(s.file.path))
          .where((s) => !_unread.contains(s.file.path))
          .firstOrNull;
      if (shot == null) return;
      tried.add(shot.file.path);
      await (_looking = _still(() async {
        final file = _now(shot).file;
        final named = _album.fixedIn(group);
        if (named == null) return;
        final Anchors? points;
        try {
          if (!parts.containsKey((group, named))) {
            parts[(group, named)] = await _partIn(group, named, find);
          }
          final part = parts[(group, named)];
          points = part == null
              ? null
              : anchorsFor(part, await find(file, face: part == Fixed.face));
        } on Object catch (e) {
          debugPrint('Landmarks not read: $e');
          tried.remove(shot.file.path);
          if (mounted) setState(() => _unread.add(file.path));
          return;
        }
        final size = points == null
            ? null
            : await photoSize(file).then<Size?>((s) => s, onError: (_) => null);
        if (!mounted || _aligning || _album.fixedIn(group) != named) return;
        if (!_album.toPlace(group).any((s) => s.file.path == file.path)) return;
        final inside =
            size != null &&
            inFrame(size, points!.$1) &&
            inFrame(size, points.$2);
        _album.placeFound(file, inside ? points : null);
        setState(() {});
      }));
    }
  }

  /// The part to align [group]'s photos by: the one the app found there, else
  /// [named]; null when points the user set there mark other places, which a
  /// photo aligned by [named] would jump against.
  Future<Fixed?> _partIn(int? group, Fixed named, FindLandmarks find) async {
    if (_album.found(group) case final f?) {
      return partOf(f, _album.anchors(f)!, named, find);
    }
    for (final f in _album.ownPoints(group)) {
      final same = await marks(named, f, _album.anchors(f)!, find);
      if (same != null) return same ? named : null;
    }
    return named;
  }

  void _toGroups() {
    _halt();
    _group = null;
    _page = _Page.groups;
    _shots = _list();
  }

  Meal? get _open => switch (_viewing) {
    final v? => _shots[v],
    null => null,
  };

  /// Shows [shot] wherever it now is in [_shots]. When it is gone, closes the
  /// page, or with [next] shows the photo that took its place.
  void _show(Meal shot, {bool next = false}) {
    final at = _shots.indexOf(shot);
    if (at < 0) {
      _framing = null;
      _frameOnly = false;
    }
    if (at < 0 && (!next || _shots.isEmpty)) return _leave();
    final to = at < 0 ? _viewing!.clamp(0, _shots.length - 1) : at;
    if (to == _viewing) return;
    _pages.dispose();
    _pages = PageController(initialPage: to);
    _viewing = to;
  }

  /// Closes the open photo, Compare or Align and takes in what arrived meanwhile.
  void _leave() {
    _viewing = null;
    _comparing = false;
    _aligning = false;
    _kept = null;
    _shots = _list();
  }

  /// [shot] at the path it has now, after a move into Photos.
  Meal _now(Meal shot) => switch (_album.library) {
    final l? => Meal(l.current(shot.file), shot.at),
    null => shot,
  };

  List<Meal> _list() {
    final all = [
      for (final s in _album.of(_group).reversed)
        if (!(_deleted?.contains(s) ?? false)) s,
    ];
    final kept = _kept;
    if (kept == null) return all;
    // AlignEditor counts by position, so nothing leaves its list.
    if (_aligning) return kept;
    final there = all.toSet();
    return [
      for (final s in kept)
        if (there.contains(s)) s,
    ];
  }

  String? get _groupName => switch (_group) {
    final id? => _album.groups.where((g) => g.id == id).firstOrNull?.name,
    null => null,
  };

  void _openGroup(int? id) => setState(() {
    _group = id;
    _ticker.stop();
    _kept = null;
    _shots = _list();
    _on = null;
    _page = null;
    _selected = null;
    _note = null;
    _unread.clear();
    _readSizes();
    _alignNew();
  });

  Future<void> _saveName(({int? id, String name, List<Meal>? shots}) n) async {
    setState(() => _naming = null);
    if (n.id case final id?) {
      await _forget();
      final done = await _album.rename(id, n.name);
      if (!mounted) return;
      _say(
        done ? null : 'Group not renamed: its photos could not move.',
        bad: true,
      );
    } else {
      if (n.shots case final shots?) {
        return _moveTo(shots, (id: null, name: n.name));
      }
      final made = _album.create(n.name);
      if (!_editing) return _openGroup(made.id);
    }
    if (mounted) _changed();
  }

  Future<void> _deleteGroup(int id) async {
    _forget();
    final done = await _album.delete(id);
    if (!mounted) return;
    _say(done ? null : 'Group not deleted: its photos are still there.');
    _changed();
  }

  void _say(String? note, {bool bad = false}) => setState(() {
    _note = note;
    _noteBad = bad;
  });

  /// The shot or the photos picked, each with the URI it was picked from;
  /// with a gallery, through the system Photo Picker.
  Future<List<({File file, String? uri})>?> _take(bool camera) async {
    try {
      if (camera) {
        return [
          if (await widget.source.camera() case final f?) (file: f, uri: null),
        ];
      }
      final g = widget.gallery;
      if (g == null) {
        return [
          for (final f in await widget.source.gallery()) (file: f, uri: null),
        ];
      }
      final picked = <({File file, String? uri})>[];
      var failed = 0;
      for (final (i, uri) in (await g.pick()).indexed) {
        final f = _album.photos.shelf.scratch('picked-$i.jpg');
        if (f.existsSync()) f.deleteSync();
        if (!await g.open(uri)) continue;
        try {
          await g.copy(uri, f);
        } on Object {
          failed++;
          continue;
        }
        picked.add((file: f, uri: uri));
      }
      if (failed > 0 && mounted) {
        _say(
          failed == 1 ? 'Photo not added.' : '$failed photos not added.',
          bad: true,
        );
      }
      return picked;
    } on Object {
      if (mounted) {
        _say(camera ? 'No camera app found.' : 'Photo not added.', bad: true);
      }
      return null;
    }
  }

  /// Shows the camera when [camera]. The library opens over the page it was
  /// asked for on, the camera too, which stays when nothing is picked.
  void _openFor(bool camera, {required bool thumbnail}) {
    setState(() {
      _halt();
      _adding = false;
      _thumbing = false;
      if (camera) _shooting = widget.lens != null;
      _forThumbnail = thumbnail;
    });
    _say(null);
  }

  void _closeCamera(List<Object>? picked) {
    if (!mounted || (picked?.isEmpty ?? false) && _note == null) return;
    setState(() => _shooting = false);
  }

  Future<void> _add(bool camera) async {
    final group = _group;
    _openFor(camera, thumbnail: false);
    if (camera && _shooting) return;
    final picked = await _take(camera);
    _closeCamera(picked);
    if (picked == null) return;
    final now = widget.now();
    try {
      for (final (:file, :uri) in picked) {
        final taken = camera ? null : await widget.takenAt(file);
        final at = taken == null || taken.isAfter(now) ? now : taken;
        await (uri == null
            ? _album.add(group, file, at)
            : _album.pick(group, file, uri, at));
      }
    } on Object {
      if (mounted) _say('Photo not saved.', bad: true);
    }
    _on = null;
    if (mounted) _changed();
  }

  Future<void> _thumbnail(bool camera) async {
    final group = _group!;
    _openFor(camera, thumbnail: true);
    if (camera && _shooting) return;
    final picked = await _take(camera);
    _closeCamera(picked);
    if (picked case [final f, ...final rest]) {
      for (final r in rest) {
        if (r.file.existsSync()) r.file.deleteSync();
      }
      await _choose(group, f.file, f.uri);
    }
  }

  Future<void> _choose(int group, File photo, [String? uri]) async {
    try {
      await _album.choose(group, photo, widget.now(), uri: uri);
    } on Object {
      if (mounted) _say('Cover not saved.', bad: true);
    }
  }

  Future<void> _useNewest() async {
    setState(() => _thumbing = false);
    if (!await _album.clear(_group!) && mounted) {
      _say('Cover not changed.', bad: true);
    }
  }

  Future<void> _shot(File shot) async {
    final thumbnail = _forThumbnail;
    final group = _group;
    setState(() {
      _shooting = false;
      _forThumbnail = false;
    });
    if (thumbnail) return _choose(_group!, shot);
    var saved = true;
    try {
      await _album.add(group, shot, widget.now());
    } on Object {
      saved = false;
      if (mounted) _say('Photo not saved.', bad: true);
    }
    if (!mounted) return;
    if (_group == group) _on = null;
    _changed();
    if (!saved || _group != group) return;
    final at = _shots.firstOrNull?.at;
    bool waits() => switch (_album.toPlace(group).firstOrNull) {
      final s? => s.at == at && !_unread.contains(s.file.path),
      null => false,
    };
    while (mounted && _group == group && _finding != null && waits()) {
      await _looking;
    }
    if (!mounted || _film.length < 2 || !Motion.on(context)) return;
    await readSizes(_film);
    if (!mounted || _group != group || _covered || _menu || _sharing) return;
    _play(auto: true);
  }

  /// Moves [shots] into the group [to] names, made first when it has no id.
  Future<void> _moveTo(List<Meal> shots, ({int? id, String name}) to) async {
    setState(() {
      _moving = null;
      _selected = null;
    });
    final group = to.id ?? _album.create(to.name).id;
    final done = await _album.moveTo(shots, group);
    if (!mounted) return;
    final note = shots.length == 1 ? 'Photo not moved.' : 'Photos not moved.';
    _say(done ? null : note, bad: true);
    _changed();
  }

  /// Holds [shots] back for Undo, or asks iOS's question. A second tap of a
  /// double tap does nothing: it would delete for good what the first one
  /// holds back.
  void _delete(List<Meal> shots) {
    final going = {...?_deleted, ...?_going};
    if ((_twice?.isActive ?? false) || shots.map(_now).any(going.contains)) {
      return;
    }
    _twice = Timer(const Duration(milliseconds: 500), () {});
    _forget();
    final asks = [
      if (_album.library case final l?)
        for (final s in shots)
          if (s.photos.any(l.holds)) s,
    ];
    asks.isEmpty ? _hold(shots) : unawaited(_ask(asks, shots));
  }

  void _hold(List<Meal> shots) {
    _forget();
    _undoTimer = Timer(const Duration(seconds: 8), _forget);
    setState(() {
      _deleted = shots;
      _selected = null;
      final open = _open;
      _shots = _list();
      if (open != null) _show(open, next: true);
    });
  }

  /// Deletes [asks] once the user agrees to iOS's question, and only then the
  /// rest of [shots], which Undo can bring back.
  Future<void> _ask(List<Meal> asks, List<Meal> shots) async {
    setState(() {
      _selected = null;
      _going = asks;
    });
    final gone = await _album.remove(asks);
    _going = null;
    final rest = [
      for (final s in shots)
        if (!asks.contains(s)) _now(s),
    ];
    if (!gone || rest.isEmpty) return;
    if (mounted) return _hold(rest);
    await _album.remove(rest);
  }

  void _undo() {
    _undoTimer?.cancel();
    final back = _deleted?.first;
    if (back == null) return;
    setState(() {
      final open = _open;
      _deleted = null;
      _shots = _list();
      if (open != null) _show(_shots.contains(back) ? back : open);
    });
  }

  /// Deletes the photo the undo bar holds back.
  Future<void> _forget() async {
    _undoTimer?.cancel();
    final shots = _deleted;
    if (shots == null) return;
    _deleted = null;
    _kept?.removeWhere(shots.contains);
    await _album.remove(shots);
  }

  void _view(Meal shot) {
    if (!_shots.contains(_now(shot))) return;
    _say(null);
    setState(() {
      _kept = [..._shots];
      _show(_now(shot));
    });
  }

  Duration get _slot =>
      timelapseSlot(timelapseSpeeds[_speed].$2, math.max(1, _film.length));

  /// How many photos decode ahead of the one that shows.
  static const _ahead = 4;

  /// Whether photo [i] of the timelapse can show at once; asks for it when
  /// not. One that cannot be read holds nothing up.
  bool _ready(int i) {
    final photo = _film[i].file;
    final image = linedImage(
      photo,
      lineUp(_album, _film, photo),
      _box,
      passing: true,
    );
    return _decoded.putIfAbsent(image, () {
      precacheImage(
        image,
        context,
        onError: (_, _) {},
      ).whenComplete(() => _decoded[image] = true);
      return false;
    });
  }

  void _readyAhead() {
    for (var i = _step; i < _film.length && i <= _step + _ahead; i++) {
      _ready(i);
    }
  }

  /// Holds each photo for [_slot] from when it shows, then cuts to the next,
  /// once that has decoded.
  void _tick(Duration t) {
    final last = _film.length - 1;
    final since = _since;
    if (since == null) {
      _readyAhead();
      if (_ready(_step)) _since = t;
    } else if (t - since < _slot) {
      return;
    } else if (_step >= last) {
      setState(_halt);
    } else if (_ready(_step + 1)) {
      setState(() {
        _step++;
        _since = since + _slot;
      });
      _readyAhead();
    } else {
      _since = t - _slot;
    }
  }

  /// Plays the photos once, oldest first, and stops on the latest.
  void _play({bool auto = false}) => setState(() {
    _note = null;
    _auto = auto;
    _halt();
    _step = 0;
    _since = null;
    _decoded.clear();
    _kept = [..._shots];
    _ticker.start();
  });

  /// Ends the timelapse on [on], or on the latest photo.
  void _halt([Meal? on]) {
    if (!_ticker.isActive) return;
    _ticker.stop();
    _on = on;
    _leave();
  }

  /// Stops on the photo showing.
  void _stop() => setState(() => _halt(_film.elementAtOrNull(_step)));

  void _compare() => setState(() {
    _halt();
    _kept = [..._shots];
    _comparing = true;
  });

  void _pickSpeed(int i) => setState(() => _speed = i);

  /// The photo Align opens on: the one showing when it is not aligned, else
  /// the first.
  var _alignFrom = 0;

  void _align() => setState(() {
    final film = _film;
    final shown = film.isEmpty ? 0 : _at(film);
    _alignFrom = film.isNotEmpty && _unaligned(film[shown]) ? shown : 0;
    _halt();
    _kept = film.reversed.toList();
    _aligning = true;
    _shots = _list();
  });

  String _dateOf(Meal s) => Fmt.shortDate(s.at.date, widget.now().date);

  /// Runs [run] while no photo changes its path.
  Future<void> _still(Future<void> Function() run) => switch (_album.library) {
    final l? => l.still(() async {
      await WidgetsBinding.instance.endOfFrame;
      await run();
    }),
    null => run(),
  };

  Future<void> _withVideo(Future<void> Function(TimelapseVideo video) use) =>
      _still(() async {
        final film = _film;
        await readSizes(film);
        await use((
          photos: [for (final s in film) s.file],
          dates: [for (final s in film) _dateOf(s)],
          slot: _slot,
          fade: _fade,
          aligns: [for (final s in film) lineUp(_album, film, s.file)],
        ));
      });

  /// Runs [work] from the share sheet, then closes it and says [done]; on a
  /// failure the sheet stays and says [failed].
  Future<void> _share(
    Future<void> Function() work,
    String failed, [
    String? done,
  ]) async {
    if (_busy) return;
    final opened = _opened;
    setState(() {
      _busy = true;
      _shareNote = null;
    });
    String? bad;
    try {
      await work();
    } on Object catch (e) {
      bad = e is PlatformException && e.code == 'not_allowed'
          ? "$failed Allow Photos in the phone's settings."
          : failed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _shareNote = bad;
      if (bad == null && opened == _opened) _sharing = false;
    });
    if (bad == null) _say(done);
  }

  Future<void> _send(Shared kind, Meal shot) async {
    final opened = _opened;
    // The sheet closed while the file was being made is a cancel.
    Future<void> send(File file) async =>
        mounted && _sharing && opened == _opened
        ? await widget.send!(file, made: true)
        : file.deleteSync();
    final make = widget.makeVideo;
    switch (kind) {
      case Shared.timelapse:
        await _withVideo((v) async => send(await make!(v)));
      case Shared.firstAndLast:
        await _still(() async => send(await firstAndLast(_album, _film)));
      case Shared.photo:
        await _still(() async {
          final photo = _now(shot).file;
          final name = photo.uri.pathSegments.last;
          final copy = await photo.copy('${Directory.systemTemp.path}/$name');
          await send(copy);
        });
    }
  }

  void _select(Meal shot) => setState(() {
    final selected = _selected ?? [];
    final left = [
      for (final s in selected)
        if (s != shot) s,
    ];
    _selected = left.length < selected.length
        ? (left.isEmpty ? null : left)
        : [...selected, shot];
  });

  bool get _covered =>
      _page != null || _viewing != null || _comparing || _shooting || _aligning;

  /// The page's photos, oldest first; a link with nothing to show is only in
  /// the grid.
  List<Meal> get _film => [
    for (final s in _shots.reversed)
      if (_aligning || !_album.missing(s.file)) s,
  ];

  void _unframe() {
    _framing = null;
    if (_frameOnly) _leave();
    _frameOnly = false;
  }

  void _back() => setState(() {
    if (_framing != null) {
      _unframe();
    } else if (_shooting) {
      _shooting = false;
      _forThumbnail = false;
    } else if (_aligning) {
      _leave();
      _alignNew();
    } else if (_comparing) {
      _leave();
    } else if (_viewing != null) {
      _on = _album.missing(_open!.file) ? _on : _open;
      _leave();
      _note = null;
    } else if (_editing) {
      _editing = false;
    } else if (_selected != null) {
      _selected = null;
    } else if (_page == _Page.photos) {
      _page = null;
    } else {
      _note = null;
      _toGroups();
    }
  });

  bool _allLinked(List<Meal> shots) =>
      shots.every((s) => _album.linked(s.file));

  Widget _undoBar({required bool viewer}) => UndoBar(
    switch (_deleted) {
      final d? when viewer == (_viewing != null) =>
        '${d.length == 1 ? 'Photo' : '${d.length} photos'} '
            '${_allLinked(d) ? 'removed' : 'deleted'}',
      _ => null,
    },
    _undo,
    onDismiss: _forget,
  );

  @override
  Widget build(BuildContext context) {
    final today = widget.now().date;
    final name = _groupName;
    final film = _film;
    final at = film.isEmpty ? null : _at(film);
    final frames = filmFrames([for (final s in film) s.at.date], today);
    return PopScope(
      canPop:
          _page == _Page.groups &&
          !_editing &&
          !_adding &&
          !_thumbing &&
          !_menu &&
          !_sharing &&
          !_access &&
          _moving == null &&
          _naming == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_adding) return setState(() => _adding = false);
        if (_menu) return setState(() => _menu = false);
        if (_sharing) return setState(() => _sharing = false);
        if (_access) return setState(() => _access = false);
        if (_moving != null) return setState(() => _moving = null);
        if (_thumbing) return setState(() => _thumbing = false);
        if (_naming != null) return setState(() => _naming = null);
        _back();
      },
      child: Stack(
        children: [
          if (_page != _Page.groups)
            Positioned.fill(
              child: ExcludeSemantics(
                excluding: _covered,
                child: _player(context, film, at, frames),
              ),
            ),
          if (_ticker.isActive && _auto)
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => _stop(),
              ),
            ),
          if (_page == _Page.photos)
            Positioned.fill(
              child: ExcludeSemantics(
                excluding: _viewing != null,
                child: _grid(context, today),
              ),
            ),
          if (_page == _Page.groups)
            Positioned.fill(child: _groupsPage(context)),
          if (_viewing case final v?) ...[
            Positioned.fill(child: _viewer(context, v, today)),
            if (_framing case final f?)
              Positioned.fill(child: _frame(context, _shots[v], f)),
          ],
          if (_comparing)
            Positioned.fill(
              child: CompareView(
                key: ValueKey(film.length),
                album: _album,
                shots: film,
                frames: frames,
                dateOf: _dateOf,
                onBack: _back,
              ),
            ),
          if (_aligning)
            Positioned.fill(
              child: AlignEditor(
                album: _album,
                shots: film,
                start: _alignFrom,
                dateOf: _dateOf,
                onClose: _back,
                automatic:
                    widget.findLandmarks != null &&
                    _album.fixedIn(_group) != null,
              ),
            ),
          if (_shooting)
            if (widget.lens case final lens?)
              Positioned.fill(
                child: CameraView(
                  lens: lens,
                  ghost: _forThumbnail ? null : film.lastOrNull?.file,
                  title: _forThumbnail ? 'Cover photo' : name ?? 'Add photo',
                  strip: _forThumbnail || film.isEmpty
                      ? null
                      : FilmStrip(
                          shots: film,
                          frames: frames.last == null
                              ? frames
                              : [...frames, null],
                          at: null,
                          dateOf: _dateOf,
                        ),
                  onShot: _shot,
                  onLibrary: () =>
                      _forThumbnail ? _thumbnail(false) : _add(false),
                  onBack: _back,
                ),
              ),
          Positioned.fill(
            child: Sheet(
              visible: _menu,
              onDismiss: () => setState(() => _menu = false),
              children: [if (_menu) ..._edits(at == null ? null : film[at])],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _sharing,
              onDismiss: () => setState(() => _sharing = false),
              children: [
                const SheetTitle('Share'),
                if (at != null) _shareChoices(film, film[at]),
              ],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _access,
              onDismiss: () => setState(() => _access = false),
              children: [?_accessNote(onSurface: true)],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _adding,
              onDismiss: () => setState(() => _adding = false),
              children: [
                SheetTitle(name == null ? 'Add photo' : 'Add to $name'),
                PillWithRound(
                  PillButton(
                    'Take photo',
                    () => _add(true),
                    primary: true,
                    glyph: Glyph.camera,
                  ),
                  glyph: Glyph.image,
                  label: 'Choose photo',
                  onTap: () => _add(false),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _thumbing,
              onDismiss: () => setState(() => _thumbing = false),
              children: [
                if ((_group, name) case (final g?, _?)) ...[
                  const SheetTitle('Cover photo'),
                  PillWithRound(
                    PillButton(
                      'Take photo',
                      () => _thumbnail(true),
                      primary: true,
                      glyph: Glyph.camera,
                    ),
                    glyph: Glyph.image,
                    label: 'Choose photo',
                    onTap: () => _thumbnail(false),
                  ),
                  if (_album.chosen(g) != null)
                    PillButton('Use newest photo', _useNewest, onSurface: true),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _naming != null,
              onDismiss: () => setState(() => _naming = null),
              children: [
                if (_naming case final n?) ...[
                  SheetTitle(n.id == null ? 'Add group' : 'Rename group'),
                  NameField(
                    n.name,
                    (v) => setState(
                      () => _naming = (id: n.id, name: v, shots: n.shots),
                    ),
                    placeholder: 'Name, e.g. Biceps',
                    max: 24,
                  ),
                  if (groupNameTaken(_album.groups, n.id, n.name))
                    Txt(
                      'A group has that name.',
                      TextStyles.footnote,
                      color: RepsilonTheme.of(context).red,
                    ),
                  PillButton(
                    n.id == null ? 'Add group' : 'Save name',
                    () => _saveName(n),
                    primary: true,
                    enabled: groupNameOk(_album.groups, n.id, n.name),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _moving != null,
              onDismiss: () => setState(() => _moving = null),
              children: [
                if (_moving case final shots?) ...[
                  const SheetTitle('Move to group'),
                  Group(
                    children: [
                      for (final (i, to) in _targets().indexed)
                        GroupRow(
                          first: i == 0,
                          onTap: () => _moveTo(shots, to),
                          children: [
                            Expanded(child: Txt(to.name, TextStyles.body)),
                          ],
                        ),
                      AddRow('New group', () {
                        setState(() => _moving = null);
                        _name(null, '', shots);
                      }, first: false),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<({int? id, String name})> _targets() => [
    for (final g in _album.groups)
      if (g.id != _group) g,
    for (final name in _offered) (id: null, name: name),
  ];

  /// The names of the groups to start with that the user has none of.
  List<String> get _offered => [
    for (final f in Fixed.values)
      if (!groupNameTaken(_album.groups, null, f.label)) f.label,
  ];

  void _name(int? id, String name, [List<Meal>? shots]) =>
      setState(() => _naming = (id: id, name: name, shots: shots));

  Widget _editor(BuildContext context) {
    final groups = _album.groups;
    return Group(
      children: [
        if (groups.isNotEmpty)
          EditRows(
            names: [for (final g in groups) g.name],
            keys: [for (final g in groups) '${g.id}'],
            trailing: (i) => _album.hidden(groups[i].id) > 0
                ? 'Needs access'
                : photoCount(_album.of(groups[i].id).length, 0),
            onMove: (from, to) => setState(() => _album.move(from, to)),
            onRemove: (i) => _deleteGroup(groups[i].id),
            onTap: (i) => _name(groups[i].id, groups[i].name),
            tapLabel: (name) => 'Rename $name',
          ),
        AddRow('Add group', () => _name(null, ''), first: groups.isEmpty),
      ],
    );
  }

  Widget _groups(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final offered = _offered;
      final loose = _album.of(null);
      final room = (c.maxWidth - Space.md) / 2 - Space.sm * 4;
      final columns =
          [for (final g in _album.groups) g.name, ...offered].every(
            (name) => widestWord(context, name, TextStyles.headline) <= room,
          )
          ? 2
          : 1;
      final w = (c.maxWidth - Space.md * (columns - 1)) / columns;
      Widget tile(
        String name,
        VoidCallback onTap, {
        File? photo,
        int count = 0,
        int hidden = 0,
      }) => SizedBox(
        width: w,
        child: VisualTile(
          label: name,
          said: '$name, ${photoCount(count, hidden) ?? 'no photos yet'}',
          picture: photo == null
              ? TileOutline(
                  (color) => GlyphIcon(
                    Glyph.camera,
                    color: color,
                    size: Sizes.tileGlyph,
                  ),
                  needsAccess: hidden > 0,
                )
              : LatestPhoto(
                  photo,
                  count,
                  framing: _album.framing(photo),
                  needsAccess: hidden > 0,
                ),
          onTap: onTap,
        ),
      );
      return Wrap(
        spacing: Space.md,
        runSpacing: Space.md,
        children: [
          for (final g in _album.groups)
            tile(
              g.name,
              () => _openGroup(g.id),
              photo: _album.thumbnail(g.id),
              count: _album.of(g.id).length,
              hidden: _album.hidden(g.id),
            ),
          if (loose.isNotEmpty)
            tile(
              _noGroup,
              () => _openGroup(null),
              photo: _album.newest(loose),
              count: loose.length,
            ),
          for (final name in offered)
            tile(name, () => _openGroup(_album.create(name).id)),
        ],
      );
    },
  );

  int _at(List<Meal> film) {
    if (_ticker.isActive) return _step.clamp(0, film.length - 1);
    final i = _on == null ? -1 : film.indexOf(_on!);
    return i < 0 ? film.length - 1 : i;
  }

  /// Where the photos are kept and what deleting the app does to them.
  Widget _privacy() => Txt(
    switch (_album.library) {
      final l? when l.inPhotos != false =>
        'Photos you take are in the Photos app, in the Body albums of '
            'its ${widget.gallery!.root.split('/').last} folder, and '
            'back up with it. Photos you choose stay where they are.',
      final l? when l.unasked =>
        'New photos stay in this app, and deleting the app deletes '
            'them.',
      _? => picker.allowInSettings,
      null =>
        'Photos you take are in your gallery under '
            '${widget.gallery?.body ?? bodyFolder} and back up with '
            'it. Photos you choose stay where they are; the app\'s '
            'copy is not backed up and goes when the app is '
            'uninstalled.',
    },
    TextStyles.footnote,
    color: RepsilonTheme.of(context).fg2,
  );

  bool get _waiting => _album.library?.waiting ?? false;

  Widget? _accessNote({bool onSurface = false}) => switch (widget.gallery) {
    final g? => picker.GalleryAccessNote(
      g,
      hidden: _album.hidden(_group),
      waiting: _waiting,
      onSurface: onSurface,
      onChanged: () {
        setState(() => _access = false);
        _load();
      },
    ),
    null => null,
  };

  Widget _player(
    BuildContext context,
    List<Meal> film,
    int? at,
    List<int?> frames,
  ) {
    final p = RepsilonTheme.of(context);
    final loose = _group == null;
    final playing = _ticker.isActive;
    final many = film.length > 1;
    final hidden = _album.hidden(_group);
    final shot = at == null ? null : film[at];
    final showsNote = at == null || hidden > 0 || _waiting;
    return FilmFrame(
      onBack: _back,
      title: Dropdown<int?>(
        label: 'Group',
        text: _groupName ?? _noGroup,
        options: [
          for (final g in _album.groups)
            (
              g.id,
              _album.hidden(g.id) > 0 ? '${g.name}, needs access' : g.name,
            ),
          if (loose || _album.of(null).isNotEmpty) (null, _noGroup),
        ],
        selected: _group,
        onPick: _openGroup,
      ),
      actions: [
        if (shot != null && widget.send != null)
          IconButton(Glyph.share, 'Share', () {
            _stop();
            setState(() {
              _sharing = true;
              _opened++;
              _shareNote = null;
              if (!_kinds(film).contains(_kind)) _kind = _kinds(film).first;
            });
          }),
        IconButton(Glyph.sliders, 'Edit', () {
          _stop();
          _say(null);
          setState(() => _menu = true);
        }),
      ],
      aspect: shot == null && MediaQuery.textScalerOf(context).scale(10) > 13
          ? null
          : progressAspect,
      photo: shot == null
          ? _empty(context, hidden)
          : Pressable(
              onTap: () => playing ? _stop() : _view(shot),
              scale: 1,
              label: 'Progress photo, ${_dateOf(shot)}',
              child: _photo(context, film, at!),
            ),
      line: shot == null
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.xs,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Txt(
                      _dateOf(film[at!]),
                      TextStyles.tabularOf(TextStyles.title2),
                    ),
                    if (playing)
                      Dropdown<int>(
                        label: 'Speed',
                        text: timelapseSpeeds[_speed].$1,
                        options: [
                          for (final (i, (n, _)) in timelapseSpeeds.indexed)
                            (i, n),
                        ],
                        selected: _speed,
                        onPick: _pickSpeed,
                      )
                    else if (many)
                      SmallPill('Align', _align),
                  ],
                ),
                if (_note case final n?)
                  Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2)
                else if (!playing && _unaligned(shot))
                  Txt('Not aligned', TextStyles.footnote, color: p.fg2),
                if (showsNote && widget.gallery != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SmallPill(
                      hidden > 0
                          ? '$hidden more ${hidden == 1 ? 'needs' : 'need'} access'
                          : 'Move photos to Photos',
                      () => setState(() => _access = true),
                    ),
                  ),
              ],
            ),
      strip: shot == null
          ? null
          : FilmStrip(
              shots: film,
              frames: loose && frames.last == null
                  ? frames.sublist(0, frames.lastIndexOf(film.length - 1) + 1)
                  : frames,
              at: at,
              dateOf: _dateOf,
              onPick: (i) => setState(() {
                _halt();
                _on = film[i];
              }),
              onAdd: loose ? null : _shutter,
            ),
      controls: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_page == null) _undoBar(viewer: false),
          FilmControls(
            start: many
                ? FilmTool(Glyph.contrast, 'Compare', _compare)
                : loose
                ? null
                : FilmTool(Glyph.image, 'Library', () => _add(false)),
            middle: !loose
                ? null
                : shot == null
                ? PillButton(
                    'All photos',
                    () => setState(() => _page = _Page.photos),
                  )
                : PillButton(
                    'Move',
                    () => setState(() {
                      _halt();
                      _moving = [shot];
                    }),
                    primary: true,
                  ),
            label: 'Add photo',
            onShutter: _shutter,
            due: frames.last == null,
            end: !many
                ? null
                : playing
                ? FilmTool(Glyph.pause, 'Stop', _stop)
                : FilmTool(Glyph.play, 'Play', _play),
          ),
        ],
      ),
    );
  }

  void _shutter() => widget.lens == null
      ? setState(() => _adding = true)
      : unawaited(_add(true));

  Widget _photo(BuildContext context, List<Meal> film, int at) => ColoredBox(
    color: RepsilonTheme.of(context).fill,
    child: LayoutBuilder(
      builder: (context, c) {
        _box = c.biggest * MediaQuery.devicePixelRatioOf(context);
        final photo = film[at].file;
        return LinedPhoto(
          photo,
          lineUp(_album, film, photo),
          passing: _ticker.isActive,
        );
      },
    ),
  );

  /// The page without a photo: the frame the first one goes in, saying where
  /// photos are kept until there is one.
  Widget _empty(BuildContext context, int hidden) {
    final p = RepsilonTheme.of(context);
    final first = _album.shots.isEmpty;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: p.fg3),
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.lg,
          children: [
            if (hidden == 0)
              EmptyState('No ${_groupName ?? 'progress'} photos yet'),
            if (_note case final n?)
              Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
            if (hidden > 0 || _waiting || first) ?_accessNote(),
          ],
        ),
      ),
    );
  }

  List<Shared> _kinds(List<Meal> film) => [
    if (film.length > 1) ...[
      if (widget.makeVideo != null) Shared.timelapse,
      Shared.firstAndLast,
    ],
    Shared.photo,
  ];

  Widget _shareChoices(List<Meal> film, Meal shot) {
    final kinds = _kinds(film);
    final kind = kinds.contains(_kind) ? _kind : kinds.first;
    return ShareChoices(
      album: _album,
      shots: film,
      shot: shot,
      kinds: kinds,
      kind: kind,
      onKind: (k) => setState(() {
        _kind = k;
        _shareNote = null;
      }),
      speed: _speed,
      onSpeed: (i) => setState(() => _speed = i),
      fade: _fade,
      onFade: (v) => setState(() => _fade = v),
      busy: _busy,
      note: _shareNote,
      onSend: () => _share(() => _send(kind, shot), 'Not sent.'),
      onSave: switch (widget.saveVideo) {
        final save? => () => _share(
          () => _withVideo(save),
          'Video not saved.',
          'Saved to ${Platform.isIOS ? 'Photos' : 'the gallery'}.',
        ),
        null => null,
      },
    );
  }

  /// What Edit offers for [shot], the photo on the page, and its group.
  List<Widget> _edits(Meal? shot) {
    void then(VoidCallback go) {
      setState(() => _menu = false);
      go();
    }

    Widget row(String text, VoidCallback go, {bool first = false}) => GroupRow(
      first: first,
      onTap: () => then(go),
      children: [Expanded(child: Txt(text, TextStyles.body))],
    );
    return [
      const SheetTitle('Edit'),
      if (shot != null)
        Group(
          children: [
            row('Frame this photo', () {
              _view(shot);
              setState(() {
                _framing = _album.framing(shot.file);
                _frameOnly = true;
              });
            }, first: true),
            row('Move this photo', () => setState(() => _moving = [shot])),
          ],
        ),
      Group(
        children: [
          row(
            'All photos',
            () => setState(() => _page = _Page.photos),
            first: true,
          ),
          if ((_group, _groupName) case (final id?, final name?)) ...[
            row('Cover photo', () => setState(() => _thumbing = true)),
            row('Rename $name', () => _name(id, name)),
          ],
        ],
      ),
      if (shot != null)
        PillButton(
          _album.linked(shot.file) ? 'Remove this photo' : 'Delete this photo',
          () => then(() => _delete([shot])),
          danger: true,
          onSurface: true,
        ),
      _privacy(),
    ];
  }

  Widget _groupsPage(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final first = _album.shots.isEmpty;
    return PageFrame(
      bottom: _undoBar(viewer: false),
      children: [
        NavRow(
          onBack: _editing ? _back : widget.onBack,
          trailing: _album.groups.isEmpty && !_editing
              ? null
              : Pressable(
                  onTap: () => setState(() => _editing = !_editing),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt(
                      _editing ? 'Done' : 'Edit',
                      _editing ? TextStyles.headline : TextStyles.body,
                      color: p.accent,
                    ),
                  ),
                ),
        ),
        const PageTitle('Progress photos'),
        if (_note case final n?) ...[
          const SizedBox(height: Space.sm),
          Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
        ],
        const SizedBox(height: Space.xxl),
        if (_editing)
          _editor(context)
        else ...[
          _groups(context),
          const SizedBox(height: Space.lg),
          PillButton('Add group', () => _name(null, '')),
          if (first || _waiting || _album.hidden() > 0)
            if (_accessNote() case final note?) ...[
              const SizedBox(height: Space.lg),
              note,
            ],
          if (first) ...[const SizedBox(height: Space.lg), _privacy()],
        ],
      ],
    );
  }

  Widget _grid(BuildContext context, Day today) {
    final p = RepsilonTheme.of(context);
    final selected = _selected;
    final columns = MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : 3;
    final named = <String, int>{};
    final keys = [
      for (final name in _shots.map((s) => s.file.uri.pathSegments.last))
        ValueKey((name, named.update(name, (n) => n + 1, ifAbsent: () => 0))),
    ];
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _undoBar(viewer: false),
          if (selected != null)
            BottomBar(
              children: [
                PillButton(
                  _allLinked(selected) ? 'Remove' : 'Delete',
                  () => _delete(selected),
                  danger: true,
                  glyph: Glyph.trash,
                ),
                PillButton(
                  'Move to group',
                  () => setState(() => _moving = selected),
                ),
              ],
            ),
        ],
      ),
      children: [
        NavRow(onBack: _back),
        PageTitle(_groupName ?? _noGroup),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_note case final n? when _viewing == null) ...[
              const SizedBox(height: Space.sm),
              Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
            ],
            const SizedBox(height: Space.xxl),
            if (selected != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Txt('${selected.length} selected', TextStyles.headline),
              ),
          ],
        ),
        if (_shots.isEmpty)
          EmptyState('No ${_groupName ?? 'progress'} photos yet')
        else ...[
          for (var i = 0; i < _shots.length; i += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.sm,
                children: [
                  for (var j = i; j < i + columns; j++)
                    if (_shots.elementAtOrNull(j) case final shot?)
                      Expanded(
                        key: keys[j],
                        child: _Tile(
                          shot,
                          Fmt.shortDate(shot.at.date, today),
                          framing: _album.framing(shot.file),
                          picked: selected?.contains(shot),
                          onTap: () =>
                              selected != null ? _select(shot) : _view(shot),
                          onLongPress: () => _select(shot),
                        ),
                      )
                    else
                      const Spacer(),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _viewer(BuildContext context, int at, Day today) {
    final p = RepsilonTheme.of(context);
    final shot = _shots[at];
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: NavRow(
                onBack: _back,
                trailing: Txt(
                  '${at + 1} of ${_shots.length}',
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: p.fg2,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.md,
              ),
              child: Txt(Fmt.shortDate(shot.at.date, today), TextStyles.title2),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => PageView.builder(
                  key: ObjectKey(_pages),
                  controller: _pages,
                  itemCount: _shots.length,
                  onPageChanged: (i) => setState(() {
                    _viewing = i;
                    _note = null;
                  }),
                  itemBuilder: (context, i) => Padding(
                    key: ValueKey(_shots[i].file.uri.pathSegments.last),
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    child: Center(
                      child: MealPhoto(
                        _shots[i].file,
                        _shots[i].at,
                        maxHeight: c.maxHeight,
                        radius: Radii.lg,
                        label:
                            'Progress photo, '
                            '${Fmt.shortDate(_shots[i].at.date, today)}',
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_note ??
                    (!_album.gone(shot.file)
                        ? null
                        : _album.missing(shot.file)
                        ? 'This photo is no longer on this phone.'
                        : 'The original is no longer on this phone.')
                case final n?)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.md,
                  Space.lg,
                  0,
                ),
                child: Txt(
                  n,
                  TextStyles.footnote,
                  color: _note != null && _noteBad ? p.red : p.fg2,
                ),
              ),
            _undoBar(viewer: true),
            BottomBar(
              children: [
                if (!_album.missing(shot.file))
                  PillButton(
                    'Frame',
                    () => setState(() => _framing = _album.framing(shot.file)),
                    glyph: Glyph.crop,
                  ),
                PillButton(
                  _album.linked(shot.file) ? 'Remove' : 'Delete',
                  () => _delete([shot]),
                  danger: true,
                  glyph: Glyph.trash,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, Meal shot, Framing f) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: NavRow(onBack: _back),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
            child: Txt('Frame', TextStyles.largeTitle),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: FrameEditor(
                shot.file,
                f,
                onChanged: (to) => setState(() => _framing = to),
              ),
            ),
          ),
          BottomBar(
            children: [
              PillButton(
                'Reset',
                () => setState(() => _framing = whole),
                enabled: f != whole,
              ),
              PillButton('Done', () {
                _album.frame(shot.file, f);
                setState(_unframe);
              }, primary: true),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(
    this.shot,
    this.date, {
    required this.framing,
    required this.picked,
    required this.onTap,
    this.onLongPress,
  });

  final Meal shot;
  final String date;
  final Framing framing;

  /// Null outside selection.
  final bool? picked;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
      ),
      selected: picked,
      label: 'Progress photo, $date',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          AspectRatio(
            aspectRatio: frameShape.aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FramedPhoto(shot.file, framing: framing, radius: Radii.lg),
                if (picked case final on?)
                  Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.sm),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: CircleBorder(
                            side: BorderSide(
                              color: Shades.white,
                              width: Sizes.focusRing,
                            ),
                          ),
                          color: on ? p.accent : p.scrim,
                        ),
                        child: SizedBox.square(
                          dimension: Sizes.icon + Space.xs,
                          child: on
                              ? Center(
                                  child: GlyphIcon(
                                    Glyph.check,
                                    color: p.onAccent,
                                    size: Sizes.smallGlyph - Space.xs,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.xs),
            child: Txt(date, TextStyles.footnote, color: p.fg2),
          ),
        ],
      ),
    );
  }
}
