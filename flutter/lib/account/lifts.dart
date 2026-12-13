import 'dart:math' as math;

import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/events.dart';
import '../log/json.dart';
import '../log/kotlin.dart';
import '../log/load.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../settings/store.dart';
import 'account.dart';
import 'supabase.dart';

/// One `lifts` row: one exercise of one finished session.
final class LiftRow {
  const LiftRow(
    this.session,
    this.exercise,
    this.name,
    this.startedAt,
    this.durationSec,
    this.topWeight,
    this.topReps,
    this.sets,
    this.e1rm,
  );

  final String session;
  final String exercise;
  final String name;
  final Stamp startedAt;
  final int durationSec;
  final int topWeight;
  final int topReps;
  final int sets;
  final int e1rm;

  String get key => '$session\t$exercise';

  String json() =>
      '{"session_id":${quote(session)},"exercise":${quote(exercise)},'
      '"name":${quote(name)},"started_at":${quote(startedAt.format())},'
      '"duration_sec":$durationSec,"top_weight_lb":$topWeight,'
      '"top_reps":$topReps,"set_count":$sets,"e1rm_lb":$e1rm}';

  /// The Kotlin row's `json().toString().hashCode()`, never 0.
  int get hash => switch (javaHash(json())) {
    0 => 1,
    final h => h,
  };
}

/// Java's `String.hashCode`.
int javaHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = i32(31 * h + c);
  }
  return h;
}

enum LiftsResult { done, serverFull, full }

/// Keeps the server's `lifts` rows equal to what this phone's log makes of
/// them, as `Lifts.kt` does; what was sent is kept in `liftsSent` by key and
/// Kotlin hash, so a carried-over record goes on as it was.
final class Lifts {
  Lifts(this._api, this._account, this._prefs);

  final Supabase _api;
  final Account _account;
  final PrefStore _prefs;

  static const sentKey = 'liftsSent';
  static const _upsertBatch = 500;
  static const _deleteBatch = 50;
  static const _unknown = 0;

  Future<LiftsResult> sync(AppState state, Stamp now) async {
    final me = _account.session?.userId ?? (throw const SignedOut());
    final all = {for (final r in rows(state, now)) r.key: r};
    final sent = _sent() ?? await _serverKeys(me);
    Future<void> save() => _prefs.put(
      sentKey,
      [for (final e in sent.entries) '${e.key}\t${e.value}'].join('\n'),
    );

    final gone = [
      for (final k in sent.keys)
        if (!all.containsKey(k)) k,
    ];
    final kept = {for (final k in all.keys) substringBefore(k, '\t')};
    final whole = [
      for (final k in gone)
        if (!kept.contains(substringBefore(k, '\t'))) k,
    ];
    final part = [
      for (final k in gone)
        if (kept.contains(substringBefore(k, '\t'))) k,
    ];
    final ids = {for (final k in whole) substringBefore(k, '\t')}.toList();
    for (var i = 0; i < ids.length; i += _deleteBatch) {
      final chunk = ids.sublist(i, math.min(i + _deleteBatch, ids.length));
      final list = chunk
          .map((id) => '"${id.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"')
          .join(',');
      (await _account.call(
        (t) => _api.rest('DELETE', 'lifts?session_id=in.(${enc(list)})', t),
      )).orWait('Lifts');
      final drop = chunk.toSet();
      sent.removeWhere((k, _) => drop.contains(substringBefore(k, '\t')));
      await save();
    }
    for (final key in part) {
      final [session, exercise, ...] = key.split('\t');
      (await _account.call(
        (t) => _api.rest(
          'DELETE',
          'lifts?session_id=eq.${enc(session)}&exercise=eq.${enc(exercise)}',
          t,
        ),
      )).orWait('Lifts');
      sent.remove(key);
      await save();
    }

    final changed = [
      for (final r in all.values)
        if (sent[r.key] != r.hash) r,
    ];
    try {
      for (var i = 0; i < changed.length; i += _upsertBatch) {
        final batch = changed.sublist(
          i,
          math.min(i + _upsertBatch, changed.length),
        );
        final r = await _upsert(batch);
        switch (r) {
          case Reply(ok: true):
            for (final row in batch) {
              sent[row.key] = row.hash;
            }
          case Reply(word: 'server_full'):
            return LiftsResult.serverFull;
          case Reply(word: 'lifts_full'):
            return LiftsResult.full;
          case Reply(code: 400):
            for (final row in batch) {
              final one = await _upsert([row]);
              switch (one) {
                case Reply(word: 'server_full'):
                  return LiftsResult.serverFull;
                case Reply(word: 'lifts_full'):
                  return LiftsResult.full;
                case Reply(ok: true) || Reply(code: 400):
                  sent[row.key] = row.hash;
                default:
                  one.orWait('Lifts');
              }
            }
          default:
            r.orWait('Lifts');
        }
      }
    } finally {
      await save();
    }
    return LiftsResult.done;
  }

  /// The server holds none of this user's rows now, so the next sync sends
  /// every one.
  Future<void> cleared() => _prefs.put(sentKey, '');

