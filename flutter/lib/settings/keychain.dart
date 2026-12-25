import 'package:flutter/services.dart';

import 'store.dart';

/// The account's store on iPhone: [_inner], with the `session` value in the
/// Keychain item `Keychain.swift` keeps on this device, out of every backup.
/// [_marker] sits in [_inner] while the item is this install's own, because
/// the item outlives a deleted app and [_inner] does not.
final class KeychainStore implements PrefStore {
  KeychainStore._(this._inner, this._session);

  static const channel = MethodChannel('dev.gzclp.tracker/keychain');
  static const _key = 'session';
  static const _marker = 'sessionKept';

  final PrefStore _inner;
  String? _session;
  Future<void> _last = Future.value();

  /// Reads the item before [inner] opens: before the first unlock after a
  /// restart neither can be read, and the item's answer waits for that unlock.
  static Future<KeychainStore> open(Future<PrefStore> Function() inner) async {
    String? session;
    try {
      session = await channel.invokeMethod<String>('read');
    } on Exception {
      session = null;
    }
    final store = KeychainStore._(await inner(), session);
    if (session != null && store._inner[_marker] != true) {
      await store.put(_key, null);
    }
    return store;
  }

  @override
  Object? operator [](String key) => key == _key ? _session : _inner[key];

  @override
  Iterable<String> get keys => [
    ..._inner.keys.where((k) => k != _marker),
    if (_session != null) _key,
  ];

  /// A session that cannot be written throws, and the next start is signed
  /// out.
  @override
  Future<void> put(String key, Object? value) {
    if (key != _key) return _inner.put(key, value);
    _session = value as String?;
    final done = _last.then((_) => value == null ? _drop() : _write(value));
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _write(String session) async {
    try {
      await channel.invokeMethod<void>('write', session);
    } on Exception {
      await _drop();
      rethrow;
    }
    await _inner.put(_marker, true);
  }

  Future<void> _drop() async {
    await _inner.put(_marker, null);
    try {
      await channel.invokeMethod<void>('delete');
    } on Exception {
      return;
    }
  }

  @override
  Future<void> clear() => Future.wait(keys.toList().map((k) => put(k, null)));

  @override
  Future<void> reload() => _inner.reload();
}
