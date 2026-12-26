import 'dart:io';
import 'dart:typed_data';

import '../log/kotlin.dart';
import 'classifier.dart';
import 'nutrition.dart';

final class MemoryEntry {
  MemoryEntry(
    this.photo,
    this.label,
    this.kcalLow,
    this.kcalHigh,
    this.embedding,
  );

  final String photo;
  final String label;
  final int kcalLow;
  final int kcalHigh;
  final Float32List embedding;
}

/// The foods the user confirmed, by what their photos look like, in the
/// app-private `food-memory.bin` the Kotlin app writes: big-endian, as Java's
/// `DataOutputStream` writes it (version, count, then per photo its name and
/// label in modified UTF-8, kcal low and high, and [embeddingSize] floats).
///
/// Holds at most [cap] photos; at the cap the photo confirmed longest ago goes.
final class FoodMemory {
  FoodMemory(this.file, {this.cap = capDefault});

  static const capDefault = 1000;
  static final threshold = toFloat(0.7);
  static const neighbours = 3;
  static const agree = 3;
  static const _version = 1;

  final File file;
  final int cap;
  List<MemoryEntry>? _entries;

  /// The stored photos, oldest confirmed first.
  List<MemoryEntry> entries() => List.of(_load());

  bool has(String photo) => _load().any((e) => e.photo == photo);

  /// Stores [embedding] as [photo]'s look with its food, replacing what
  /// [photo] had.
  void remember(
    String photo,
    String label,
    int kcalLow,
    int kcalHigh,
    Float32List embedding,
  ) {
    if (embedding.length != embeddingSize) {
      throw ArgumentError(
        'embedding has ${embedding.length} floats, not $embeddingSize',
      );
    }
    final list = _load()
      ..removeWhere((e) => e.photo == photo)
      ..add(MemoryEntry(photo, label, kcalLow, kcalHigh, embedding));
    while (list.length > cap) {
      list.removeAt(0);
    }
    _save(list);
  }

  /// Drops [photos], such as a deleted meal's.
  void forget(Iterable<String> photos) {
    final gone = photos.toSet();
    final list = _load();
    final before = list.length;
    list.removeWhere((e) => gone.contains(e.photo));
    if (list.length != before) _save(list);
  }

  /// The food [embedding]'s [neighbours] nearest stored photos at cosine
  /// [threshold] or more agree on, at least [agree] of them (case aside),
  /// with the nearest such photo's spelling and kcal; null otherwise.
  Prediction? suggest(Float32List embedding) {
    final list = entries();
    final near = sortedByDescending<(MemoryEntry, double), double>([
      for (final e in list)
        if (_dot(e.embedding, embedding) case final d when d >= threshold)
          (e, d),
    ], (p) => p.$2).take(neighbours).toList();
    final votes = <String, int>{};
    for (final (e, _) in near) {
      final key = lowercase(e.label);
      votes[key] = (votes[key] ?? 0) + 1;
    }
    String? key;
    var most = 0;
    for (final MapEntry(key: k, value: v) in votes.entries) {
      if (key == null || v > most) {
        key = k;
        most = v;
      }
    }
    if (key == null || most < agree) return null;
    final (best, score) = near.firstWhere((p) => lowercase(p.$1.label) == key);
    final times = list.where((e) => lowercase(e.label) == key).length;
    return Prediction(
      best.label,
      score,
      KcalRange(
        best.kcalLow,
        best.kcalHigh < i32(best.kcalLow + 1)
            ? i32(best.kcalLow + 1)
            : best.kcalHigh,
      ),
      why: 'Logged $times ${times == 1 ? 'time' : 'times'}',
    );
  }

  /// [remembered] first, then the classifier's [guesses] without it, [k] in all.
  static List<Prediction> merge(
    Prediction? remembered,
    List<Prediction> guesses, [
    int k = 3,
  ]) => remembered == null
      ? guesses.take(k).toList()
      : [
          remembered,
          ...guesses.where((g) => !equalsIgnoreCase(g.label, remembered.label)),
        ].take(k).toList();

  List<MemoryEntry> _load() => _entries ??= () {
    try {
      return _read();
    } on Object {
      try {
        file.renameSync('${file.path}.old');
      } on FileSystemException {
        return <MemoryEntry>[];
      }
      return <MemoryEntry>[];
    }
  }();

