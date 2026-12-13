import 'dart:math' as math;

import '../log/json.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import 'account.dart';
import 'supabase.dart';

/// Someone on the server: their user id and the name they chose.
typedef Person = ({String id, String name});

/// One of a friend's `lifts` rows as their phone sent it.
final class FriendLift {
  const FriendLift(
    this.user,
    this.session,
    this.exercise,
    this.name,
    this.startedAt,
    this.e1rm,
  );

  final String user;
  final String session;
  final String exercise;
  final String name;
  final Stamp startedAt;
  final int e1rm;
}

/// The signed-in person's side of Social; [name] is null until they choose
/// one.
final class Circle {
  const Circle({
    this.name,
    this.code,
    this.friends = const [],
    this.incoming = const [],
    this.outgoing = const [],
  });

  final String? name;
  final String? code;
  final List<Person> friends;
  final List<Person> incoming;
  final List<String> outgoing;
}

enum RequestAnswer {
  requested,
  friends,
  notFound,
  ownCode,
  tooManyPending,
  rateLimited,
}

/// Profiles, friend codes, friendships and friends' lifts, as `Social.kt`
/// reads and writes them.
final class Social {
  Social(this._api, this._account);

  final Supabase _api;
  final Account _account;

  static const _lift = 'user_id,session_id,exercise,name,started_at,e1rm_lb';
  static const _friendsARequest = 20;

  String get _me => _account.session?.userId ?? (throw const SignedOut());

  Future<Circle> circle() async {
    final me = _me;
    final name = _rows(
      await _get('profiles?select=display_name&user_id=eq.${enc(me)}'),
    ).map((o) => _str(o, 'display_name')).nonNulls.firstOrNull;
    if (name == null) return const Circle();
    final code = _rows(await _get('friend_codes?select=code'))
        .map((o) => _str(o, 'code'))
        .nonNulls
        .firstOrNull;
    final pairs = [
      for (final o in _rows(
        await _get(
          'friendships?select=requester,addressee,status'
          '&order=requester,addressee&limit=1000',
        ),
      ))
        if ((_str(o, 'requester'), _str(o, 'addressee'), _str(o, 'status'))
            case (final String a, final String b, final String s))
          (a, b, s),
    ];
    final friendIds = [
      for (final (a, b, s) in pairs)
        if (s == 'accepted') a == me ? b : a,
    ];
    final incomingIds = [
      for (final (a, b, s) in pairs)
        if (s == 'pending' && b == me) a,
    ];
    final names = await _names([...friendIds, ...incomingIds]);
    return Circle(
      name: name,
      code: code,
      friends: sortedBy([
        for (final id in friendIds)
          if (names[id] case final n?) (id: id, name: n),
      ], (p) => lowercase(p.name)),
      incoming: [
        for (final id in incomingIds)
          if (names[id] case final n?) (id: id, name: n),
      ],
      outgoing: [
        for (final (a, b, s) in pairs)
          if (s == 'pending' && a == me) b,
      ],
    );
  }

  /// Makes this person's profile, and with it their friend code; renames it
  /// when another phone made it first.
  Future<void> createProfile(String name) async {
    final r = await _account.call(
      (t) => _api.rest(
        'POST',
        'profiles',
        t,
        body: '{"display_name":${quote(name)}}',
        prefer: 'return=minimal',
      ),
    );
    if (r.code == 409) return rename(name);
    r.orWait('Profile');
  }

  Future<void> rename(String name) async {
    final me = _me;
    (await _account.call(
      (t) => _api.rest(
        'PATCH',
        'profiles?user_id=eq.${enc(me)}',
        t,
        body: '{"display_name":${quote(name)}}',
        prefer: 'return=minimal',
      ),
    )).orWait('Profile');
  }

  /// Sends a request to the owner of [code]; a clash (409) is asked again.
  Future<RequestAnswer> request(String code) async {
    final body = '{"friend_code":${quote(code)}}';
    Future<Reply> send() => _account.call(
      (t) => _api.rest('POST', 'rpc/request_friend', t, body: body),
    );
    var r = await send();
    if (r.code == 409) r = await send();
    String? word;
    try {
      word = contentOrNull(parseJson(r.orWait('Request').body));
    } on Object {
      word = null;
    }
    return switch (word) {
      'requested' => RequestAnswer.requested,
      'friends' => RequestAnswer.friends,
      'not_found' => RequestAnswer.notFound,
      'own_code' => RequestAnswer.ownCode,
      'too_many_pending' => RequestAnswer.tooManyPending,
      'rate_limited' => RequestAnswer.rateLimited,
      _ => throw Waits('Request: $word'),
    };
  }

  /// Accepts [them]'s request.
  Future<void> accept(String them) async {
    final me = _me;
    (await _account.call(
      (t) => _api.rest(
        'PATCH',
        'friendships?requester=eq.${enc(them)}&addressee=eq.${enc(me)}',
        t,
        body: '{"status":"accepted"}',
        prefer: 'return=minimal',
      ),
    )).orWait('Accept');
  }

