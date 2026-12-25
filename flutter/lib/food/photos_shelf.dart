import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../log/streak.dart';
import '../log/time.dart';
import 'food_log.dart';
import 'gallery.dart';

typedef _Kept = ({String name, String folder});

String _name(File f) => f.uri.pathSegments.last;

bool _same(File a, File b) =>
    a.lengthSync() == b.lengthSync() &&
    listEquals(a.readAsBytesSync(), b.readAsBytesSync());

/// A [PhotoShelf] in the iPhone's Photos library: the albums of [root], and
/// with [deep] an album per folder under it. Every photo is written to
/// [app] first, and its file there is deleted only once the asset made from
/// it exports the same bytes under the same name, so a stop at any point
/// leaves the photo in [app], in Photos or in both, and the next try goes on
/// from there. Without full access to Photos, [app] is the shelf. Each
/// asset is kept in [app]'s `photos.json` by its identifier, so it stays on
/// the shelf when the user renames or deletes its album.
final class PhotosShelf extends ChangeNotifier implements PhotoShelf {
  PhotosShelf(this.gallery, this.root, this.app, {this.deep = false}) {
    if (!_file.existsSync()) return;
    try {
      final json = jsonDecode(_file.readAsStringSync()) as Map<String, Object?>;
      for (final MapEntry(:key, :value) in json.entries) {
        if (value case {
          'name': final String name,
          'folder': final String folder,
        }) {
          (value['away'] == true ? _away : _index)[key] = (
            name: name,
            folder: folder,
          );
        }
      }
    } on Object {
      _index.clear();
      _away.clear();
      _file.renameSync(
        '${_file.path}.bad-${DateTime.now().millisecondsSinceEpoch}',
      );
    }
  }

  final Gallery gallery;
  final String root;
  final DirShelf app;
  final bool deep;

  late final _file = File('${app.dir.path}/photos.json');

  /// The assets this shelf has shown, by URI.
  final _index = <String, _Kept>{};

  /// The assets Photos stopped listing, as it does for one the user hides or
  /// deletes there, so each is back on the shelf when Photos lists it again.
  final _away = <String, _Kept>{};
  var _all = <GalleryItem>[];

  /// The asset each photo went into, by its path in [app], from its read back
  /// on. The file there goes a little later, with its batch.
  final _went = <String, String>{};

  /// The assets whose readable copy is on this phone, by URI.
  final _ready = <String>{};

  /// Names Photos holds with other bytes: both stay, and neither is touched.
  final _conflicts = <String>{};

  bool? _full;
  var _unasked = false;

  /// Whether [_all] is every asset, so a name it lacks can be inserted.
  var _listed = false;
  var _settling = false;
  var _again = false;
  Future<void> _last = Future.value();

  /// Whether new photos go into Photos; null until Photos was first listed.
  bool? get inPhotos => _full;

  /// Whether iOS was never asked for access to Photos.
  bool get unasked => _unasked;

  /// Whether photos wait in [app] for iOS to be asked.
  bool get waiting =>
      _unasked && app.items.any((s) => mealTime(_name(s.file)) != null);

  /// The [unseen] photos that need access to Photos to show.
  List<({String name, String folder})> get hidden =>
      _full == false ? unseen : const [];

  /// Whether [photo] is in Photos, so iOS asks the user before it is deleted.
  bool holds(File photo) => _assetOf(photo) != null;

  GalleryItem? _assetOf(File photo) {
    final uri = _went[app.now(photo).path];
    return _all.where((i) => i.path == photo.path || i.uri == uri).firstOrNull;
  }

  /// [photo] where it is now: where it moved to in [app], and in Photos once
  /// its file in [app] is gone.
  File current(File photo) {
    if (photo.existsSync()) return photo;
    final own = app.now(photo);
    if (own.existsSync()) return own;
    return switch (_assetOf(photo)) {
      final i? => File(i.path),
      null => photo,
    };
  }

  /// Runs [run] while no photo moves, so every path it reads stays.
  Future<T> still<T>(Future<T> Function() run) => _locked(run);

  String _folder(String folder) =>
      folder == root ? '' : folder.substring(root.length + 1);

  String _under(String folder) => folder.isEmpty ? root : '$root/$folder';

  bool _mine(File f) => f.path.startsWith('${app.dir.path}/') && f.existsSync();

