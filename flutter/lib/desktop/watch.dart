import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'log.dart';
import 'metrics.dart';
import 'palette.dart';

typedef Exists = bool Function(String path);
typedef WatchPath = Stream<Object?> Function(String path);

bool _exists(String path) =>
    FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

Stream<Object?> _watchPath(String path) =>
    FileSystemEntity.isDirectorySync(path)
    ? Directory(path).watch()
    : File(path).watch();

String _parent(String path) => File(path).parent.path;

/// [path] if it exists, else its nearest existing folder.
String nearest(String path, [Exists exists = _exists]) {
  var at = path;
  while (!exists(at) && at != _parent(at)) {
    at = _parent(at);
  }
  return at;
}

/// The log's nearest existing folder, and the log itself once it exists:
/// Syncthing renames a temp file over the log, which drops the file's own
/// watch, and the folder may not exist yet.
List<String> logTargets(String path, [Exists exists = _exists]) => [
  nearest(_parent(path), exists),
  if (exists(path)) path,
];

/// The theme folder and the folders above it, since a theme switch replaces
/// links and files at each level.
List<String> themeTargets(String dir, [Exists exists = _exists]) {
  final ancestor = nearest(dir, exists);
  return {
    ancestor,
    _parent(ancestor),
    dir,
    '$dir/theme',
    '$dir/theme/colors.toml',
  }.where(exists).toList();
}

/// Calls [onChange] now and [debounce] after the last of each burst of
/// changes to [targets], re-arming the watch on the targets as they are
/// then, before [onChange] reads them, so a change in between still fires.
final class Watch {
  Watch(
    this.targets,
    this.onChange, {
    this.debounce = const Duration(milliseconds: 250),
    this.watch = _watchPath,
  }) {
    _fire();
  }

  final List<String> Function() targets;
  final void Function() onChange;
  final Duration debounce;
  final WatchPath watch;
  var _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;

  void _poke([Object? _]) {
    _timer?.cancel();
    _timer = Timer(debounce, _fire);
  }

  void _fire() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs = [
      for (final p in targets())
        watch(p).listen(_poke, onError: _poke, onDone: _poke),
    ];
    onChange();
  }

  void dispose() {
    _timer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
  }
}

enum LogStatus { missing, empty, ready }

typedef LogState = ({LogStatus status, Dashboard? data, DateTime? syncedAt});

const noLog = (status: LogStatus.missing, data: null, syncedAt: null);

/// The log at [path] as the dashboard shows it, read again after every
/// change. It only ever reads the folder.
final class LogFeed extends ValueNotifier<LogState> {
  LogFeed(this.path, {WatchPath watch = _watchPath}) : super(noLog) {
    _watch = Watch(() => logTargets(path), _load, watch: watch);
  }

  final String path;
  late final Watch _watch;

  void _load() {
    final file = File(path);
    try {
      final log = parseLog(
        utf8.decode(file.readAsBytesSync(), allowMalformed: true),
      );
      value = (
        status: log.empty ? LogStatus.empty : LogStatus.ready,
        data: dashboard(log),
        syncedAt: file.lastModifiedSync(),
      );
    } on FileSystemException {
      value = noLog;
    }
  }

  @override
  void dispose() {
    _watch.dispose();
    super.dispose();
  }
}

DeskTheme _read(String dir) {
  try {
    return DeskTheme.of(
      readColors(File('$dir/theme/colors.toml').readAsStringSync()),
    );
  } on IOException {
    return DeskTheme.of(const {});
  } on FormatException {
    return DeskTheme.of(const {});
  }
}

/// The Omarchy theme under [dir] (`theme/colors.toml`), read again after
/// every change.
final class ThemeFeed extends ValueNotifier<DeskTheme> {
  ThemeFeed(this.dir, {WatchPath watch = _watchPath}) : super(_read(dir)) {
    _watch = Watch(
      () => themeTargets(dir),
      () {
        final next = _read(dir);
        if (!mapEquals(next.colors, value.colors) ||
            next.light != value.light) {
          value = next;
        }
      },
      debounce: const Duration(milliseconds: 80),
      watch: watch,
    );
  }

  final String dir;
  late final Watch _watch;

  @override
  void dispose() {
    _watch.dispose();
    super.dispose();
  }
}
