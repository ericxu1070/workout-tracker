import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../log/exact.dart';
import '../log/json.dart';
import '../log/kotlin.dart';

/// A packaged food found by its barcode: calories for one serving of
/// [serving] (such as "30 g", or "100 g" when no serving is given).
final class Product {
  const Product(this.barcode, this.name, this.brand, this.kcal, this.serving);

  final String barcode;
  final String name;
  final String? brand;
  final int kcal;
  final String serving;

  @override
  bool operator ==(Object other) =>
      other is Product &&
      other.barcode == barcode &&
      other.name == name &&
      other.brand == brand &&
      other.kcal == kcal &&
      other.serving == serving;

  @override
  int get hashCode => Object.hash(barcode, name, brand, kcal, serving);

  @override
  String toString() => 'Product($barcode, $name, $brand, $kcal, $serving)';
}

sealed class Lookup {
  const Lookup();
}

final class Found extends Lookup {
  const Found(this.product);

  final Product product;

  @override
  bool operator ==(Object other) => other is Found && other.product == product;

  @override
  int get hashCode => product.hashCode;

  @override
  String toString() => 'Found($product)';
}

/// Open Food Facts knows no product with this barcode.
final class NotFound extends Lookup {
  const NotFound();
}

/// The product has no calorie count that makes sense.
final class NoCalories extends Lookup {
  const NoCalories();
}

/// No network, or it timed out.
final class Offline extends Lookup {
  const Offline();
}

/// Any other answer: a server error, or not the JSON asked for.
final class Failed extends Lookup {
  const Failed();
}

/// Looks barcodes up on Open Food Facts (ODbL). Only the barcode's digits
/// leave the phone, under a User-Agent of the app's ID and version; every field of the answer is
/// checked here, so the app only sees a [Product] whose numbers make sense.
abstract final class OpenFoodFacts {
  static const _fields =
      'product_name,generic_name,brands,nutriments,serving_size,serving_quantity';
  static const _timeout = Duration(seconds: 10);
  static const _maxPer100g = 950.0;
  static const _maxPerServing = 3000.0;
  static const kjPerKcal = 4.184;

  /// A product's answer is a few kB; one past this is never read whole.
  static const maxBody = 1 << 20;

  /// 8 to 14 digits: EAN-8, UPC-A, EAN-13 or GTIN-14.
  static bool valid(String barcode) =>
      barcode.length >= 8 &&
      barcode.length <= 14 &&
      barcode.codeUnits.every((c) => c >= 0x30 && c <= 0x39);

  static String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'iOS' : 'Android';

