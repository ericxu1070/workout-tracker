import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/deleted.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/remap.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';

import 'digest.dart';

const _logs = 'test/fixtures/logs';
final _year = File('$_logs/play-log.jsonl').readAsBytesSync();

/// The log's lines as they were cut: every byte copied, then one pattern for
/// all three line ends.
List<String> _cut(List<int> bytes) => [
  for (final l in readLogText([
    ...bytes.take(bytes.lastIndexOf(0x0a) + 1),
  ]).split(RegExp('\r\n|\n|\r')))
    if (!isBlank(l)) l,
];

/// The state one event at a time, each on maps of its own.
AppState _oneByOne(List<String> lines) {
  final all = [for (final l in lines) ?LogCodec.decode(l)];
  final builtins = AppState.fold(all).builtins;
  return withoutDeleted(remapped(all, builtins))
      .fold(AppState(builtins: builtins), (s, e) => s.apply(e));
}

/// Bytes that count how many of them are read one at a time.
final class _Counted extends ListBase<int> {
  _Counted(this._bytes);

  final Uint8List _bytes;
  var reads = 0;

  @override
  int get length => _bytes.length;

  @override
  set length(int _) => throw UnsupportedError('fixed');

  @override
  int operator [](int i) {
    reads++;
    return _bytes[i];
  }

  @override
  void operator []=(int i, int v) => throw UnsupportedError('fixed');

  @override
  int lastIndexOf(Object? element, [int? start]) =>
      _bytes.lastIndexOf(element! as int);

  @override
  List<int> sublist(int start, [int? end]) => _bytes.sublist(start, end);
}

/// [log] with one to four things wrong: bytes changed, lost or twice there, a
/// line half written, and the marks that end or break lines.
Uint8List _damaged(Uint8List log, math.Random r) {
  final b = [...log];
  for (var n = 1 + r.nextInt(4); n > 0; n--) {
    final i = r.nextInt(b.length);
    final to = math.min(b.length, i + 1 + r.nextInt(300));
    switch (r.nextInt(6)) {
      case 0:
        b[i] = r.nextInt(256);
      case 1:
        b.removeRange(i, to);
      case 2:
        b.insertAll(i, b.sublist(i, to));
      case 3:
        b.length = math.max(i, b.length - 5000);
      case 4:
        b.insertAll(
          i,
          const [
            [0x0d],
            [0x0a],
            [0x0d, 0x0a],
            [0xef, 0xbb, 0xbf],
            [0xed, 0xa0, 0x80],
            [0xe2, 0x80, 0xa8],
          ][r.nextInt(6)],
        );
      case 5:
        for (var j = b.indexOf(0x0a, i); j >= 0 && j < to;) {
          b.insert(j, 0x0d);
          j = b.indexOf(0x0a, j + 2);
        }
    }
  }
  return Uint8List.fromList(b);
}

void main() {
  const today = Day(2026, 12, 16);

  void same(String why, Uint8List log) {
    final lines = _cut(log);
    expect(logLines(log), lines, reason: why);
    final store = Store(log);
    expect(
      stateDigest(store.state, today),
      stateDigest(
        _oneByOne(lines).copyWith(lastSeq: store.state.lastSeq),
        today,
      ),
      reason: why,
    );
    expect(
      store.bytes,
      store.state.lastSeq == 0
          ? anything
          : log.sublist(0, log.lastIndexOf(0x0a) + 1),
      reason: why,
    );
  }

  test('a log loads as it did line by line and copy by copy', () {
    for (final f in Directory(_logs).listSync().whereType<File>()) {
      if (f.path.endsWith('.jsonl')) same(f.path, f.readAsBytesSync());
    }
  });

  test('and so does a damaged one', () {
    final golden = File('$_logs/golden-log.jsonl').readAsBytesSync();
    final r = math.Random(7);
    for (var i = 0; i < 40; i++) {
      same('year, damage $i', _damaged(_year, r));
      same('golden, damage $i', _damaged(golden, r));
    }
  });

  test('loading a year reads no byte alone, and copies a map a few times, not '
      'once for each thing logged', () {
    final bytes = _Counted(_year);
    AppState.copies = 0;
    final state = Store(bytes).state;
    expect(bytes.reads, 0);
    final logged =
        state.water.length +
        state.bodyWeights.length +
        state.cardio.length +
        state.stretches.length +
        state.foodEstimates.length +
        state.oneOffs.length;
    expect(logged, greaterThan(1000));
    expect(AppState.copies, lessThan(20));
  });
}
