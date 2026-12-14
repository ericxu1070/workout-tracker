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

  static PassFormat? named(Object? name) =>
      name is String ? values.asNameMap()[name] : null;
}

typedef GymPass = ({String gym, String number, PassFormat format});

/// The one gym pass, in [store]: `gym`, `number` and `format` (a
/// [PassFormat.name]), all strings. On Android the store is its own
/// SharedPreferences file, [passFile], so a home-screen widget can read it
/// (ADR 55). It is not a log event and is never synced.
final class PassStore extends ChangeNotifier {
  PassStore(this.store);

  final PrefStore store;

  GymPass? get pass {
    final gym = store['gym'];
    final number = store['number'];
    final format = PassFormat.named(store['format']);
    if (gym is! String || number is! String || format == null) return null;
    return (gym: gym, number: number, format: format);
  }

  Future<void> save(GymPass? pass) async {
    await store.put('gym', pass?.gym);
    await store.put('number', pass?.number);
    await store.put('format', pass?.format.name);
    notifyListeners();
  }
}
