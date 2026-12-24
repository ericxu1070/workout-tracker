import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

sealed class ScanResult {
  const ScanResult();
}

/// The code read: for food, the digits Open Food Facts knows; for any
/// other scan, the raw text in the [format] the scanner named.
final class ScanCode extends ScanResult {
  const ScanCode(this.digits, [this.format]);

  final String digits;
  final String? format;

  @override
  bool operator ==(Object other) =>
      other is ScanCode && other.digits == digits && other.format == format;

  @override
  int get hashCode => Object.hash(digits, format);
}

final class ScanCancelled extends ScanResult {
  const ScanCancelled();
}

/// The scanner could not open: on Android, Play services is missing, out of
/// date, or still downloading it; on iOS, the camera is missing or not
/// allowed.
final class ScanCannotStart extends ScanResult {
  const ScanCannotStart();
}

/// The phone's code scanner: on Android Google's, in Play services' own
/// screen, which needs no camera permission (`BarcodeScanner.kt`), and on
/// iOS a page over the camera (`BarcodeScanner.swift`).
abstract final class Scanner {
  static const channel = MethodChannel('dev.gzclp.tracker/barcode');

  /// A food barcode (EAN and UPC), or with [formats] one of those instead,
  /// named as `BarcodeScanner.kt` names them.
  static Future<ScanResult> scan([List<String>? formats]) async {
    try {
      final r = await channel.invokeMapMethod<String, Object?>('scan', formats);
      if (r == null) return const ScanCancelled();
      final raw = r['raw'] as String? ?? '';
      return formats == null
          ? ScanCode(digits(raw, upcE: r['upcE'] == true))
          : ScanCode(raw, r['format'] as String?);
    } on PlatformException catch (e) {
      debugPrint('Scanner could not start: ${e.code} ${e.message}');
      return const ScanCannotStart();
    } on MissingPluginException catch (e) {
      debugPrint('Scanner could not start: $e');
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