  @override
  List<Shelved> get items {
    final own = app.items;
    final named = <String, List<File>>{};
    for (final s in own) {
      (named[_name(s.file)] ??= []).add(s.file);
    }
    return [
      ...own,
      for (final i in _all)
        if (_ready.contains(i.uri))
          if (File(i.path) case final f
              when !(named[i.name] ?? const []).any(
                (own) => _went[own.path] == i.uri || _twin(f, own),
              ))
            (file: f, folder: _folder(i.folder)),
    ];
  }

  bool _twin(File a, File b) {
    try {
      return _same(a, b);
    } on FileSystemException {
      return false;
    }
  }

  @override
  List<({String name, String folder})> get unseen {
    final own = {for (final s in app.items) _name(s.file)};
    return [
      for (final (:name, :folder)
          in _full == true
              ? [
                  for (final i in _all)
                    if (!_ready.contains(i.uri))
                      (name: i.name, folder: i.folder),
                ]
              : _index.values)
        if (!own.contains(name)) (name: name, folder: _folder(folder)),
    ];
  }

  Future<T> _locked<T>(Future<T> Function() run) {
    final next = _last.then((_) => run());
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Lists Photos again, for at most 3 s, then moves what [app] still holds
  /// and downloads what only iCloud has, both on their own.
  @override
  Future<void> refresh() async {
    var late = false;
    await _locked(_read)
        .then((_) {}, onError: (_) {})
        .whenComplete(() {
          if (late) notifyListeners();
          _settle();
        })
        .timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            late = true;
          },
        );
  }

  Future<void> _read() async {
    _listed = false;
    final access = await gallery.access();
    _unasked = access == GalleryAccess.unasked;
    if (access != GalleryAccess.full) {
      _full = false;
      _all = [];
      return;
    }
    if (_full != true) _full = null;
    _all = await gallery.list(
      root,
      deep: deep,
      known: {
        for (final MapEntry(:key, :value) in [
          ..._away.entries,
          ..._index.entries,
        ])
          key: value.folder,
      },
    );
    _full = true;
    _listed = true;
    _ready
      ..clear()
      ..addAll([
        for (final i in _all)
          if (File(i.path).existsSync()) i.uri,
      ]);
    if (_all.isEmpty) return;
    final now = {for (final i in _all) i.uri: (name: i.name, folder: i.folder)};
    if (mapEquals(now, _index)) return;
    _away
      ..addAll(_index)
      ..removeWhere((uri, _) => now.containsKey(uri));
    _index
      ..clear()
      ..addAll(now);
    _save();
  }

  void _save() {
    app.dir.createSync(recursive: true);
    File('${_file.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          for (final MapEntry(:key, :value) in _index.entries)
            key: {'name': value.name, 'folder': value.folder},
          for (final MapEntry(:key, :value) in _away.entries)
            key: {'name': value.name, 'folder': value.folder, 'away': true},
        }),
        flush: true,
      )
      ..renameSync(_file.path);
  }

  void _settle() {
    _again = true;
    if (_settling) return;
    _settling = true;
    unawaited(_work().whenComplete(() => _settling = false));
  }

  Future<void> _work() async {
    while (_again) {
      _again = false;
      final moved = <File>[];
      for (final s in app.items) {
        final name = _name(s.file);
        if (_full != true) break;
        if (mealTime(name) == null || _conflicts.contains(name)) continue;
        try {
          if (await _locked(() => _store(s)) != null) moved.add(s.file);
        } on Object {
          continue;
        }
        if (moved.length == _batch) await _drop(moved);
      }
      await _drop(moved);
      final waiting = [
        for (final i in _all)
          if (!_ready.contains(i.uri)) i.uri,
      ];
      for (var i = 0; i < waiting.length; i += 8) {
        await Future.wait(waiting.skip(i).take(8).map(_download));
        notifyListeners();
      }
    }
  }

  static const _batch = 24;

  /// Deletes [moved] from [app] and tells the listeners at once, so no page
  /// is left with the path of a deleted file. A file stays unless Photos still
  /// has its photo, with the bytes the file has now.
  Future<void> _drop(List<File> moved) async {
    if (moved.isEmpty) return;
    try {
      await _locked(() async {
        if (await gallery.access() != GalleryAccess.full) return;
        final there = [
          for (final f in moved)
            if (_assetOf(f) case final i? when await gallery.open(i.uri))
              (own: f, back: File(i.path)),
        ];
        for (final (:own, :back) in there) {
          if (_twin(back, own)) app.drop(own);
        }
      });
    } on Object {
      // The files stay, and the next refresh takes them up again.
    }
    moved.clear();
    notifyListeners();
  }

  Future<void> _download(String uri) async {
    try {
      await gallery.fetch(uri);
      _ready.add(uri);
    } on Object {
      return;
    }
  }

  /// Puts [s] into Photos and returns its readable copy once that reads back
  /// the same, or null; either way its file stays in [app].
  Future<File?> _store(Shelved s) async {
    final name = _name(s.file);
    if (!s.file.existsSync()) return null;
    GalleryItem? named() => _all.where((i) => i.name == name).firstOrNull;
    if (named() == null && !_listed) await _read();
    if (_full != true) return null;
    var item = named();
    if (item == null) {
      _listed = false;
      item = await gallery.insert(
        s.file,
        name,
        _under(s.folder),
        mealTime(name)!,
      );
      _all = [..._all, item];
      _index[item.uri] = (name: item.name, folder: item.folder);
      _listed = true;
      _save();
    }
    final back = await gallery.fetch(item.uri);
    if (_name(back) != name || !_same(back, s.file)) {
      _conflicts.add(name);
      return null;
    }
    _ready.add(item.uri);
    _went[s.file.path] = item.uri;
    return back;
  }

  @override
  File scratch(String name) => app.scratch(name);

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) async {
    final own = await app.put(photo, name, folder, at);
    _went.remove(own.path);
    if (mealTime(name) == null) return own;
    try {
      final before = _full;
      final access = await gallery.ask(settings: false);
      _unasked = false;
      if (access != GalleryAccess.full) return own;
      var late = false;
      final stored =
          _locked(() async {
            final back = await _store((file: own, folder: folder));
            if (back == null || !_twin(back, own)) return null;
            app.drop(own);
            return back;
          }).whenComplete(() {
            if (late) notifyListeners();
            if (before != true) _settle();
          });
      return await stored.timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              late = true;
              return null;
            },
          ) ??
          own;
    } on Object {
      return own;
    }
  }

  /// The files of [photos] in [app] and the assets behind them, a file's own
  /// asset included while both hold it; [all] when every photo was found.
  /// Another photo's asset is never among them, even one of the same name.
  Future<({List<File> own, Set<String> uris, bool all})> _behind(
    List<File> photos,
  ) async {
    final (own, uris) = (<File>[], <String>{});
    var all = true;
    for (final path in {for (final f in photos) current(f).path}) {
      final f = File(path);
      if (_mine(f)) {
        own.add(f);
        for (final i in _all.where((i) => i.name == _name(f)).toList()) {
          if (!_ready.contains(i.uri)) await _download(i.uri);
          if (_twin(File(i.path), f)) uris.add(i.uri);
        }
      } else if (_assetOf(f) case final i?) {
        uris.add(i.uri);
      } else {
        all = false;
      }
    }
    return (own: own, uris: uris, all: all);
  }

  /// Whether it is known which photos are in Photos, so an edit of a whole
  /// group reaches all of them: lists Photos unless the last list stands.
  /// False when that fails or takes over 10 s.
  Future<bool> known() =>
      _locked(() async {
            if (!_listed) await _read();
            return true;
          })
          .onError((_, _) => false)
          .timeout(const Duration(seconds: 10), onTimeout: () => false);

  @override
  Future<bool> remove(List<File> photos) => _locked(() async {
    if (!_listed) await _read();
    final (:own, :uris, :all) = await _behind(photos);
    if (!await gallery.delete([...uris])) return false;
    await app.remove(own);
    _went.removeWhere((path, uri) {
      if (uris.contains(uri)) app.forget(File(path));
      return uris.contains(uri);
    });
    if (uris.isNotEmpty) {
      _all = [
        for (final i in _all)
          if (!uris.contains(i.uri)) i,
      ];
      _index.removeWhere((uri, _) => uris.contains(uri));
      _save();
    }
    return all;
  });

  /// Also false, with nothing moved, when another photo of the same name is in
  /// the way.
  @override
  Future<bool> move(List<File> photos, String folder) => _locked(() async {
    if (!_listed) await _read();
    final (:own, :uris, :all) = await _behind(photos);
    if (!app.fits(own, folder)) return false;
    if (!await gallery.move([...uris], _under(folder))) return false;
    if (!await app.move(own, folder)) return false;
    for (final f in own) {
      final uri = _went.remove(f.path);
      final to = app.now(f).path;
      uri == null ? _went.remove(to) : _went[to] = uri;
    }
    if (uris.isNotEmpty) await _read();
    return all;
  });
}
