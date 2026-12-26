import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../food/food_log.dart';
import '../food/gallery.dart';
import '../log/time.dart';

/// The file beside `categories.json` that holds the progress photos linked
/// from the phone's gallery.
const linksFile = 'links.json';

/// The folder beside `categories.json` that holds the copies of picked
/// photos the app may not keep reading; a sub-folder, so the start-up move
/// into the gallery never takes them.
const copiesFolder = 'copies';

/// The folder beside `categories.json` that holds the app's own copy of
/// each linked photo, a sub-folder for the same reason as
/// [copiesFolder].
const linkedFolder = 'linked';

/// Whether the photo picked at [uri] is on this phone, so the app links to
/// it instead of copying it: one from the Photo Picker's local
/// provider, or from the media documents provider of the picker Android
/// falls back to, or on iOS one in the Photos library. A photo only in the
/// cloud on Android is none of these.
bool onPhone(String uri) {
  final u = Uri.parse(uri);
  return u.scheme == 'ph' ||
      u.host == 'com.android.providers.media.documents' ||
      u.host == 'media' &&
          u.pathSegments.contains('com.android.providers.media.photopicker');
}

typedef _Link = ({String uri, String name, String folder});

/// The progress photos on [inner], the gallery's, and those picked from the
/// phone's gallery: a link to each one on this phone, listed in
/// [file] and shown through the app's own copy in [shown], made from the
/// photo when it is absent or empty, and a copy in [copies] of each one the
/// app may not keep reading, such as a photo only in the cloud. A link whose
/// original is gone from the phone stays listed, as gone, and keeps its
/// copy in [shown]; only removing the link deletes that copy, and never
/// touches the original. It tells its listeners when a check changes what
/// shows.
final class LinkedShelf extends ChangeNotifier implements PhotoShelf {
  LinkedShelf(
    this.inner,
    this.gallery, {
    required this.copies,
    required this.shown,
    required this.file,
  }) {
    if (inner case final Listenable l) l.addListener(notifyListeners);
    if (!file.existsSync()) {
      _sweeps = _kept().isEmpty;
      _restore();
      return;
    }
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      _links = [
        for (final l in json['links']! as List<Object?>)
          if (l case {
            'uri': final String uri,
            'name': final String name,
            'folder': final String folder,
          })
            (uri: uri, name: name, folder: folder),
      ];
      _gone.addAll([
        for (final u in json['gone'] as List<Object?>? ?? const [])
          if (u case final String uri) uri,
      ]);
      _sweeps = json['keepStrays'] != true;
    } on Object {
      _links = [];
      _sweeps = false;
      file.renameSync(
        '${file.path}.bad-${DateTime.now().millisecondsSinceEpoch}',
      );
    }
    _follow();
    _restore();
  }

  final PhotoShelf inner;
  final Gallery gallery;
  final DirShelf copies;
  final Directory shown;
  final File file;
  var _links = <_Link>[];
  final _gone = <String>{};
  Future<void>? _checking;
  var _sweeps = true;

  File _shown(_Link l) => File(
    l.folder.isEmpty
        ? '${shown.path}/${l.name}'
        : '${shown.path}/${l.folder}/${l.name}',
  );

  /// A copy a killed app left half made. iOS adds `.part-` and six characters
  /// to the name while it writes a picture.
  static final _unfinished = RegExp(r'\.(part|raw)(\.part-\w+)?$');

  static final _entry = RegExp(r'\{[^{}]*');
  static final _field = RegExp(
    r'"(uri|name|folder)"\s*:\s*("(?:[^"\\]|\\.)*")',
  );

  List<File> _kept() => [
    if (shown.existsSync())
      for (final f in shown.listSync(recursive: true).whereType<File>())
        if (f.path.substring(shown.path.length + 1).split('/').length <= 2) f,
  ];

  /// The files of [_kept] that no link shows. A disk may find a folder by a
  /// name in another case, or with its accents stored in another way, and
  /// list it by the name it was made with, not the one its links use.
  List<File> _strays() {
    final named = {for (final l in _links) _shown(l).path};
    bool other(File f) => _links.any((l) {
      if (l.name != _place(f).name) return false;
      final shows = _shown(l);
      return shows.existsSync() &&
          FileSystemEntity.identicalSync(shows.path, f.path);
    });
    return [
      for (final f in _kept())
        if (!named.contains(f.path) && !other(f)) f,
    ];
  }

  ({String name, String folder}) _place(File f) =>
      switch (f.path.substring(shown.path.length + 1).split('/')) {
        [final folder, final name] => (name: name, folder: folder),
        final s => (name: s.last, folder: ''),
      };

  /// Points each link whose copy is elsewhere in [shown] at that copy: a
  /// [move] stopped before [_save] leaves copies in the folder they went to,
  /// where [_sweep] would delete them. Of several such links of one name none
  /// is known to be the copy's, so it gets its own.
  void _follow() {
    try {
      final lost = _links.where((l) => !_shown(l).existsSync()).toList();
      if (lost.isEmpty) return;
      final before = _links;
      for (final f in _strays()) {
        final (:name, :folder) = _place(f);
        final same = lost.where((l) => l.name == name).toList();
        if (same.isEmpty) continue;
        final one = same.length == 1 ? same.single : null;
        _links = [
          for (final l in _links)
            if (l != one) l,
          (uri: one?.uri ?? '', name: name, folder: folder),
        ];
      }
      if (_links != before) _save();
    } on Object {
      _sweeps = false;
    }
  }

  void _restore() {
    if (_sweeps) return;
    try {
      final uri = _setAside();
      _links = [
        ..._links,
        for (final f in _strays())
          if (!_unfinished.hasMatch(f.path))
            if (_place(f) case (:final name, :final folder))
              (uri: uri(folder, name), name: name, folder: folder),
      ];
      _sweeps = true;
      _save();
    } on Object {
      return;
    }
  }

  String Function(String folder, String name) _setAside() {
    final prefix = '${file.path}.bad-';
    final asides = [
      for (final f in file.parent.listSync().whereType<File>())
        if (f.path.startsWith(prefix))
          if (int.tryParse(f.path.substring(prefix.length)) case final at?)
            (at: at, file: f),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final entries = <_Link>[];
    for (final a in asides) {
      try {
        for (final e in _entry.allMatches(a.file.readAsStringSync())) {
          final fields = <String, String>{};
          for (final f in _field.allMatches(e[0]!)) {
            try {
              fields[f[1]!] = jsonDecode(f[2]!) as String;
            } on FormatException {
              continue;
            }
          }
          if (fields case {
            'uri': final uri,
            'name': final name,
            'folder': final folder,
          }) {
            entries.add((uri: uri, name: name, folder: folder));
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return (folder, name) {
      final same = entries.where((e) => e.name == name);
      final uris = {for (final e in same) e.uri};
      return same.where((e) => e.folder == folder).firstOrNull?.uri ??
          (uris.length == 1 ? uris.single : '');
    };
  }

  _Link? _linkOf(File photo) =>
      _links.where((l) => _shown(l).path == photo.path).firstOrNull;

  bool _copied(File photo) => photo.path.startsWith('${copies.dir.path}/');

  /// Whether [photo] is a link to a photo in the phone's gallery.
  bool linked(File photo) => _linkOf(photo) != null;

  /// Whether [photo] is a link with nothing to show: the app has no copy.
  bool missing(File photo) {
    final l = _linkOf(photo);
    return l != null && !stored(_shown(l));
  }

  /// Whether [photo] is a link whose original no longer opens.
  bool gone(File photo) => switch (_linkOf(photo)?.uri) {
    '' => true,
    final uri => _gone.contains(uri),
  };

  /// The links' checks that [refresh] started, done.
  Future<void> get checked => _checking ?? Future.value();

  @override
  List<Shelved> get items => [
    ...inner.items,
    ...copies.items,
    for (final l in _links) (file: _shown(l), folder: l.folder),
  ];

  @override
  List<({String name, String folder})> get unseen => inner.unseen;

  @override
  Future<void> refresh() async {
    await inner.refresh();
    _checking ??= _checkAll().whenComplete(() => _checking = null);
  }

  Future<void> _checkAll() async {
    try {
      _sweep();
      final changed = await Future.wait([for (final l in _links) _check(l)]);
      if (!changed.contains(true)) return;
      _save();
    } on Object {
      return;
    }
    notifyListeners();
  }

  void _sweep() {
    for (final f in _strays()) {
      if (_sweeps || _unfinished.hasMatch(f.path)) {
        f.deleteSync();
      }
    }
  }

  Future<bool> _check(_Link l) async {
    if (l.uri.isEmpty) return false;
    _Link? now() =>
        _links.where((k) => k.uri == l.uri && k.name == l.name).firstOrNull;
    bool opens;
    try {
      opens = await gallery.open(l.uri);
    } on Object {
      opens = false;
    }
    if (now() == null) return false;
    if (!opens) return _gone.add(l.uri);
    final changed = _gone.remove(l.uri);
    if (stored(_shown(now()!))) return changed;
    final part = File('${_shown(l).path}.copy.part')
      ..parent.createSync(recursive: true);
    try {
      await gallery.copy(l.uri, part);
      flushed(part);
    } on Object {
      return changed;
    }
    if (now() case final k? when !stored(_shown(k))) {
      part.renameSync((_shown(k)..parent.createSync(recursive: true)).path);
    } else {
      part.deleteSync();
    }
    return true;
  }

  @override
  File scratch(String name) => inner.scratch(name);

  @override
  Future<File> put(File photo, String name, String folder, Stamp at) =>
      inner.put(photo, name, folder, at);

  /// Shelves [photo], written at [scratch] from the photo picked at [uri],
  /// as [name] in [folder]: a link when [onPhone] and Android lets the app
  /// keep reading [uri], else a copy in [copies]. Returns where it shows;
  /// [photo] is gone either way.
  Future<File> keep(
    File photo,
    String name,
    String folder,
    String uri,
    Stamp at,
  ) async {
    if (!onPhone(uri) || !await gallery.hold(uri)) {
      return copies.put(photo, name, folder, at);
    }
    final l = (uri: uri, name: name, folder: folder);
    final out = _shown(l)..parent.createSync(recursive: true);
    if (out.existsSync() || linked(out)) {
      throw StateError('$name is there already');
    }
    flushed(photo.copySync('${out.path}.part')).renameSync(out.path);
    photo.deleteSync();
    _links = [..._links, l];
    _save();
    return out;
  }

  /// The photos of [photos] on [inner], neither links nor copies.
  List<File> _inner(List<File> photos) => [
    for (final f in photos)
      if (_linkOf(f) == null && !_copied(f)) f,
  ];

  /// Deletes [photos], those on [inner] first: the phone may ask the user
  /// about them, and a refusal leaves every link and copy as it was.
  @override
  Future<bool> remove(List<File> photos) async {
    final others = [
      for (final f in _inner(photos))
        if (!f.path.startsWith('${shown.path}/')) f,
    ];
    final linked = [for (final f in photos) ?_linkOf(f)];
    if (others.isNotEmpty && !await inner.remove(others)) return false;
    final gone = linked.where(_links.contains).toList();
    if (gone.isNotEmpty) {
      _links = [
        for (final l in _links)
          if (!gone.contains(l)) l,
      ];
      _save();
      for (final l in gone) {
        if (_shown(l) case final f when f.existsSync()) f.deleteSync();
      }
      for (final l in gone) {
        if (l.uri.isNotEmpty && _links.every((k) => k.uri != l.uri)) {
          _gone.remove(l.uri);
          try {
            await gallery.release(l.uri);
          } on Object {
            continue;
          }
        }
      }
    }
    final moved = linked.any(
      (l) =>
          !gone.contains(l) &&
          _links.any((k) => k.uri == l.uri && k.name == l.name),
    );
    return await copies.remove(photos.where(_copied).toList()) && !moved;
  }

  /// Moves [photos] in the order [remove] deletes them, or none when a link
  /// or a copy would take another photo's place.
  @override
  Future<bool> move(List<File> photos, String folder) async {
    final others = _inner(photos);
    final copied = photos.where(_copied).toList();
    final moving = [for (final f in photos) ?_linkOf(f)];
    bool fit() => copies.fits(copied, folder) && _fits(moving, folder);
    if (!fit()) return false;
    if (others.isNotEmpty && !await inner.move(others, folder)) return false;
    if (!fit()) return false;
    if (moving.isNotEmpty) {
      try {
        for (final l in moving) {
          final to = _moved(l, folder);
          _links = [for (final k in _links) k == l ? to : k];
        }
      } finally {
        _save();
      }
    }
    return copies.move(copied, folder);
  }

  bool _fits(List<_Link> moving, String folder) {
    final to = {for (final l in moving) l.name};
    return to.length == moving.length &&
        moving.every((l) {
          final (from, out) = (_shown(l), _shown(_in(l, folder)));
          return _links.contains(l) &&
              (from.path == out.path || !linked(out)) &&
              (!out.existsSync() ||
                  from.existsSync() &&
                      FileSystemEntity.identicalSync(from.path, out.path));
        });
  }

  _Link _in(_Link l, String folder) =>
      (uri: l.uri, name: l.name, folder: folder);

  _Link _moved(_Link l, String folder) {
    final to = _in(l, folder);
    if (_shown(l) case final f when f.existsSync()) {
      final out = _shown(to)..parent.createSync(recursive: true);
      f.renameSync(out.path);
    }
    return to;
  }

  void _save() {
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'version': 1,
          'links': [
            for (final l in _links)
              {'uri': l.uri, 'name': l.name, 'folder': l.folder},
          ],
          'gone': [
            for (final u in _gone)
              if (_links.any((l) => l.uri == u)) u,
          ],
          if (!_sweeps) 'keepStrays': true,
        }),
        flush: true,
      );
    tmp.renameSync(file.path);
  }
}
