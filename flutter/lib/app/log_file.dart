import 'dart:io';

import 'package:flutter/services.dart';

import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/store.dart';
import '../log/time.dart';

/// The log's name, in the app's files and in the sync folder.
const logName = 'gzclp-log.jsonl';

/// Why a restore or a sync wrote nothing, in the words Settings shows.
final class Refused implements Exception {
  const Refused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What [e] says to the user, as Kotlin's `e.message ?: e.javaClass.simpleName`.
String messageOf(Exception e) => switch (e) {
  Refused(:final message) ||
  PlatformException(:final String message) ||
  MissingPluginException(:final String message) => message,
  PlatformException(:final code) => code,
  _ => '$e',
};

/// What a restore writes for the folder's log [folder] (`Store.restore`):
/// its text as Kotlin reads it, ending in a newline, and how many entries
/// it holds. A log with no program in it is refused.
({List<int> bytes, int entries}) restored(List<int> folder) {
  final text = readLogText(folder);
  final entries = [
    for (final l in kotlinLines(text))
      if (!isBlank(l)) ?LogCodec.decode(l),
  ];
  if (!entries.any((e) => e.event is ProgramStart)) {
    throw const Refused('No program found in that log');
  }
  return (
    bytes: javaUtf8(text.endsWith('\n') ? text : '$text\n'),
    entries: entries.length,
  );
}

/// The log on disk, as `log/Store.kt` keeps it: lines are only appended,
/// and an append counts once it is synced to the disk.
final class LogFile {
  LogFile(this.file);

  final File file;

  /// The log read and folded. A crash mid-append can leave a partial last
  /// line: it is cut from the file, so the next append starts clean. A log
  /// no line of which decodes, from an older schema, is set aside as `.old`
  /// and reads as nothing, so new seq numbers never collide with it.
  Future<Store> open() async {
    final bytes = await this.bytes();
    final whole = bytes.lastIndexOf(0x0a) + 1;
    if (whole < bytes.length) {
      await _write(file, FileMode.append, (f) => f.truncate(whole));
    }
    final store = Store(bytes);
    if (whole > 0 && store.bytes.isEmpty) {
      await file.rename('${file.path}.old');
    }
    return store;
  }

  Future<void> append(List<int> bytes) =>
      _write(file, FileMode.append, (f) => f.writeFrom(bytes));

  /// The log's bytes; none while it does not exist.
  Future<Uint8List> bytes() async {
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return Uint8List(0);
    }
  }

  /// Replaces the log with the [restored] bytes of the folder's log, keeping
  /// the log it replaces as `.replaced-` and [now], with a suffix on a clash,
  /// so a second restore in the same second keeps the first one's log too.
  /// Returns the entries read.
  Future<int> restore(List<int> folder, Stamp now) async {
    final (:bytes, :entries) = restored(folder);
    final tmp = File('${file.path}.restore');
    await _write(tmp, FileMode.write, (f) => f.writeFrom(bytes));
    if (await file.exists() && await file.length() > 0) {
      await file.copy(await _replaced(now));
    }
    await tmp.rename(file.path);
    return entries;
  }

  Future<String> _replaced(Stamp now) async {
    String two(int n) => '$n'.padLeft(2, '0');
    final d = now.date;
    final stamp =
        '${'${d.year}'.padLeft(4, '0')}${two(d.month)}${two(d.day)}'
        'T${two(now.hour)}${two(now.minute)}${two(now.second)}';
    for (var i = 1; ; i++) {
      final path = '${file.path}.replaced-$stamp${i > 1 ? '-$i' : ''}';
      if (!await File(path).exists()) return path;
    }
  }

  static Future<void> _write(
    File f,
    FileMode mode,
    Future<void> Function(RandomAccessFile) write,
  ) async {
    final raf = await f.open(mode: mode);
    try {
      await write(raf);
      await raf.flush();
    } finally {
      await raf.close();
    }
  }
}