  /// Looks [barcode] up; [app], its ID and version, goes into the User-Agent
  /// with the platform.
  static Future<Lookup> lookup(String barcode, String app) async {
    if (!valid(barcode)) return const NotFound();
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client
          .getUrl(
            Uri.parse(
              'https://world.openfoodfacts.org/api/v2/product/$barcode.json?fields=$_fields',
            ),
          )
          .timeout(_timeout);
      request.headers
        ..set(HttpHeaders.userAgentHeader, '$app ($_platform)')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_timeout);
      return await answer(
        response.statusCode,
        response.timeout(_timeout),
        barcode,
      );
    } on IOException {
      return const Offline();
    } on TimeoutException {
      return const Offline();
    } finally {
      client.close(force: true);
    }
  }

  /// What an answer of HTTP [code] with [body] says about [barcode]; a body
  /// past [maxBody] bytes is not a product.
  static Future<Lookup> answer(
    int code,
    Stream<List<int>>? body,
    String barcode,
  ) async {
    final bytes = <int>[];
    if (body != null) {
      await for (final chunk in body) {
        bytes.addAll(chunk);
        if (bytes.length > maxBody) break;
      }
    }
    if (code == 404) return const NotFound();
    if (code != 200 || bytes.length > maxBody) return const Failed();
    return parse(readLogText(bytes), barcode);
  }

  /// Reads an Open Food Facts v2 product answer for [barcode]: kcal per
  /// serving, else per 100 g times the serving's grams, else per 100 g with
  /// "100 g" as the serving; kJ converted. A serving count off the 100 g
  /// count by over half, or any count past the limits, is dropped as a typo.
  static Lookup parse(String body, String barcode) {
    final JsonObject root;
    try {
      if (parseJson(body) case final JsonObject o) {
        root = o;
      } else {
        return const Failed();
      }
    } on Object {
      return const Failed();
    }
    if (_int(root.fields['status']) != 1) return const NotFound();
    final product = root.fields['product'];
    if (product is! JsonObject) return const NotFound();
    final first = _text(product, 'brands')?.split(',').first;
    final brand = first == null || trim(first).isEmpty ? null : trim(first);
    final name =
        _text(product, 'product_name') ??
        _text(product, 'generic_name') ??
        brand;
    if (name == null) return const NotFound();
    final n = product.fields['nutriments'];
    if (n is! JsonObject) return const NoCalories();
    final per100 = switch (_kcal(n, '_100g')) {
      final v? when v.toDouble() >= 0 && v.toDouble() <= _maxPer100g => v,
      _ => null,
    };
    final grams = switch (_number(product, 'serving_quantity')) {
      final g? when g > 0 && g <= 2000 => g,
      _ => null,
    };
    final fromGrams = per100 == null || grams == null
        ? null
        : per100 * Exact.of(grams) / Exact.int(100);
    final perServing = switch (_kcal(n, '_serving')) {
      final s?
          when s.toDouble() >= 0 &&
              s.toDouble() <= _maxPerServing &&
              (fromGrams == null ||
                  (s - fromGrams).toDouble().abs() <=
                      math.max(20.0, s.toDouble() / 2)) =>
        s,
      _ => null,
    };
    final serving = _text(product, 'serving_size');
    if (perServing != null) {
      return Found(
        Product(
          barcode,
          name,
          brand,
          perServing.round(),
          serving ?? (grams == null ? '1 serving' : '${_grams(grams)} g'),
        ),
      );
    }
    if (fromGrams != null &&
        grams != null &&
        fromGrams.toDouble() <= _maxPerServing) {
      return Found(
        Product(
          barcode,
          name,
          brand,
          fromGrams.round(),
          serving ?? '${_grams(grams)} g',
        ),
      );
    }
    if (per100 != null) {
      return Found(Product(barcode, name, brand, per100.round(), '100 g'));
    }
    return const NoCalories();
  }

  /// `"%.1f".format(Locale.US, g)` unless whole: Java rounds the shortest
  /// decimal of [g] half up.
  static String _grams(double g) {
    if (g == roundToInt(g).toDouble()) return '${roundToInt(g)}';
    final s = g.toString();
    if (s.contains('e')) return '0.0';
    final [whole, frac] = s.split('.');
    final tenths = int.parse(whole) * 10 + int.parse(frac[0]);
    final up = frac.length > 1 && frac.codeUnitAt(1) >= 0x35 ? 1 : 0;
    final t = tenths + up;
    return '${t ~/ 10}.${t % 10}';
  }

  static String? _text(JsonObject o, String key) {
    final v = o.fields[key];
    if (v is! JsonLiteral || !v.isString) return null;
    final t = trim(v.content);
    if (t.isEmpty) return null;
    return t.length > 80 ? t.substring(0, 80) : t;
  }

  static double? _number(JsonObject o, String key) => switch (o.fields[key]) {
    final JsonPrimitive p => switch (parseJavaDouble(p.content)) {
      final d? when d.isFinite => d,
      _ => null,
    },
    _ => null,
  };

  static int? _int(Json? v) {
    if (v is! JsonPrimitive) return null;
    try {
      return parseInt(v.content);
    } on Object {
      return null;
    }
  }

  static Exact? _kcal(JsonObject n, String suffix) {
    final kcal = _number(n, 'energy-kcal$suffix');
    if (kcal != null) return Exact.of(kcal);
    final kj = _number(n, 'energy-kj$suffix') ?? _number(n, 'energy$suffix');
    return kj == null ? null : Exact.of(kj) / Exact.of(kjPerKcal);
  }
}
