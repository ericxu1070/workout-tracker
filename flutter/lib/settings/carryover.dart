import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../ui/theme.dart';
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
/// goes, since every meal photo now lives in the gallery.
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

const _saved = <String, Appearance>{
  'light': Appearance(Mode.light, Tint.graphite),
  'dark': Appearance(Mode.dark, Tint.graphite),
  'system': Appearance(Mode.system, Tint.graphite),
  'tokyo': Appearance(Mode.dark, Tint.iris),
  'midnight': Appearance(Mode.dark, Tint.iris),
  'jade': Appearance(Mode.dark, Tint.pine),
  'catppuccin-latte': Appearance(Mode.light, Tint.iris),
  'catppuccin': Appearance(Mode.dark, Tint.iris),
  'city-783': Appearance(Mode.dark, Tint.iris),
  'deep-ocean': Appearance(Mode.dark, Tint.pine),
  'desert-dusk': Appearance(Mode.dark, Tint.pine),
  'ethereal': Appearance(Mode.dark, Tint.iris),
  'everforest': Appearance(Mode.dark, Tint.pine),
  'flexoki-light': Appearance(Mode.light, Tint.iris),
  'gruvbox': Appearance(Mode.dark, Tint.pine),
  'hackerman': Appearance(Mode.dark, Tint.pine),
  'kanagawa': Appearance(Mode.dark, Tint.graphite),
  'last-horizon': Appearance(Mode.dark, Tint.graphite),
  'lumon': Appearance(Mode.dark, Tint.iris),
  'lupine': Appearance(Mode.light, Tint.iris),
  'matte-black': Appearance(Mode.dark, Tint.pine),
  'miasma': Appearance(Mode.dark, Tint.pine),
  'nord': Appearance(Mode.dark, Tint.iris),
  'retro-82': Appearance(Mode.dark, Tint.pine),
  'ristretto': Appearance(Mode.dark, Tint.pine),
  'rose-pine': Appearance(Mode.light, Tint.pine),
  'solitude': Appearance(Mode.dark, Tint.graphite),
  'starship': Appearance(Mode.dark, Tint.pine),
  'vantablack': Appearance(Mode.dark, Tint.graphite),
  'white': Appearance(Mode.light, Tint.graphite),
};

/// A theme id saved before themes were a mode and a tint (Kotlin
/// `Palettes.migrate`). The Laptop theme reads its cached omarchy-theme.toml
/// for its mode and accent; anything unknown becomes the default.
Appearance migrateTheme(String id, String? laptop) {
  if (_saved[id] case final theme?) return theme;
  if (id != 'laptop' || laptop == null) return Appearance.fallback;
  final kv = {
    for (final m in RegExp(
      r'^\s*(\w+)\s*=\s*"([^"]*)"',
      multiLine: true,
    ).allMatches(laptop))
      m[1]!: m[2]!,
  };
  final accent = kv['accent'];
  return Appearance(
    kv['mode'] == 'light' ? Mode.light : Mode.dark,
    accent != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(accent)
        ? nearestTint(int.parse(accent.substring(1), radix: 16))
        : Appearance.fallback.tint,
  );
}

/// Iris for [rgb]'s Oklch hue from blue round to pink, Pine for the rest, and
/// Graphite below 0.045 chroma.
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
  return h > 27.5 && h < 232.5 ? Tint.pine : Tint.iris;
}

double _cbrt(double x) {
  if (x == 0) return 0;
  final y = pow(x.abs(), 1 / 3).toDouble() * x.sign;
  return y - (y * y * y - x) / (3 * y * y);
}
