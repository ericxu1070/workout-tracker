import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'prefs.dart';
import 'store.dart';

const legacyChannel = MethodChannel('dev.gzclp.tracker/legacy_prefs');

/// One Kotlin SharedPreferences file as the legacy channel sends it, each
/// value `[type, value]`, or null when the file does not exist.
typedef LegacyRead = Future<Object?> Function(String file);

Future<Object?> readLegacy(String file) =>
    legacyChannel.invokeMethod<Object?>('read', file);

/// What one carry-over did: the keys it wrote, each `file/key` it skipped
/// (unknown or wrongly typed), the files the Kotlin app never wrote, and the
/// files the channel failed to read. After a failed read nothing is written,
/// not even the marker, so the next launch tries again.
typedef CarryOver = ({
  int carried,
  List<String> skipped,
  List<String> missing,
  List<String> failed,
});

/// Copies the Kotlin app's settings into [stores] once: on the first launch
/// after the Flutter app installs over it. Null when an earlier run finished.
/// The Kotlin files are only read, so a rollback finds them as they were.
Future<CarryOver?> carryOver(
  Stores stores, [
  LegacyRead read = readLegacy,
]) async {
  if (stores.carryover['migrated'] == true) return null;
  final files = [
    ('gzclp', stores.gzclp, gzclpTypes),
    ('account', stores.account, accountTypes),
    ('celebrations', stores.celebrations, celebrationTypes),
  ];
  final raws = <Map<Object?, Object?>?>[];
  final failed = <String>[];
  for (final (file, _, _) in files) {
    try {
      raws.add(switch (await read(file)) {
        final Map<Object?, Object?> m => m,
        _ => null,
      });
    } on PlatformException {
      failed.add(file);
    } on MissingPluginException {
      failed.add(file);
    }
  }
  if (failed.isNotEmpty) {
    return (
      carried: 0,
      skipped: <String>[],
      missing: <String>[],
      failed: failed,
    );
  }
  var carried = 0;
  final skipped = <String>[];
  final missing = <String>[];
  for (final (i, (file, store, types)) in files.indexed) {
    final raw = raws[i];
    if (raw == null) {
      missing.add(file);
      continue;
    }
    var values = <String, Object>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      if ((key, _typed(types[key], value)) case (final String k, final v?)) {
        values[k] = v;
      } else {
        skipped.add('$file/$key');
      }
    }
    if (file == 'gzclp') values = _current(values);
    for (final MapEntry(:key, :value) in values.entries) {
      await store.put(key, value);
    }
    carried += values.length;
  }
  await stores.carryover.put('migrated', true);
  return (carried: carried, skipped: skipped, missing: missing, failed: failed);
}

Object? _typed(String? type, Object? tagged) => switch ((type, tagged)) {
  ('String', ['String', final String v]) => v,
  ('Boolean', ['Boolean', final bool v]) => v,
  ('Int', ['Int', final int v]) || ('Long', ['Long', final int v]) => v,
  ('Float', ['Float', final double v]) => v,
  ('StringSet', ['StringSet', final List<Object?> v])
      when v.every((s) => s is String) =>
    List<String>.from(v),
  _ => null,
};

/// The older `gzclp` keys as the Kotlin `Prefs` reads them: the one-id theme
/// at construction, the rest on a getter's first read. `save_to_gallery`
/// goes, since every meal photo now lives in the gallery (ADR 75).
Map<String, Object> _current(Map<String, Object> v) {
  final out = {...v}
    ..remove('theme')
    ..remove('laptop_theme')
    ..remove('cardio_mode')
    ..remove('water_goal_ml')
    ..remove('save_to_gallery');
  if (v['theme'] case final String id) {
    final theme = migrateTheme(
      id == 'glass' ? 'midnight' : id,
      v['laptop_theme'] as String?,
    );
    out['mode'] = theme.mode.id;
    out['tint'] = theme.tint.id;
  }
  if (v['cardio_mode'] case final bool cardio) {
    out.putIfAbsent('workout_mode', () => cardio ? 1 : 0);
  }
  if (v['water_goal_ml'] case final int old) {
    out.putIfAbsent('water_goal_override_ml', () => old == 2500 ? 0 : old);
  }
  return out;
}

