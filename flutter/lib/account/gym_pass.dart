import 'dart:convert';
import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:flutter/foundation.dart';

import '../settings/store.dart';

/// The barcodes a gym pass can carry; [name] is what the pass store and
/// the scanner's channel call each one.
enum PassFormat {
  code128('Code 128', 'Letters, digits and symbols.'),
  code39('Code 39', 'Capital letters, digits, space and - . \$ / + %.'),
  ean13('EAN-13', '12 or 13 digits.'),
  qr('QR', 'Any text.'),
  pdf417('PDF417', 'Any text.');

  const PassFormat(this.label, this.takes);

  final String label;

  /// What a number in this format may hold, one sentence.
  final String takes;

  Barcode get barcode => switch (this) {
    code128 => Barcode.code128(),
    code39 => Barcode.code39(),
    ean13 => Barcode.ean13(),
    qr => Barcode.qrCode(),
    pdf417 => Barcode.pdf417(),
  };

  /// Whether it is drawn as a block rather than a row of bars.
  bool get twoD => this == qr || this == pdf417;

  bool fits(String number) => number.isNotEmpty && barcode.isValid(number);

  /// [number]'s modules as a grid, what the home-screen widget paints:
  /// [Modules.bits] holds `1` for black, row after row. A row of
  /// bars is one row; a block's module is [Modules.cell] modules high.
  Modules modules(String number) {
    final bars = [
      for (final e in barcode.make(number, width: 1000, height: 1000))
        if (e is BarcodeBar) e,
    ];
    double least(double Function(BarcodeBar) f) => bars.map(f).reduce(math.min);
    double most(double Function(BarcodeBar) f) => bars.map(f).reduce(math.max);
    final unit = least((e) => e.width);
    final unitY = twoD ? least((e) => e.height) : most((e) => e.bottom);
    final (left, top) = (least((e) => e.left), least((e) => e.top));
    final cols = ((most((e) => e.right) - left) / unit).round();
    final rows = twoD ? ((most((e) => e.bottom) - top) / unitY).round() : 1;
    final bits = List.filled(cols * rows, '0');
    for (final e in bars.where((e) => e.black)) {
      final (x0, x1) = (
        ((e.left - left) / unit).round(),
        ((e.right - left) / unit).round(),
      );
      final (y0, y1) = twoD
          ? (
              ((e.top - top) / unitY).round(),
              ((e.bottom - top) / unitY).round(),
            )
          : (0, 1);
      for (var y = y0; y < y1; y++) {
        bits.fillRange(y * cols + x0, y * cols + x1, '1');
      }
    }
    return (
      cols: cols,
      rows: rows,
      cell: twoD ? (unitY / unit).round() : 0,
      bits: bits.join(),
    );
  }

  static PassFormat? named(Object? name) =>
      name is String ? values.asNameMap()[name] : null;
}

/// A barcode's modules: [cols] across, [rows] down, each block module
/// [cell] modules high (0 for a row of bars, drawn to any height).
typedef Modules = ({int cols, int rows, int cell, String bits});

/// One pass: [id] stays the same through renames and moves, so a
/// home-screen widget and the last pass shown can point at it.
typedef GymPass = ({String id, String gym, String number, PassFormat format});

/// The id a pass gets before it is first saved.
const newPass = '';

/// The id the single pass saved before there could be several keeps.
const firstPass = '0';

/// The gym passes, in the order the user put them, in [store]:
/// `passes` is a JSON list of `{id, gym, number, format}`, and `last` the id
/// of the pass shown last. At first the one pass was the strings `gym`,
/// `number` and `format`; it reads as the first pass until the list is first
/// written, which removes them. On Android the store is its own
/// SharedPreferences file, [passFile], so a home-screen widget can read it.
/// The passes are not log events and are never synced.
final class PassStore extends ChangeNotifier {
  PassStore(this.store);

  final PrefStore store;

  List<GymPass> get passes => switch (store['passes']) {
    final String json => [
      for (final e in jsonDecode(json) as List<Object?>) ?_read(e),
    ],
    _ => [
      ?_read({
        'id': firstPass,
        'gym': store['gym'],
        'number': store['number'],
        'format': store['format'],
      }),
    ],
  };

  /// The id of [last], which changes as passes are shown.
  late final ValueNotifier<String?> lastId = ValueNotifier(last?.id);

  /// The pass shown last, else the first; null when there is none.
  GymPass? get last {
    final all = passes;
    return all.where((p) => p.id == store['last']).firstOrNull ??
        all.firstOrNull;
  }

  static GymPass? _read(Object? e) => switch (e) {
    {
      'id': final String id,
      'gym': final String gym,
      'number': final String number,
      'format': final Object? name,
    }
        when PassFormat.named(name) != null =>
      (id: id, gym: gym, number: number, format: PassFormat.named(name)!),
    _ => null,
  };

  /// Replaces the pass with [pass]'s id, or adds [pass] at the end, under
  /// an id of its own when it is [newPass].
  Future<void> save(GymPass pass) {
    final all = passes;
    if (all.any((p) => p.id == pass.id)) {
      return _write([for (final p in all) p.id == pass.id ? pass : p]);
    }
    var id = pass.id;
    if (id == newPass) {
      final ids = {for (final p in all) p.id};
      var n = DateTime.now().microsecondsSinceEpoch;
      while (ids.contains(n.toRadixString(36))) {
        n++;
      }
      id = n.toRadixString(36);
    }
    return _write([
      ...all,
      (id: id, gym: pass.gym, number: pass.number, format: pass.format),
    ]);
  }

  Future<void> remove(String id) => _write([
    for (final p in passes)
      if (p.id != id) p,
  ]);

  Future<void> move(int from, int to) {
    final all = passes;
    return _write(all..insert(to, all.removeAt(from)));
  }

  /// Marks [id] as the pass shown last.
  Future<void> shown(String id) {
    lastId.value = id;
    return store.put('last', id);
  }

  /// Reads the file again, for a `last` the lock screen's pass wrote.
  Future<void> reload() async {
    final before = passes;
    await store.reload();
    lastId.value = last?.id;
    if (!listEquals(before, passes)) notifyListeners();
  }

  Future<void> _write(List<GymPass> all) async {
    await store.put(
      'passes',
      jsonEncode([
        for (final p in all)
          {
            'id': p.id,
            'gym': p.gym,
            'number': p.number,
            'format': p.format.name,
          },
      ]),
    );
    for (final k in ['gym', 'number', 'format']) {
      await store.put(k, null);
    }
    lastId.value = last?.id;
    notifyListeners();
  }
}
