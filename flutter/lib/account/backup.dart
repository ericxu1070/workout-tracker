import '../log/json.dart';
import '../log/kotlin.dart';
import '../log/store.dart' show javaUtf8;
import 'account.dart';
import 'supabase.dart';

/// How a backup run ended, short of [Waits], [Expired] or [SignedOut].
sealed class BackupResult {
  const BackupResult();
}

final class BackupDone extends BackupResult {
  const BackupDone(this.lines);

  final int lines;
}

/// The two logs went separate ways; the backup holds [lines], when known.
final class BackupDiverged extends BackupResult {
  const BackupDiverged(this.lines);

  final int? lines;
}

final class BackupFull extends BackupResult {
  const BackupFull();
}

final class BackupServerFull extends BackupResult {
  const BackupServerFull();
}

/// This phone's line [seq] cannot be sent as it is.
final class BackupStuck extends BackupResult {
  const BackupStuck(this.seq);

  final int seq;
}

/// The log's copy on the server: backs it up and restores it.
final class Backup {
  Backup(this._api, this._account);

  final Supabase _api;
  final Account _account;

  static const batch = 1000;
  static const maxLine = 16384;

  Future<BackupResult> run(List<int> log) async {
    final all = lines(log);
    String line(int seq) => numbered(seq, all[seq - 1]);
    for (var attempt = 1; attempt <= 3; attempt++) {
      final top = await head();
      if (top != null && (top.$1 > all.length || line(top.$1) != top.$2)) {
        return BackupDiverged(top.$1);
      }
      var next = top?.$1 ?? 0;
      var restart = false;
      while (next < all.length && !restart) {
        var end = next;
        while (end < all.length &&
            end - next < batch &&
            sendable(end + 1, line(end + 1))) {
          end++;
        }
        if (end == next) return BackupStuck(next + 1);
        final rows = [
          for (var i = next; i < end; i++)
            '{"seq":${i + 1},"line":${quote(line(i + 1))}}',
        ].join(',');
        final r = await _account.call(
          (t) => _api.rest(
            'POST',
            'log_lines',
            t,
            body: '[$rows]',
            prefer: 'return=minimal',
          ),
        );
        switch (r) {
          case Reply(ok: true):
            next = end;
          case Reply(word: 'log_gap'):
            restart = true;
          case Reply(word: 'log_conflict'):
            return const BackupDiverged(null);
          case Reply(word: 'log_full'):
            return const BackupFull();
          case Reply(word: 'server_full'):
            return const BackupServerFull();
          default:
            r.orWait('Backup');
        }
      }
      if (!restart) return BackupDone(all.length);
    }
    throw const Waits('The backup kept changing while this phone sent to it');
  }

  /// The server's newest line, as its seq and text; null when empty.
  Future<(int, String)?> head() async {
    final r = await _account.call(
      (t) => _api.rest(
        'GET',
        'log_lines?select=seq,line&order=seq.desc&limit=1',
        t,
      ),
    );
    final rows = _rows(r.orWait('Backup'));
    return rows.isEmpty ? null : rows.first;
  }

  /// The whole backup as a log file's text; empty when there is none.
  Future<String> download() async {
    final out = StringBuffer();
    var last = 0;
    while (true) {
      final after = last > 0 ? '&seq=gt.$last' : '';
      final r = await _account.call(
        (t) => _api.rest(
          'GET',
          'log_lines?select=seq,line$after&order=seq&limit=${Supabase.page}',
          t,
        ),
      );
      final page = _rows(r.orWait('Restore'));
      for (final (seq, line) in page) {
        if (seq != last + 1) {
          throw FormatException('The backup skips from line $last to $seq');
        }
        out
          ..write(line)
          ..write('\n');
        last = seq;
      }
      if (page.length < Supabase.page) return out.toString();
    }
  }

  /// Removes the log's copy and the lifts friends read.
  Future<void> delete() async => (await _account.call(
    (t) => _api.rest('POST', 'rpc/delete_backup', t, body: '{}'),
  )).orWait('Delete backup');

  /// Removes the sign-in and everything the account owns, then signs out.
  Future<void> deleteAccount() async {
    (await _account.call(
      (t) => _api.rest('POST', 'rpc/delete_account', t, body: '{}'),
    )).orWait('Delete account');
    _account.clear();
  }

  static List<(int, String)> _rows(Reply r) => switch (parseJson(r.body)) {
    JsonArray(:final items) => [
      for (final item in items)
        switch (item) {
          JsonObject(:final fields) => (
            longOrNull(fields['seq'] ?? (throw const FormatException('seq')))!,
            contentOrNull(
              fields['line'] ?? (throw const FormatException('line')),
            )!,
          ),
          _ => throw const FormatException('not an object'),
        },
    ],
    _ => throw const FormatException('not an array'),
  };

  /// The log file's lines, as the store reads them.
  static List<String> lines(List<int> log) => [
    for (final l in readLogText(log).split('\n'))
      if (!isBlank(l)) l,
  ];

  static final _number = RegExp(r'^(\{"v":\d+,"seq":)\d+(?=,)');

  /// The log's line [seq] as the server takes it, saying its own number: two
  /// copies of the app open at once each counted alone, so a log can repeat
  /// one. Only what is sent changes, never the log file.
  static String numbered(int seq, String line) =>
      line.replaceFirstMapped(_number, (m) => '${m[1]}$seq');

  static bool sendable(int seq, String line) {
    if (javaUtf8(line).length > maxLine) return false;
    try {
      return switch (parseJson(line)) {
        JsonObject(:final fields) => longOrNull(fields['seq']) == seq,
        _ => false,
      };
    } on Object {
      return false;
    }
  }
}