  /// Declines, cancels or removes, whichever way the pair's one row runs.
  Future<void> remove(String them) async {
    final me = _me;
    for (final (a, b) in [(them, me), (me, them)]) {
      (await _account.call(
        (t) => _api.rest(
          'DELETE',
          'friendships?requester=eq.${enc(a)}&addressee=eq.${enc(b)}',
          t,
        ),
      )).orWait('Remove');
    }
  }

  /// All of [friend]'s rows, oldest first.
  Future<List<FriendLift>> history(String friend) async {
    final out = <FriendLift>[];
    var offset = 0;
    while (true) {
      final page = _rows(
        await _get(
          'lifts?user_id=eq.${enc(friend)}&select=$_lift'
          '&order=started_at,session_id,exercise'
          '&limit=${Supabase.page}&offset=$offset',
        ),
      );
      out.addAll(page.map(lift).nonNulls);
      if (page.length < Supabase.page) {
        final seen = <(String, String)>{};
        return [
          for (final l in out)
            if (seen.add((l.session, l.exercise))) l,
        ];
      }
      offset += Supabase.page;
    }
  }

  Future<Reply> _get(String path) async =>
      (await _account.call((t) => _api.rest('GET', path, t))).orWait('Social');

  Future<Map<String, String>> _names(List<String> ids) async {
    final distinct = ids.toSet().toList();
    final out = <String, String>{};
    for (var i = 0; i < distinct.length; i += _friendsARequest) {
      final chunk = distinct.sublist(
        i,
        math.min(i + _friendsARequest, distinct.length),
      );
      for (final o in _rows(
        await _get(
          'profiles?select=user_id,display_name'
          '&user_id=in.(${enc(chunk.join(','))})',
        ),
      )) {
        if ((_str(o, 'user_id'), _str(o, 'display_name')) case (
          final String id,
          final String n,
        )) {
          out[id] = n;
        }
      }
    }
    return out;
  }

  static List<Map<String, Json>> _rows(Reply r) {
    try {
      return switch (parseJson(r.body)) {
        JsonArray(:final items) => [
          for (final i in items)
            if (i case JsonObject(:final fields)) fields,
        ],
        _ => const [],
      };
    } on Object {
      return const [];
    }
  }

  static String? _str(Map<String, Json> o, String k) => switch (o[k]) {
    JsonLiteral(isString: true, :final content) => content,
    _ => null,
  };

  static int? _int(Map<String, Json> o, String k) => switch (o[k]) {
    JsonLiteral(isString: false, :final content) => _intOrNull(content),
    _ => null,
  };

  static int? _intOrNull(String content) {
    try {
      final v = parseLong(content);
      return v == i32(v) ? v : null;
    } on JsonReject {
      return null;
    }
  }

  /// One row, or null when any value is missing, of the wrong kind or out of
  /// what a lift can be.
  static FriendLift? lift(Map<String, Json> o) {
    final (user, session, exercise, name, at, e1rm) = (
      _str(o, 'user_id'),
      _str(o, 'session_id'),
      _str(o, 'exercise'),
      _str(o, 'name'),
      parseOffsetDateTime(_str(o, 'started_at')),
      _int(o, 'e1rm_lb'),
    );
    if (user == null ||
        session == null ||
        exercise == null ||
        name == null ||
        at == null ||
        e1rm == null) {
      return null;
    }
    return e1rm >= -10000 &&
            e1rm <= 10000 &&
            !isBlank(name) &&
            name.length <= 128
        ? FriendLift(user, session, exercise, name, at, e1rm)
        : null;
  }
}

final _iso = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[Tt](\d{2}):(\d{2})(?::(\d{2})(?:\.\d{1,9})?)?'
  r'(?:([Zz])|([+-])(\d{2}):(\d{2})(?::(\d{2}))?)$',
);

/// [s] as `OffsetDateTime.parse` reads it, to the second; null when it
/// cannot.
Stamp? parseOffsetDateTime(String? s) {
  final m = s == null ? null : _iso.firstMatch(s);
  if (m == null) return null;
  int n(int i) => int.parse(m[i] ?? '0');
  final (year, month, day, hour, minute, second) = (
    n(1),
    n(2),
    n(3),
    n(4),
    n(5),
    n(6),
  );
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > Day.lengthOfMonth(year, month) ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  final sign = m[8] == '-' ? -1 : 1;
  final (oh, om, os) = (n(9), n(10), n(11));
  if (oh > 18 || om > 59 || os > 59) return null;
  final offset = sign * (oh * 3600 + om * 60 + os);
  if (offset.abs() > 18 * 3600) return null;
  return Stamp(
    Day(year, month, day),
    hour * 3600 + minute * 60 + second,
    offset,
  );
}