  List<MemoryEntry> _read() {
    if (!file.existsSync()) return [];
    final r = _Reader(file.readAsBytesSync());
    if (r.int32() != _version) {
      throw const FormatException('unknown food memory version');
    }
    final count = r.int32();
    if (count < 0) throw const FormatException('negative count');
    return [
      for (var i = 0; i < count; i++)
        MemoryEntry(
          r.utf(),
          r.utf(),
          r.int32(),
          r.int32(),
          Float32List.fromList([
            for (var j = 0; j < embeddingSize; j++) r.float32(),
          ]),
        ),
    ];
  }

  void _save(List<MemoryEntry> list) {
    file.parent.createSync(recursive: true);
    final out = BytesBuilder(copy: false)
      ..add(_int32(_version))
      ..add(_int32(list.length));
    for (final e in list) {
      out
        ..add(_utf(e.photo))
        ..add(_utf(e.label))
        ..add(_int32(e.kcalLow))
        ..add(_int32(e.kcalHigh));
      final floats = ByteData(embeddingSize * 4);
      for (var j = 0; j < embeddingSize; j++) {
        final v = e.embedding[j];
        if (v.isNaN) {
          floats.setUint32(j * 4, 0x7fc00000);
        } else {
          floats.setFloat32(j * 4, v);
        }
      }
      out.add(floats.buffer.asUint8List());
    }
    final tmp = File('${file.path}.tmp')
      ..writeAsBytesSync(out.takeBytes(), flush: true);
    tmp.renameSync(file.path);
  }

  static double _dot(Float32List a, Float32List b) {
    var s = 0.0;
    for (var i = 0; i < a.length; i++) {
      s = toFloat(s + toFloat(a[i] * b[i]));
    }
    return s;
  }
}

/// Java's `String.equalsIgnoreCase`, one UTF-16 unit at a time.
bool equalsIgnoreCase(String a, String b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a.codeUnitAt(i);
    final y = b.codeUnitAt(i);
    if (x == y) continue;
    final ux = _caseOf(x, upper: true);
    final uy = _caseOf(y, upper: true);
    if (ux == uy || _caseOf(ux, upper: false) == _caseOf(uy, upper: false)) {
      continue;
    }
    return false;
  }
  return true;
}

int _caseOf(int unit, {required bool upper}) {
  final c = String.fromCharCode(unit);
  final s = upper ? c.toUpperCase() : c.toLowerCase();
  return s.length == 1 ? s.codeUnitAt(0) : unit;
}

Uint8List _int32(int v) =>
    (ByteData(4)..setInt32(0, v.toSigned(32))).buffer.asUint8List();

/// Java's modified UTF-8 with its 2-byte length (`DataOutputStream.writeUTF`).
Uint8List _utf(String s) {
  final body = <int>[];
  for (final c in s.codeUnits) {
    if (c >= 0x01 && c <= 0x7f) {
      body.add(c);
    } else if (c <= 0x7ff) {
      body.addAll([0xc0 | c >> 6, 0x80 | c & 0x3f]);
    } else {
      body.addAll([0xe0 | c >> 12, 0x80 | c >> 6 & 0x3f, 0x80 | c & 0x3f]);
    }
  }
  if (body.length > 0xffff) {
    throw FormatException('encoded string too long: ${body.length} bytes');
  }
  return Uint8List.fromList([body.length >> 8, body.length & 0xff, ...body]);
}

final class _Reader {
  _Reader(this.bytes) : data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData data;
  int at = 0;

  int int32() {
    final v = data.getInt32(at);
    at += 4;
    return v;
  }

  double float32() {
    final v = data.getFloat32(at);
    at += 4;
    return v;
  }

  /// `DataInputStream.readUTF`: throws where Java throws
  /// `UTFDataFormatException` or `EOFException`.
  String utf() {
    final length = data.getUint16(at);
    at += 2;
    final end = at + length;
    if (end > bytes.length) throw RangeError('end of file');
    final units = <int>[];
    while (at < end) {
      final a = bytes[at];
      switch (a >> 4) {
        case <= 7:
          units.add(a);
          at += 1;
        case 12 || 13:
          if (at + 2 > end) throw const FormatException('partial character');
          final b = bytes[at + 1];
          if (b & 0xc0 != 0x80) throw const FormatException('malformed');
          units.add((a & 0x1f) << 6 | b & 0x3f);
          at += 2;
        case 14:
          if (at + 3 > end) throw const FormatException('partial character');
          final b = bytes[at + 1];
          final c = bytes[at + 2];
          if (b & 0xc0 != 0x80 || c & 0xc0 != 0x80) {
            throw const FormatException('malformed');
          }
          units.add((a & 0x0f) << 12 | (b & 0x3f) << 6 | c & 0x3f);
          at += 3;
        default:
          throw const FormatException('malformed');
      }
    }
    return String.fromCharCodes(units);
  }
}
