import 'dart:convert';
import 'dart:typed_data';

import 'app_state.dart';
import 'commands.dart';
import 'events.dart';
import 'kotlin.dart';
import 'time.dart';

/// The log's bytes and their fold, as `Store.kt` keeps them, without the file.
final class Store {
  Store([List<int> bytes = const []]) {
    _bytes.add(bytes.sublist(0, bytes.lastIndexOf(0x0a) + 1));
    state = _load();
  }

  final _bytes = BytesBuilder();
  final _ended = <String>{};
  late AppState state;

  /// How often [bytes] copied the log; counted only in debug builds.
  static int copies = 0;

  List<int> get bytes {
    assert(++copies > 0);
    return _bytes.toBytes();
  }

  bool get isEmpty => _bytes.isEmpty;

  List<Entry> dispatch(Stamp now, List<Event> Function(AppState) build) {
    final events = build(state);
    if (events.isEmpty) return const [];
    var seq = state.lastSeq;
    final entries = [for (final e in events) Entry(++seq, now, e)];
    _bytes.add(
      javaUtf8([for (final e in entries) '${LogCodec.encode(e)}\n'].join()),
    );
    var reload = false;
    for (final e in entries) {
      final named = switch (e.event) {
        SetLogged(:final sessionId) ||
        SetCleared(:final sessionId) ||
        SessionEnd(:final sessionId) => sessionId,
        ProgressionEvent(:final sessionId) => sessionId,
        _ => null,
      };
      reload |= e.event is ExerciseRemap || _ended.contains(named);
      if (e.event case SessionEnd(:final sessionId)) _ended.add(sessionId);
    }
    state = reload ? _load() : entries.fold(state, (s, e) => s.apply(e));
    return entries;
  }

  List<Entry> restoreSet(LoggedSet saved) =>
      dispatch(saved.ts, (s) => Commands.restoreSet(s, saved.event));

  /// Entries count by their place in the log: a log can repeat a number.
  AppState _load() {
    final lines = logLines(_bytes.toBytes());
    final entries = <Entry>[];
    var top = lines.length;
    for (final l in lines) {
      final e = LogCodec.decode(l);
      if (e != null) entries.add(Entry(entries.length + 1, e.ts, e.event));
      if ((e?.seq ?? LogCodec.seqOf(l)) case final seq? when seq > top) {
        top = seq;
      }
    }
    if (lines.isNotEmpty && entries.isEmpty) _bytes.clear();
    _ended
      ..clear()
      ..addAll([
        for (final e in entries)
          if (e.event case SessionEnd(:final sessionId)) sessionId,
      ]);
    final folded = AppState.fold(entries);
    return entries.isEmpty ? folded : folded.copyWith(lastSeq: top);
  }
}

/// UTF-8 as Java's `String.getBytes` writes it: a lone surrogate becomes `?`.
List<int> javaUtf8(String s) {
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    final high = c >= 0xd800 && c <= 0xdbff;
    final low = c >= 0xdc00 && c <= 0xdfff;
    if (high && i + 1 < s.length) {
      final d = s.codeUnitAt(i + 1);
      if (d >= 0xdc00 && d <= 0xdfff) {
        out
          ..writeCharCode(c)
          ..writeCharCode(d);
        i++;
        continue;
      }
    }
    out.writeCharCode(high || low ? 0x3f : c);
  }
  return utf8.encode(out.toString());
}
