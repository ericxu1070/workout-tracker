import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../log/json.dart';
import '../log/kotlin.dart';
import '../log/store.dart' show javaUtf8;

/// The project the app talks to: in a release build the one named by the
/// build's `--dart-define`s, or none; in a debug one the local stack. Every
/// value is public by design.
final class Project {
  const Project(
    this.url,
    this.key,
    this.googleClientId,
    this.googleIosClientId,
  );

  static const _release = bool.fromEnvironment('dart.vm.product');
  static const debugUrl = String.fromEnvironment(
    'SUPABASE_DEBUG_URL',
    defaultValue: 'http://10.0.2.2:54321',
  );
  static const debugKey = 'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH';
  static const _debugGoogleClientId =
      '969448638487-dgasus69eh9jll7heddc4uamg95u4aoj.apps.googleusercontent.com';
  static const _debugGoogleIosClientId =
      '969448638487-1fr664qcpmmd56ls2tqmcp1p72e59hla.apps.googleusercontent.com';

  static const built = Project(
    _release ? String.fromEnvironment('SUPABASE_URL') : debugUrl,
    _release ? String.fromEnvironment('SUPABASE_KEY') : debugKey,
    String.fromEnvironment(
      'GOOGLE_CLIENT_ID',
      defaultValue: _release ? '' : _debugGoogleClientId,
    ),
    String.fromEnvironment(
      'GOOGLE_IOS_CLIENT_ID',
      defaultValue: _release ? '' : _debugGoogleIosClientId,
    ),
  );

  /// This build's project; only a test changes it.
  static Project current = built;

  final String url;
  final String key;
  final String googleClientId;
  final String googleIosClientId;

  /// Whether the build has a server for accounts, backups and friends.
  bool get exists => url.isNotEmpty && key.isNotEmpty;
}

/// One HTTP answer. A request that never got one throws an [IOException] or
/// a [TimeoutException] instead.
final class Reply {
  const Reply(this.code, this.body);

  final int code;
  final String body;

  bool get ok => code >= 200 && code <= 299;

  /// The one word the database refuses with (`log_gap`, `server_full`, ...).
  String? get word {
    try {
      return switch (parseJson(body)) {
        JsonObject(:final fields) => contentOrNull(fields['message']),
        _ => null,
      };
    } on Object {
      return null;
    }
  }

  Reply orWait(String what) =>
      ok ? this : throw Waits(trim('$what: HTTP $code ${word ?? ''}'));
}

typedef Transport = Future<Reply> Function(
  String method,
  String url,
  Map<String, String> headers,
  String? body,
);

/// The phone's own HTTP client: what `Http` in `Supabase.kt` sends, with its
/// 10 s connect and 30 s read limits.
Future<Reply> httpTransport(
  String method,
  String url,
  Map<String, String> headers,
  String? body,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.openUrl(method, Uri.parse(url));
    headers.forEach(request.headers.set);
    if (body != null) {
      final bytes = javaUtf8(body);
      request
        ..contentLength = bytes.length
        ..add(bytes);
    }
    final response = await request.close().timeout(const Duration(seconds: 30));
    final text = await response
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(const Duration(seconds: 30));
    return Reply(response.statusCode, text);
  } finally {
    client.close(force: true);
  }
}

/// The Data API and Auth, with the
/// publishable [key] on every request.
final class Supabase {
  Supabase(this.url, this.key, this.send);

  final String url;
  final String key;
  final Transport send;

  static const page = 1000;

  Future<Reply> rest(
    String method,
    String path,
    String token, {
    String? body,
    String? prefer,
  }) => send(method, '$url/rest/v1/$path', _headers(token, prefer), body);

  Future<Reply> auth(String path, String body, {String? token}) =>
      send('POST', '$url/auth/v1/$path', _headers(token, null), body);

  Map<String, String> _headers(String? token, String? prefer) => {
    'apikey': key,
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'Authorization': ?(token == null ? null : 'Bearer $token'),
    'Prefer': ?prefer,
  };
}

/// Why a request did not do its job: the caller waits ([Waits]), or the
/// account needs signing in again ([Expired]).
class AccountException implements Exception {
  const AccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// No network ([offline]), a timeout, an unreachable project, or an answer
/// this app does not know: nothing is wrong on the phone.
final class Waits extends AccountException {
  const Waits(super.message, {this.offline = false});

  final bool offline;
}

/// The server refused the refresh token.
final class Expired extends AccountException {
  const Expired() : super('Sign in again');
}

final class SignedOut extends AccountException {
  const SignedOut() : super('Signed out');
}

/// The user backed out of Google's sheet: nothing to say.
final class SignInCancelled extends AccountException {
  const SignInCancelled() : super('Cancelled');
}

const offline = Waits('No connection', offline: true);

/// [work], with no network or a timeout read as [offline].
Future<T> online<T>(Future<T> Function() work) async {
  try {
    return await work();
  } on IOException {
    throw offline;
  } on TimeoutException {
    throw offline;
  }
}

/// A value's text as kotlinx's `jsonPrimitive.contentOrNull` reads it;
/// throws on an object or array.
String? contentOrNull(Json? j) => switch (j) {
  null || JsonNull() => null,
  JsonPrimitive(:final content) => content,
  _ => throw const FormatException('not a primitive'),
};

/// kotlinx's `jsonPrimitive.longOrNull`.
int? longOrNull(Json? j) {
  final text = contentOrNull(j);
  if (text == null) return null;
  try {
    return parseLong(text);
  } on JsonReject {
    return null;
  }
}

/// [s] as `URLEncoder.encode(s, "UTF-8")` writes it, with `%20` for a space.
String enc(String s) {
  final out = StringBuffer();
  for (final b in javaUtf8(s)) {
    final keep =
        (b >= 0x30 && b <= 0x39) ||
        (b >= 0x41 && b <= 0x5a) ||
        (b >= 0x61 && b <= 0x7a) ||
        b == 0x2e ||
        b == 0x2d ||
        b == 0x2a ||
        b == 0x5f;
    if (keep) {
      out.writeCharCode(b);
    } else {
      out.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return out.toString();
}