const _saved = <String, Theme>{
  'light': (mode: Mode.light, tint: Tint.graphite),
  'dark': (mode: Mode.dark, tint: Tint.graphite),
  'system': (mode: Mode.system, tint: Tint.graphite),
  'tokyo': (mode: Mode.dark, tint: Tint.blue),
  'midnight': (mode: Mode.dark, tint: Tint.blue),
  'jade': (mode: Mode.dark, tint: Tint.green),
  'catppuccin-latte': (mode: Mode.light, tint: Tint.blue),
  'catppuccin': (mode: Mode.dark, tint: Tint.blue),
  'city-783': (mode: Mode.dark, tint: Tint.pink),
  'deep-ocean': (mode: Mode.dark, tint: Tint.teal),
  'desert-dusk': (mode: Mode.dark, tint: Tint.orange),
  'ethereal': (mode: Mode.dark, tint: Tint.blue),
  'everforest': (mode: Mode.dark, tint: Tint.teal),
  'flexoki-light': (mode: Mode.light, tint: Tint.blue),
  'gruvbox': (mode: Mode.dark, tint: Tint.green),
  'hackerman': (mode: Mode.dark, tint: Tint.green),
  'kanagawa': (mode: Mode.dark, tint: Tint.graphite),
  'last-horizon': (mode: Mode.dark, tint: Tint.graphite),
  'lumon': (mode: Mode.dark, tint: Tint.blue),
  'lupine': (mode: Mode.light, tint: Tint.blue),
  'matte-black': (mode: Mode.dark, tint: Tint.orange),
  'miasma': (mode: Mode.dark, tint: Tint.green),
  'nord': (mode: Mode.dark, tint: Tint.blue),
  'retro-82': (mode: Mode.dark, tint: Tint.orange),
  'ristretto': (mode: Mode.dark, tint: Tint.orange),
  'rose-pine': (mode: Mode.light, tint: Tint.teal),
  'solitude': (mode: Mode.dark, tint: Tint.graphite),
  'starship': (mode: Mode.dark, tint: Tint.orange),
  'vantablack': (mode: Mode.dark, tint: Tint.graphite),
  'white': (mode: Mode.light, tint: Tint.graphite),
};

/// A theme id saved before themes were a mode and a tint (Kotlin
/// `Palettes.migrate`). The Laptop theme reads its cached omarchy-theme.toml
/// for its mode and accent; anything unknown becomes the default.
Theme migrateTheme(String id, String? laptop) {
  if (_saved[id] case final theme?) return theme;
  if (id != 'laptop' || laptop == null) return Prefs.defaultTheme;
  final kv = {
    for (final m in RegExp(
      r'^\s*(\w+)\s*=\s*"([^"]*)"',
      multiLine: true,
    ).allMatches(laptop))
      m[1]!: m[2]!,
  };
  final accent = kv['accent'];
  return (
    mode: kv['mode'] == 'light' ? Mode.light : Mode.dark,
    tint: accent != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(accent)
        ? nearestTint(int.parse(accent.substring(1), radix: 16))
        : Prefs.defaultTheme.tint,
  );
}

/// The tint whose Oklch hue is nearest [rgb]'s; Graphite below 0.045 chroma.
Tint nearestTint(int rgb) {
  double channel(int shift) {
    final v = Float32List.fromList([(rgb >> shift & 0xff) / 255])[0];
    return v <= Float32List.fromList([0.04045])[0]
        ? v / 12.92
        : pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  final (r, g, b) = (channel(16), channel(8), channel(0));
  final l = _cbrt(0.4122214708 * r + 0.5363288310 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  final a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  if (sqrt(a * a + bb * bb) < 0.045) return Tint.graphite;
  final h = (atan2(bb, a) * 57.29577951308232 + 360) % 360;
  Tint? best;
  var bestD = double.infinity;
  for (final t in Tint.values) {
    if (t.hue case final hue?) {
      final d = min((h - hue).abs(), 360 - (h - hue).abs());
      if (d < bestD) (best, bestD) = (t, d);
    }
  }
  return best!;
}

double _cbrt(double x) {
  if (x == 0) return 0;
  final y = pow(x.abs(), 1 / 3).toDouble() * x.sign;
  return y - (y * y * y - x) / (3 * y * y);
}