  Future<Reply> _upsert(List<LiftRow> batch) {
    final body = '[${batch.map((r) => r.json()).join(',')}]';
    return _account.call(
      (t) => _api.rest(
        'POST',
        'lifts',
        t,
        body: body,
        prefer: 'resolution=merge-duplicates,return=minimal',
      ),
    );
  }

  Map<String, int>? _sent() => switch (_prefs[sentKey]) {
    final String text => {
      for (final l in kotlinLines(text))
        if (l.isNotEmpty)
          if (l.lastIndexOf('\t') case final i)
            i < 0 ? l : l.substring(0, i):
                toIntOrNull(l.substring(i + 1)) ??
                (throw FormatException('liftsSent: $l')),
    },
    _ => null,
  };

  Future<Map<String, int>> _serverKeys(String me) async {
    final out = <String, int>{};
    var offset = 0;
    while (true) {
      final r = (await _account.call(
        (t) => _api.rest(
          'GET',
          'lifts?user_id=eq.${enc(me)}&select=session_id,exercise'
              '&order=session_id,exercise&limit=${Supabase.page}&offset=$offset',
          t,
        ),
      )).orWait('Lifts');
      final page = switch (parseJson(r.body)) {
        JsonArray(:final items) => items,
        _ => throw const FormatException('not an array'),
      };
      for (final row in page) {
        final o = switch (row) {
          JsonObject(:final fields) => fields,
          _ => throw const FormatException('not an object'),
        };
        final s = contentOrNull(o['session_id']);
        final e = contentOrNull(o['exercise']);
        if (s == null || e == null) continue;
        out['$s\t$e'] = _unknown;
      }
      if (page.length < Supabase.page) return out;
      offset += Supabase.page;
    }
  }

  static final _earliest = Stamp(const Day(2000, 1, 1), 0, 0);

  /// [s] as the server takes a name: no control characters, at most 64
  /// code points, no outer spaces.
  static String clean(String s) => trim(
    String.fromCharCodes(
      s.runes
          .where(
            (c) =>
                !(c <= 0x1f || (c >= 0x7f && c <= 0x9f)) &&
                c != 0x2028 &&
                c != 0x2029,
          )
          .take(64),
    ),
  );

  static bool _ok(String id) =>
      id.isNotEmpty && id.length <= 64 && id == clean(id);

  static SessionBest _added(
    Stamp at,
    List<SetLogged> sets,
    ExerciseMeta? meta,
  ) {
    final added = [
      for (final s in sets)
        (s, _atLeastZero(signedAdded(s.exercise, s.weight.toDouble(), meta))),
    ];
    final (top, lb) = maxWithOrNull(
      added,
      compareBy<(SetLogged, double)>([(a) => a.$2, (a) => a.$1.actualReps]),
    )!;
    var e1rm = epley(added.first.$2, added.first.$1.actualReps);
    for (final (s, a) in added.skip(1)) {
      e1rm = math.max(e1rm, epley(a, s.actualReps));
    }
    return SessionBest(
      at,
      roundToInt(lb),
      top.actualReps,
      e1rm,
      left: top.left,
      right: top.right,
    );
  }

  static double _atLeastZero(double v) => v < 0.0 ? 0.0 : v;

  /// Every row [state]'s finished sessions make, each held to the server's
  /// checks, as `Lifts.rows` makes them.
  static List<LiftRow> rows(AppState state, Stamp now) => [
    for (final log in state.exerciseLogs())
      for (final (s, sets) in log.sessions)
        if ([
              for (final x in sets)
                if (x.done) x,
            ]
            case final done when done.isNotEmpty)
          ?_row(state, log, s, done, now),
  ];

  static LiftRow? _row(
    AppState state,
    ExerciseLog log,
    SessionRecord s,
    List<SetLogged> done,
    Stamp now,
  ) {
    final b = Catalog.hold.contains(log.id)
        ? holdBest(s.startedAt, done)!
        : bodyweightFactor(log.id, log.meta[log.id]) == null
        ? best(s.startedAt, done, log.meta, null)!
        : _added(s.startedAt, done, log.meta[log.id]);
    final count = done.fold(0, (n, x) => i32(n + (x.sets ?? 1)));
    final name = switch (clean(state.name(log.id))) {
      '' => log.id,
      final n => n,
    };
    final ok =
        _ok(s.id) &&
        _ok(log.id) &&
        !s.startedAt.isBefore(_earliest) &&
        !s.startedAt.isAfter(now) &&
        s.durationSec >= 0 &&
        s.durationSec <= 604800 &&
        b.topWeight >= -10000 &&
        b.topWeight <= 10000 &&
        b.e1rm >= -10000 &&
        b.e1rm <= 10000 &&
        b.topReps >= 1 &&
        b.topReps <= 10000 &&
        count >= 1 &&
        count <= 10000;
    return ok
        ? LiftRow(
            s.id,
            log.id,
            name,
            s.startedAt,
            s.durationSec,
            b.topWeight,
            b.topReps,
            count,
            b.e1rm,
          )
        : null;
  }
}
