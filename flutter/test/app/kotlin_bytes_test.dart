import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';

import 'fakes.dart';

/// Kotlin's script logs (`test/fixtures/scripts`) appended again line by line
/// through the model, each run of lines that share a time as one tap at that
/// time, with a restart a third of the way in: the file must come out as
/// Kotlin wrote it. Taps stamped before the line ahead of them (an undo puts
/// a set back at its first time; Finish workout ends at the last set's time)
/// go through the same path.
void main() {
  final scripts = [
    for (final f in Directory(
      'test/fixtures/scripts',
    ).listSync().whereType<File>())
      if (f.path.endsWith('.jsonl')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));

  test('the model writes the bytes Kotlin wrote', () async {
    final root = await Directory.systemTemp.createTemp('kotlin-bytes');
    addTearDown(() => root.delete(recursive: true));
    var backwards = 0;
    final wrong = <String>[];
    for (final script in scripts) {
      final kotlin = script.readAsBytesSync();
      final entries = [for (final l in logLines(kotlin)) LogCodec.decode(l)!];
      final taps = <(Stamp, List<Event>)>[];
      for (final (i, e) in entries.indexed) {
        if (i > 0 && e.event is SetLogged && e.ts.isBefore(entries[i - 1].ts)) {
          backwards++;
        }
        if (taps.isNotEmpty && taps.last.$1 == e.ts) {
          taps.last.$2.add(e.event);
        } else {
          taps.add((e.ts, [e.event]));
        }
      }
      final dir = await Directory(
        '${root.path}/${script.uri.pathSegments.last}',
      ).create();
      var model = await openModel(dir, Clock(taps.first.$1));
      for (final (i, (at, events)) in taps.indexed) {
        if (i == taps.length ~/ 3) model = await openModel(dir, Clock(at));
        await model.apply(events, at: at);
      }
      final mine = File('${dir.path}/$logName').readAsBytesSync();
      if (!_same(mine, kotlin)) wrong.add(script.path);
    }
    expect(wrong, isEmpty);
    expect(scripts, hasLength(200));
    expect(backwards, greaterThan(50), reason: 'sets put back by an undo');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
