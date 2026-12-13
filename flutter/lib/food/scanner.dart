import 'package:flutter/services.dart';

sealed class ScanResult {
  const ScanResult();
}

final class ScanCode extends ScanResult {
  const ScanCode(this.digits);

  final String digits;

  @override
  bool operator ==(Object other) => other is ScanCode && other.digits == digits;

  @override
  int get hashCode => digits.hashCode;
}

final class ScanCancelled extends ScanResult {
  const ScanCancelled();
}

/// Play services could not open the scanner: missing, out of date, or still
/// downloading it.
final class ScanCannotStart extends ScanResult {
  const ScanCannotStart();
}

/// Google's code scanner, which reads the code in Play services' own screen,
/// so the app needs no camera permission (`BarcodeScanner.kt`).
abstract final class Scanner {
  static const channel = MethodChannel('dev.gzclp.tracker/barcode');

  static Future<ScanResult> scan() async {
    try {
      final r = await channel.invokeMapMethod<String, Object?>('scan');
      if (r == null) return const ScanCancelled();
      return ScanCode(
        digits(r['raw'] as String? ?? '', upcE: r['upcE'] == true),
      );
    } on PlatformException {
      return const ScanCannotStart();
    } on MissingPluginException {
      return const ScanCannotStart();
    }
  }

  /// The digits Open Food Facts files [raw] under: a UPC-E code is the short
  /// form of the UPC-A one it knows.
  static String digits(String raw, {required bool upcE}) =>
      upcE && raw.length == 8 && RegExp(r'^[0-9]{8}$').hasMatch(raw)
      ? upcA(raw)
      : raw;

  /// Expands the 8-digit UPC-E [e] (number system, six digits, check digit)
  /// to its 12-digit UPC-A.
  static String upcA(String e) {
    final d = e.substring(1, 7);
    final body = switch (d[5]) {
      '0' ||
      '1' ||
      '2' => '${d.substring(0, 2)}${d[5]}0000${d.substring(2, 5)}',
      '3' => '${d.substring(0, 3)}00000${d.substring(3, 5)}',
      '4' => '${d.substring(0, 4)}00000${d[4]}',
      _ => '${d.substring(0, 5)}0000${d[5]}',
    };
    return '${e[0]}$body${e[7]}';
  }
}
