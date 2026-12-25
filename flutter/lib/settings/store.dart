import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';

import 'keychain.dart';

/// One namespace of device-local settings. A value is a [bool], [int],
/// [double], [String] or `List<String>`; putting null removes the key.
abstract interface class PrefStore {
  Object? operator [](String key);
  Iterable<String> get keys;
  Future<void> put(String key, Object? value);
  Future<void> clear();

  /// Reads the values again from where they are kept, for ones written
  /// outside Dart.
  Future<void> reload();
}

final class MemoryStore implements PrefStore {
  final _values = <String, Object>{};

  @override
  Object? operator [](String key) => _values[key];

  @override
  Iterable<String> get keys => _values.keys;

  @override
  Future<void> put(String key, Object? value) async => value == null
      ? _values.remove(key)
      : _values[key] = value is List<String> ? List.unmodifiable(value) : value;

  @override
  Future<void> clear() async => _values.clear();

  @override
  Future<void> reload() async {}
}

/// [PrefStore] over one `shared_preferences` cache, each namespace a key
/// prefix. The prefixes are not the Kotlin files' names on purpose: nothing
/// here may write `gzclp`, `account` or `celebrations`.
final class SharedPrefsStore implements PrefStore {
  SharedPrefsStore(
    this._cache,
    this._prefix, [
    this._options = const SharedPreferencesOptions(),
  ]);

  SharedPreferencesWithCache _cache;
  final String _prefix;
  final SharedPreferencesOptions _options;
  int _puts = 0;

  @override
  Object? operator [](String key) => _cache.get('$_prefix$key');

  @override
  Iterable<String> get keys => [
    for (final k in _cache.keys)
      if (k.startsWith(_prefix)) k.substring(_prefix.length),
  ];

  @override
  Future<void> put(String key, Object? value) {
    _puts++;
    return _put(key, value);
  }

  Future<void> _put(String key, Object? value) => switch (value) {
    null => _cache.remove('$_prefix$key'),
    bool v => _cache.setBool('$_prefix$key', v),
    int v => _cache.setInt('$_prefix$key', v),
    double v => _cache.setDouble('$_prefix$key', v),
    String v => _cache.setString('$_prefix$key', v),
    List<String> v => _cache.setStringList('$_prefix$key', v),
    _ => throw ArgumentError.value(value, key, 'not a preference value'),
  };

  @override
  Future<void> clear() => Future.wait(keys.toList().map((k) => put(k, null)));

  /// Reads into a new cache, because `reloadCache` empties the old one
  /// first. Reads again when a put came meanwhile.
  @override
  Future<void> reload() async {
    final puts = _puts;
    final fresh = await SharedPreferencesWithCache.create(
      sharedPreferencesOptions: _options,
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    );
    if (puts != _puts) return reload();
    _cache = fresh;
  }
}

/// The Kotlin app's three files, kept apart as it keeps them, and the
/// carry-over's own marker.
typedef Stores = ({
  PrefStore gzclp,
  PrefStore account,
  PrefStore celebrations,
  PrefStore carryover,
});

Stores memoryStores() => (
  gzclp: MemoryStore(),
  account: MemoryStore(),
  celebrations: MemoryStore(),
  carryover: MemoryStore(),
);

/// The SharedPreferences file that holds the session and the backup state.
/// The backup rules keep it, and the Kotlin `account.xml`, on this phone;
/// every other setting sits in the default store and moves to a new phone,
/// as the Kotlin app's settings did. An iPhone backs up its one UserDefaults,
/// so there the session is in the Keychain instead ([KeychainStore]).
const accountFile = 'repsilon_account';

/// The SharedPreferences file that holds the gym pass, on its own so a
/// home-screen widget can read it.
const passFile = 'repsilon_pass';

/// The Android SharedPreferences file [name], as a store of its own. iOS has
/// no such files, only one UserDefaults, so there it is the prefix [name].
Future<PrefStore> openFile(String name) async {
  final options = SharedPreferencesAsyncAndroidOptions(
    backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
    originalSharedPreferencesOptions: AndroidSharedPreferencesStoreOptions(
      fileName: name,
    ),
  );
  return SharedPrefsStore(
    await SharedPreferencesWithCache.create(
      sharedPreferencesOptions: options,
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    ),
    defaultTargetPlatform == TargetPlatform.android ? '' : '$name.',
    options,
  );
}

/// Every store, and what [beside] reads, side by side. On iPhone they all
/// start only once the Keychain has answered: before the first unlock after a
/// restart nothing can be read, and an empty read would look like a new app.
Future<(Stores, T)> openStores<T>(Future<T> Function() beside) async {
  final keychain = defaultTargetPlatform == TargetPlatform.iOS
      ? await KeychainStore.open(() => openFile(accountFile))
      : null;
  final (account, cache, read) = await (
    keychain == null ? openFile(accountFile) : Future.value(keychain),
    SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    ),
    beside(),
  ).wait;
  return (
    (
      gzclp: SharedPrefsStore(cache, 'settings.'),
      account: account,
      celebrations: SharedPrefsStore(cache, 'party.'),
      carryover: SharedPrefsStore(cache, 'carryover.'),
    ),
    read,
  );
}
