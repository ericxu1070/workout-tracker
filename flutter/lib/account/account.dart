import 'dart:async';

import '../log/json.dart';
import '../settings/store.dart';
import 'supabase.dart';

/// A Supabase session, kept as the Kotlin app keeps it: the same JSON in the
/// account file's `session` key, so a carried-over one goes on working.
final class Session {
  const Session(
    this.access,
    this.refresh,
    this.expiresAt,
    this.userId, {
    this.email,
    this.name,
  });

  final String access;
  final String refresh;
  final int expiresAt;
  final String userId;
  final String? email;
  final String? name;

  String encode() =>
      '{"access":${quote(access)},"refresh":${quote(refresh)},'
      '"expiresAt":$expiresAt,"userId":${quote(userId)}'
      '${email == null ? '' : ',"email":${quote(email!)}'}'
      '${name == null ? '' : ',"name":${quote(name!)}'}}';

  /// The Kotlin `Session` read back, or null when it is not one.
  static Session? decode(String text) {
    try {
      if (parseJson(text) case JsonObject(:final fields)) {
        String? str(String k) => switch (fields[k]) {
          JsonLiteral(isString: true, :final content) => content,
          null || JsonNull() => null,
          _ => throw const FormatException('not a string'),
        };
        final at = switch (fields['expiresAt']) {
          JsonLiteral(isString: false, :final content) => parseLong(content),
          _ => null,
        };
        final (access, refresh, user) = (
          str('access'),
          str('refresh'),
          str('userId'),
        );
        if (access == null || refresh == null || user == null || at == null) {
          return null;
        }
        return Session(
          access,
          refresh,
          at,
          user,
          email: str('email'),
          name: str('name'),
        );
      }
    } on Object {
      return null;
    }
    return null;
  }
}

/// Who is signed in, in the account file ([PrefStore] `account`), as the
/// Kotlin `Account` keeps it. Signed out until [signIn]; requests made
/// through [call] refresh the session as it expires.
final class Account {
  Account(this._api, this._prefs, {int Function()? now})
    : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
      session = switch (_prefs['session']) {
        final String s => Session.decode(s),
        _ => null,
      },
      expired = _prefs['expired'] == true;

  final Supabase _api;
  final PrefStore _prefs;
  final int Function() _now;

  Session? session;

  /// The server refused the refresh token, so nothing goes up until the user
  /// signs in again; who it was stays on screen.
  bool expired;

  int _generation = 0;
  Future<void> _refreshing = Future.value();
  Future<void> _saving = Future.value();

  static const _refused = {400, 401, 403, 404};

  /// Exchanges a Google ID token, requested with the SHA-256 of [nonce], for
  /// a session. One that cannot be saved is not kept.
  Future<Session> signIn(String idToken, String nonce) async {
    final body =
        '{"provider":"google","id_token":${quote(idToken)},'
        '"nonce":${quote(nonce)}}';
    final g = _generation;
    final r = await online(() => _api.auth('token?grant_type=id_token', body));
    if (!r.ok) {
      throw AccountException(
        _errorText(r.body) ?? 'Sign-in failed (HTTP ${r.code})',
      );
    }
    final s = _keep(_parse(r.body, null), g);
    try {
      await _saving;
    } on Object {
      if (identical(session, s)) clear();
      rethrow;
    }
    return s;
  }

  /// Signs in as [s] as it is, as the local stack's test users are.
  Session adopt(Session s) => _keep(s, _generation);

  /// [request] with a token good for at least a minute, sent once more with
  /// a new one if the server finds it stale.
  Future<Reply> call(Future<Reply> Function(String token) request) =>
      online(() async {
        final r = await request(await _token(false));
        return r.code == 401 ? request(await _token(true)) : r;
      });

  Future<String> _token(bool force) {
    final next = _refreshing.then((_) => _fresh(force));
    _refreshing = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<String> _fresh(bool force) async {
    final g = _generation;
    final s = session ?? (throw const SignedOut());
    if (expired) throw const Expired();
    if (!force && s.expiresAt - 60 > _now()) return s.access;
    final r = await _api.auth(
      'token?grant_type=refresh_token',
      '{"refresh_token":${quote(s.refresh)}}',
    );
    if (_refused.contains(r.code)) {
      if (g != _generation) throw const SignedOut();
      expired = true;
      unawaited(_prefs.put('expired', true));
      throw const Expired();
    }
    r.orWait('Refresh');
    return _keep(_parse(r.body, s), g).access;
  }

  /// Forgets the session here at once and returns it, for [logout].
  Session? signOut() {
    final s = session;
    clear();
    return s;
  }

  /// Best effort: asks the server to end [s].
  Future<void> logout(Session s) async {
    if (s.expiresAt <= _now()) return;
    try {
      await _api.auth('logout?scope=local', '{}', token: s.access);
    } on Object {
      return;
    }
  }

  /// Forgets the session without asking the server; a refresh in flight
  /// then keeps nothing.
  void clear() {
    _generation++;
    session = null;
    expired = false;
    unawaited(_prefs.put('session', null));
    unawaited(_prefs.put('expired', null));
  }

  Session _keep(Session s, int g) {
    if (g != _generation) throw const SignedOut();
    session = s;
    expired = false;
    _saving = _prefs.put('session', s.encode())..ignore();
    unawaited(_prefs.put('expired', false));
    return s;
  }

  Session _parse(String body, Session? old) {
    final o = switch (parseJson(body)) {
      final JsonObject o => o.fields,
      _ => throw const FormatException('not an object'),
    };
    String? str(Map<String, Json>? obj, String k) {
      final v = obj?[k];
      if (v == null) return null;
      try {
        return contentOrNull(v);
      } on FormatException {
        return null;
      }
    }

    final user = switch (o['user']) {
      final JsonObject u => u.fields,
      _ => null,
    };
    final meta = switch (user?['user_metadata']) {
      final JsonObject m => m.fields,
      _ => null,
    };
    final expiresAt =
        longOrNull(o['expires_at']) ??
        _now() + (longOrNull(o['expires_in']) ?? 3600);
    return Session(
      str(o, 'access_token') ??
          (throw const FormatException('No access token in the answer')),
      str(o, 'refresh_token') ??
          (throw const FormatException('No refresh token in the answer')),
      expiresAt,
      str(user, 'id') ??
          old?.userId ??
          (throw const FormatException('No user in the answer')),
      email: str(user, 'email') ?? old?.email,
      name: str(meta, 'full_name') ?? str(meta, 'name') ?? old?.name,
    );
  }

  static String? _errorText(String body) {
    try {
      if (parseJson(body) case JsonObject(:final fields)) {
        return contentOrNull(
          fields['msg'] ?? fields['error_description'] ?? fields['message'],
        );
      }
    } on Object {
      return null;
    }
    return null;
  }
}
