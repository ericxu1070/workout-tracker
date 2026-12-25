import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

/// Whether a group other than [id] is already named [name], case and the
/// spaces around [name] ignored.
bool groupNameTaken(List<PhotoGroup> groups, int? id, String name) =>
    groups.any(
      (g) => g.id != id && g.name.toLowerCase() == name.trim().toLowerCase(),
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
    try {
      for (final MapEntry(:key, :value)
          in (json['anchors'] as Map<String, Object?>? ?? {}).entries) {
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
      _references.addAll([
        for (final r in json['references'] as List<Object?>? ?? [])
          r! as String,
      ]);
      _found.addAll([
        for (final f in json['found'] as List<Object?>? ?? []) f! as String,
      ]);
      _passed.addAll([
        for (final f in json['passed'] as List<Object?>? ?? []) f! as String,
      ]);
    } on Object {
      _anchors.clear();
      _found.clear();
      _passed.clear();
      _references.clear();
    }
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
    if (!await photos.load() || !full || _renaming) return;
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

  /// Whether [anchorAll] has looked for [photo]'s points, found or not.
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

  /// Keeps the points found on each photo of [found], and leaves one with
  /// none unaligned. A photo set by hand keeps its points unless
  /// [replaceHand] and some were found; one the user set or skipped, in
  /// [changed] by path, stays as it is. The rest of these photos' groups lose
  /// points found earlier, so all found in a group are of the same parts.
  void anchorAll(
    Map<File, Anchors?> found, {
    bool replaceHand = false,
    Set<String> changed = const {},
  }) {
    for (final MapEntry(key: photo, value: to) in found.entries) {
      _passed.add(_name(photo));
      if (changed.contains(photo.path) && !_found.contains(_name(photo))) {
        continue;
      }
      if (setByHand(photo) && (!replaceHand || to == null)) continue;
      if (to == null) {
        _anchors.remove(_name(photo));
        _found.remove(_name(photo));
      } else {
        _anchors[_name(photo)] = to;
        _found.add(_name(photo));
      }
    }
    final looked = {for (final f in found.keys) _name(f)};
    for (final g in [null, for (final g in _groups) g.id]) {
      final names = {for (final s in of(g)) _name(s.file)};
      if (names.any(looked.contains)) {
        names.difference(looked).forEach(_dropFound);
      }
    }
    _save();
  }

  void _dropFound(String name) {
    if (_found.remove(name)) _anchors.remove(name);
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
  File? thumbnail(int group) => [
    ?chosen(group),
    for (final s in of(group).reversed) s.file,
  ].where((f) => !missing(f)).firstOrNull;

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
  /// folder; false, with the old name kept, when they could not all move.
  Future<bool> rename(int id, String name) async {
    if (!await _known) return false;
    final to = folderName(name);
    if (_folder(id) != to && _unseen(id)) return false;
    final moving = [
      for (final s in of(id))
        if (_folderOf(s) != to) ...s.photos,
      if (chosen(id) case final t? when _folder(id) != to) t,
    ];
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
  /// it loses points found, not set by hand, on the photos it was with.
  Future<bool> moveTo(List<Meal> shots, int? group) async {
    final to = _folder(group);
    final before = {for (final s in of(group)) _name(s.file)};
    final moving = [
      for (final s in shots)
        if (_folderOf(s) != to) s,
    ];
    final moved = moving.isEmpty || await photos.move(moving, to);
    final there = {
      for (final s in photos.shelf.items)
        if (_key(s.folder) == _key(to)) _name(s.file),
    };
    for (final f in [for (final s in shots) ...s.photos]) {
      if (!there.contains(_name(f))) continue;
      _of.remove(_name(f));
      if (!before.contains(_name(f))) _dropFound(_name(f));
    }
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
  /// all be deleted stays.
  Future<bool> delete(int id) async {
    if (!await _known || _unseen(id)) return false;
    final shots = of(id);
    if (!await photos.deleteAll(shots, also: chosen(id))) return false;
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
        }),
        flush: true,
      );
    tmp.renameSync(file.path);
  }
}

/// The progress photos of [album], each named for its time (as meal photos
/// are) in the phone's gallery, never in the log or a sync. They
/// start ungrouped; Add group, and Edit, add groups, which show as tiles,
/// each with its thumbnail, and open to their own photos. Edit also
/// renames, reorders and deletes them. The photos show newest first, each
/// opens full screen to swipe between or delete with undo; Compare sets
/// two side by side, and Play timelapse shows them in order. Take photo
/// opens [lens] with the last photo of the same group, or the last
/// ungrouped one, over it as a guide, or the system camera where there is
/// no [lens]. With a [gallery], an empty album says how to show photos an
/// earlier install saved.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.album,
    required this.source,
    required this.now,
    required this.onBack,
    this.gallery,
    this.saveVideo,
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
  final Lens? lens;

  /// Null where the phone cannot place the timelapse's points itself.
  final FindLandmarks? findLandmarks;
  final Future<Stamp?> Function(File photo) takenAt;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  PhotoAlbum get _album => widget.album;
  int? _group;
  late List<Meal> _shots = _list();
  var _adding = false;
  var _editing = false;
  var _thumbing = false;
  ({int? id, String name, List<Meal>? shots})? _naming;
  int? _viewing;
  Framing? _framing;
  List<Meal>? _picked;
  List<Meal>? _selected;
  var _moving = false;
  var _comparing = false;
  var _shooting = false;
  var _forThumbnail = false;
  var _playing = false;
  var _aligning = false;
  String? _note;
  var _noteBad = false;
  List<Meal>? _deleted;

  /// The photos Photos was asked to delete, until it has.
  List<Meal>? _going;

  /// What the open photo or timelapse opened with. It pages through these
  /// alone, so photos that arrive meanwhile never move it to another one.
  List<Meal>? _kept;
  Timer? _undoTimer;
  var _pages = PageController();

  @override
  void initState() {
    super.initState();
    _album.sync();
    _album.photos.addListener(_changed);
    unawaited(_album.load());
  }

  @override
  void dispose() {
    _album.photos.removeListener(_changed);
    _forget();
    _pages.dispose();
    super.dispose();
  }

  void _changed() {
    _album.sync();
    if (!_album.groups.any((g) => g.id == _group)) _group = null;
    final open = _open == null ? null : _now(_open!);
    setState(() {
      _kept = _kept?.map(_now).toList();
      _going = _going?.map(_now).toList();
      _deleted = _deleted?.map(_now).toList();
      _picked = _picked?.map(_now).toList();
      _selected = _selected?.map(_now).toList();
      _shots = _list();
      if (open != null) _show(open, next: _going?.contains(open) ?? false);
      if (_playing && _lapse.isEmpty) _leave();
    });
  }

  Meal? get _open => switch (_viewing) {
    final v? => _shots[v],
    null => null,
  };

  /// Shows [shot] wherever it now is in [_shots]. When it is gone, closes the
  /// page, or with [next] shows the photo that took its place.
  void _show(Meal shot, {bool next = false}) {
    final at = _shots.indexOf(shot);
    if (at < 0) _framing = null;
    if (at < 0 && (!next || _shots.isEmpty)) return _leave();
    final to = at < 0 ? _viewing!.clamp(0, _shots.length - 1) : at;
    if (to == _viewing) return;
    _pages.dispose();
    _pages = PageController(initialPage: to);
    _viewing = to;
  }

  /// Closes the open photo or timelapse and takes in what arrived meanwhile.
  void _leave() {
    _viewing = null;
    _playing = false;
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
    final id? => _album.groups.firstWhere((g) => g.id == id).name,
    null => null,
  };

  void _openGroup(int? id) => setState(() {
    _group = id;
    _shots = _list();
    _picked = null;
    _selected = null;
    _note = null;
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
      final made = _album.create(n.name);
      if (n.shots case final shots?) return _moveTo(shots, made.id);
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

  void _openCamera({required bool thumbnail}) {
    setState(() {
      _adding = false;
      _thumbing = false;
      _shooting = widget.lens != null;
      _forThumbnail = thumbnail;
    });
    _say(null);
  }

  Future<void> _add(bool camera) async {
    final group = _group;
    _openCamera(thumbnail: false);
    if (camera && _shooting) return;
    setState(() => _shooting = false);
    final picked = await _take(camera);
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
    if (mounted) _changed();
  }

  Future<void> _thumbnail(bool camera) async {
    final group = _group!;
    _openCamera(thumbnail: true);
    if (camera && _shooting) return;
    setState(() => _shooting = false);
    final picked = await _take(camera);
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
      if (mounted) _say('Thumbnail not saved.', bad: true);
    }
  }

  Future<void> _useNewest() async {
    setState(() => _thumbing = false);
    if (!await _album.clear(_group!) && mounted) {
      _say('Thumbnail not changed.', bad: true);
    }
  }

  Future<void> _shot(File shot) async {
    final thumbnail = _forThumbnail;
    setState(() {
      _shooting = false;
      _forThumbnail = false;
    });
    if (thumbnail) return _choose(_group!, shot);
    try {
      await _album.add(_group, shot, widget.now());
    } on Object {
      if (mounted) _say('Photo not saved.', bad: true);
    }
    if (mounted) _changed();
  }

  Future<void> _moveTo(List<Meal> shots, int? group) async {
    setState(() {
      _moving = false;
      _selected = null;
    });
    final done = await _album.moveTo(shots, group);
    if (!mounted) return;
    final note = shots.length == 1 ? 'Photo not moved.' : 'Photos not moved.';
    _say(done ? null : note, bad: true);
    _changed();
  }

  void _delete(List<Meal> shots) {
    _forget();
    final asks = [
      if (_album.library case final l?)
        for (final s in shots)
          if (s.photos.any(l.holds)) s,
    ];
    if (asks.isNotEmpty) return unawaited(_ask(asks, shots));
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
    if (mounted) return _delete(rest);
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

  void _play() => setState(() {
    _kept = _lapse.reversed.toList();
    _shots = _list();
    _playing = true;
  });

  void _align() => setState(() {
    _kept = _lapse.reversed.toList();
    _aligning = true;
    _shots = _list();
  });

  void _pick(Meal shot) => setState(() {
    final picked = _picked ?? [];
    _picked = picked.contains(shot)
        ? [
            for (final s in picked)
              if (s != shot) s,
          ]
        : picked.length < 2
        ? [...picked, shot]
        : [picked.last, shot];
  });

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
      _editing ||
      _group != null ||
      _viewing != null ||
      _comparing ||
      _picked != null ||
      _selected != null ||
      _shooting ||
      _playing;

  List<Meal> get _lapse => [
    for (final s in _shots.reversed)
      if (_aligning || !_album.missing(s.file)) s,
  ];

  void _back() {
    if (_picked == null &&
        _selected == null &&
        !_shooting &&
        !_playing &&
        !_comparing &&
        _viewing == null &&
        !_editing) {
      return _openGroup(null);
    }
    setState(() {
      if (_framing != null) {
        _framing = null;
      } else if (_shooting) {
        _shooting = false;
        _forThumbnail = false;
      } else if (_aligning) {
        _aligning = false;
        _shots = _list();
        if (_lapse.isEmpty) _leave();
      } else if (_playing) {
        _leave();
      } else if (_comparing) {
        _comparing = false;
      } else if (_viewing != null) {
        _leave();
        _note = null;
      } else if (_editing) {
        _editing = false;
      } else if (_selected != null) {
        _selected = null;
      } else {
        _picked = null;
      }
    });
  }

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
    return PopScope(
      canPop:
          !_covered && !_adding && !_thumbing && !_moving && _naming == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_adding) return setState(() => _adding = false);
        if (_moving) return setState(() => _moving = false);
        if (_thumbing) return setState(() => _thumbing = false);
        if (_naming != null) return setState(() => _naming = null);
        _back();
      },
      child: Stack(
        children: [
          Positioned.fill(child: _grid(context, today)),
          if (_viewing case final v?) ...[
            Positioned.fill(child: _viewer(context, v, today)),
            if (_framing case final f?)
              Positioned.fill(child: _frame(context, _shots[v], f)),
          ],
          if (_comparing)
            if (_picked case [final a, final b])
              Positioned.fill(child: _compare(context, a, b, today)),
          if (_playing) ...[
            Positioned.fill(
              child: TimelapseView(
                shots: _lapse,
                dateOf: (s) => Fmt.shortDate(s.at.date, today),
                save: widget.saveVideo,
                still: switch (_album.library) {
                  final l? => (run) => l.still(() async {
                    await WidgetsBinding.instance.endOfFrame;
                    await run();
                  }),
                  null => null,
                },
                onBack: _back,
                anchors: _album.anchors,
                reference: _album.reference(_lapse),
                onAlign: _align,
              ),
            ),
            if (_aligning)
              Positioned.fill(
                child: AlignEditor(
                  album: _album,
                  shots: _lapse,
                  dateOf: (s) => Fmt.shortDate(s.at.date, today),
                  onClose: _back,
                  find: widget.findLandmarks,
                ),
              ),
          ],
          if (_shooting)
            if (widget.lens case final lens?)
              Positioned.fill(
                child: CameraView(
                  lens: lens,
                  ghost: _forThumbnail
                      ? null
                      : _shots
                            .where((s) => !_album.missing(s.file))
                            .firstOrNull
                            ?.file,
                  onShot: _shot,
                  onBack: _back,
                ),
              ),
          Positioned.fill(
            child: Sheet(
              visible: _adding,
              onDismiss: () => setState(() => _adding = false),
              children: [
                SheetTitle(name == null ? 'Add photo' : 'Add to $name'),
                PillPair(
                  'Choose photo',
                  () => _add(false),
                  'Take photo',
                  () => _add(true),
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
                  const SheetTitle('Thumbnail'),
                  PillPair(
                    'Choose photo',
                    () => _thumbnail(false),
                    'Take photo',
                    () => _thumbnail(true),
                  ),
                  if (_album.chosen(g) != null)
                    PillButton('Use newest photo', _useNewest),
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
              visible: _moving,
              onDismiss: () => setState(() => _moving = false),
              children: [
                if (_selected case final shots? when _moving) ...[
                  const SheetTitle('Move to group'),
                  Group(
                    children: [
                      for (final (i, (:id, :name)) in _targets().indexed)
                        GroupRow(
                          first: i == 0,
                          onTap: () => _moveTo(shots, id),
                          children: [
                            Expanded(child: Txt(name, TextStyles.body)),
                          ],
                        ),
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
    if (_group != null) (id: null, name: 'Ungrouped'),
    for (final g in _album.groups)
      if (g.id != _group) g,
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
      final room = (c.maxWidth - Space.md) / 2 - Space.sm * 4;
      final columns =
          _album.groups.every(
            (g) => widestWord(context, g.name, TextStyles.headline) <= room,
          )
          ? 2
          : 1;
      final w = (c.maxWidth - Space.md * (columns - 1)) / columns;
      return Wrap(
        spacing: Space.md,
        runSpacing: Space.md,
        children: [
          for (final g in _album.groups)
            if ((_album.of(g.id).length, _album.hidden(g.id)) case (
              final n,
              final hidden,
            ))
              SizedBox(
                width: w,
                child: VisualTile(
                  label: g.name,
                  said:
                      '${g.name}, ${photoCount(n, hidden) ?? 'no photos yet'}',
                  picture: switch (_album.thumbnail(g.id)) {
                    final f? => LatestPhoto(
                      f,
                      n,
                      framing: _album.framing(f),
                      needsAccess: hidden > 0,
                    ),
                    null => TileOutline(
                      (color) => GlyphIcon(
                        Glyph.camera,
                        color: color,
                        size: Sizes.tileGlyph,
                      ),
                      needsAccess: hidden > 0,
                    ),
                  },
                  onTap: () => _openGroup(g.id),
                ),
              ),
        ],
      );
    },
  );

  Widget _grid(BuildContext context, Day today) {
    final p = RepsilonTheme.of(context);
    final picked = _picked;
    final selected = _selected;
    final busy = picked != null || selected != null;
    final name = _groupName;
    final top = name == null;
    final groups = _album.groups;
    final hidden = _album.hidden(_group);
    final waiting =
        top && !busy && !_editing && (_album.library?.waiting ?? false);
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _undoBar(viewer: false),
          if (!_editing)
            BottomBar(
              children: selected != null
                  ? [
                      PillButton(
                        _allLinked(selected) ? 'Remove' : 'Delete',
                        () => _delete(selected),
                        danger: true,
                        glyph: Glyph.trash,
                      ),
                      PillButton(
                        'Move to group',
                        () => setState(() => _moving = true),
                        enabled: _targets().isNotEmpty,
                      ),
                      PillButton('New group', () => _name(null, '', selected)),
                    ]
                  : picked == null
                  ? [
                      PillButton(
                        'Add photo',
                        () => setState(() => _adding = true),
                        primary: true,
                        glyph: Glyph.plus,
                      ),
                      if (_shots.length >= 2)
                        PillButton(
                          'Compare',
                          () => setState(() => _picked = []),
                        ),
                    ]
                  : [
                      PillButton(
                        'Cancel',
                        () => setState(() => _picked = null),
                      ),
                      PillButton(
                        'Compare',
                        () => setState(() => _comparing = true),
                        primary: true,
                        enabled: picked.length == 2,
                      ),
                    ],
            ),
        ],
      ),
      children: [
        NavRow(
          onBack: !busy && !_editing && top ? widget.onBack : _back,
          trailing: !busy && top
              ? Pressable(
                  onTap: () => setState(() => _editing = !_editing),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt(
                      _editing ? 'Done' : 'Edit',
                      _editing ? TextStyles.headline : TextStyles.body,
                      color: p.accent,
                    ),
                  ),
                )
              : null,
        ),
        PageTitle(name ?? 'Progress photos'),
        if (top) ...[
          const SizedBox(height: Space.sm),
          Txt(
            switch (_album.library) {
              final l? when l.inPhotos != false =>
                'Photos you take are in the Photos app, in the Body albums of '
                    'its ${widget.gallery!.root.split('/').last} folder, and '
                    'back up with it. Photos you choose stay where they are.',
              final l? when l.unasked =>
                'New photos stay in this app, and deleting the app deletes '
                    'them.',
              _? =>
                'New photos stay in this app, and deleting the app deletes '
                    'them. To keep them in the Photos app, allow all photos for '
                    'Repsilon in Settings.',
              null =>
                'Photos you take are in your gallery under '
                    '${widget.gallery?.body ?? bodyFolder} and back up with '
                    'it. Photos you choose stay where they are; the app\'s '
                    'copy is not backed up and goes when the app is '
                    'uninstalled.',
            },
            TextStyles.footnote,
            color: p.fg2,
          ),
        ],
        if (widget.gallery case final g? when waiting)
          Padding(
            padding: const EdgeInsets.only(top: Space.xxl),
            child: picker.GalleryAccessNote(
              g,
              hidden: hidden,
              waiting: true,
              onChanged: _album.load,
            ),
          ),
        if (_note case final n? when _viewing == null) ...[
          const SizedBox(height: Space.sm),
          Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
        ],
        const SizedBox(height: Space.xxl),
        if (_editing)
          _editor(context)
        else ...[
          if (!busy && top) ...[
            if (groups.isNotEmpty) ...[
              _groups(context),
              const SizedBox(height: Space.md),
            ],
            PillButton('Add group', () => _name(null, ''), glyph: Glyph.plus),
            const SizedBox(height: Space.xxl),
            if (groups.isNotEmpty && _shots.isNotEmpty) ...[
              Txt('Ungrouped', TextStyles.title3),
              const SizedBox(height: Space.md),
            ],
          ],
          if (!busy && !top) ...[
            PillButton(
              'Thumbnail',
              () => setState(() => _thumbing = true),
              glyph: Glyph.image,
            ),
            const SizedBox(height: Space.lg),
          ],
          if (_shots.isEmpty && hidden == 0 && (!top || groups.isEmpty))
            EmptyState('No ${name ?? 'progress'} photos yet'),
          if (widget.gallery case final g?
              when !waiting && (hidden > 0 || top && _album.shots.isEmpty))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxl),
              child: picker.GalleryAccessNote(
                g,
                hidden: hidden,
                onChanged: _album.load,
              ),
            ),
          if (_shots.isNotEmpty) ...[
            if (!busy && _shots.length >= 2) ...[
              PillButton('Play timelapse', _play, glyph: Glyph.play),
              const SizedBox(height: Space.lg),
            ],
            if (busy)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Txt(switch ((picked?.length, selected?.length)) {
                  (0, _) => 'Pick two photos to compare.',
                  (1, _) => 'Pick one more.',
                  (_?, _) => 'Ready to compare.',
                  (_, final n) => '$n selected',
                }, TextStyles.headline),
              ),
            LayoutBuilder(
              builder: (context, c) {
                final columns = MediaQuery.textScalerOf(context).scale(10) > 13
                    ? 2
                    : 3;
                final w = (c.maxWidth - Space.sm * (columns - 1)) / columns;
                final named = <String, int>{};
                Key key(File f) {
                  final name = f.uri.pathSegments.last;
                  final nth = named.update(
                    name,
                    (n) => n + 1,
                    ifAbsent: () => 0,
                  );
                  return ValueKey((name, nth));
                }

                return Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.md,
                  children: [
                    for (final shot in _shots)
                      SizedBox(
                        key: key(shot.file),
                        width: w,
                        child: _Tile(
                          shot,
                          Fmt.shortDate(shot.at.date, today),
                          framing: _album.framing(shot.file),
                          picked:
                              picked?.contains(shot) ??
                              selected?.contains(shot),
                          onTap: () => picked != null
                              ? _pick(shot)
                              : selected != null
                              ? _select(shot)
                              : _view(shot),
                          onLongPress: picked == null
                              ? () => _select(shot)
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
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
                setState(() => _framing = null);
              }, primary: true),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _compare(BuildContext context, Meal a, Meal b, Day today) {
    final p = RepsilonTheme.of(context);
    final pair = a.at.isBefore(b.at) ? [a, b] : [b, a];
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          Space.lg + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavRow(onBack: _back),
            Txt('Compare', TextStyles.largeTitle),
            const SizedBox(height: Space.lg),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.sm,
                children: [
                  for (final shot in pair)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: Space.sm,
                          children: [
                            MealPhoto(
                              shot.file,
                              shot.at,
                              maxHeight: c.maxHeight * 0.75,
                              radius: Radii.lg,
                              label:
                                  'Progress photo, '
                                  '${Fmt.shortDate(shot.at.date, today)}',
                            ),
                            Txt(
                              Fmt.shortDate(shot.at.date, today),
                              TextStyles.headline,
                              align: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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

  /// Null outside Compare's picking and selection.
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
