import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/google_sign_in.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/app/log_file.dart' show Refused;
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/store.dart';

import '../social/people.dart';

const me = '00000000-0000-4000-8000-0000000000a1';
final now = Stamp.parse('2026-11-30T18:42:00-08:00');
const signInReply =
    '{"access_token":"a","refresh_token":"r","expires_at":1796503600,'
    '"user":{"id":"$me","email":"sam@example.com","user_metadata":{"full_name":"Sam Lifter"}}}';

/// A server that answers by path: [backup] is what `log_lines` holds.
final class Server {
  Server({this.backup = const [], this.rows = const {}});

  List<String> backup;
  final Map<String, String> rows;
  var offline = false;
  final sent = <String>[];

  /// Every request's path with its query.
  final paths = <String>[];

  Future<Reply> call(
    String method,
    String url,
    Map<String, String> headers,
    String? body,
  ) async {
    final path = url.substring('https://example.supabase.co/'.length);
    sent.add('$method ${path.split('?').first}');
    paths.add(path);
    if (offline) throw const SocketException('offline');
    if (path.startsWith('auth/v1/token')) return const Reply(200, signInReply);
    if (method == 'GET' && path.startsWith('rest/v1/log_lines')) {
      final rows = [
        for (final (i, l) in backup.indexed)
          '{"seq":${i + 1},"line":${quoteJson(l)}}',
      ];
      return Reply(
        200,
        '[${path.contains('order=seq.desc') ? rows.reversed.take(1).join(',') : rows.join(',')}]',
      );
    }
    if (method == 'GET') {
      final table = path.split('?').first.substring('rest/v1/'.length);
      return Reply(200, rows[table] ?? '[]');
    }
    return const Reply(201, '');
  }
}

String quoteJson(String s) =>
    '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

AccountModel model(
  Server server, {
  List<int> log = const [],
  Future<GoogleId> Function()? google,
  Future<int> Function(String)? restoreLog,
  bool signedIn = false,
}) {
  final m = AccountModel(
    prefs: MemoryStore(),
    api: Supabase('https://example.supabase.co', 'key', server.call),
    bytes: () async => log,
    state: () => lifting,
    restoreLog: restoreLog ?? (_) async => 0,
    now: () => now,
    offsetOf: (_) => -8 * 3600,
    google: google ?? () async => (idToken: 'id.token', nonce: 'nonce'),
    forget: () async {},
  );
  if (signedIn) {
    m.account.adopt(
      const Session('a', 'r', 1796503600, me, email: 'sam@example.com'),
    );
  }
  return m;
}

void main() {
  test('sign in shows who, then backs up', () async {
    final server = Server();
    final m = model(server, log: '${liftingLines.join('\n')}\n'.codeUnits);
    await m.signIn();
    expect(m.ui.signedIn, isTrue);
    expect(m.ui.name, 'Sam Lifter');
    expect(m.ui.email, 'sam@example.com');
    expect(m.ui.busy, isNull);
    expect(m.ui.backup, BackupState.idle);
    expect(m.ui.lastBackup, 'Mon, Nov 30, 6:42 PM');
    expect(server.sent, contains('POST rest/v1/log_lines'));
  });

  test('a cancelled sign-in says nothing; a failed one says why', () async {
    final cancelled = model(
      Server(),
      google: () async => throw const SignInCancelled(),
    );
    await cancelled.signIn();
    expect(cancelled.ui.signedIn, isFalse);
    expect(cancelled.ui.notice, isNull);

    final offline = model(Server()..offline = true);
    await offline.signIn();
    expect(offline.ui.notice, 'No connection, so you are not signed in.');

    final broken = model(Server(), google: () async => throw StateError('x'));
    await broken.signIn();
    expect(broken.ui.notice, 'Could not sign in. Try again in a minute.');
  });

  test('backup waits while offline and differs from a longer backup', () async {
    final server = Server()..offline = true;
    final m = model(
      server,
      log: '${liftingLines.first}\n'.codeUnits,
      signedIn: true,
    );
    await m.backUp();
    expect(m.ui.backup, BackupState.offline);
    expect(backupLine(m.ui), isNot(contains('Last backed up')));

    server
      ..offline = false
      ..backup = liftingLines.reversed.toList();
    await m.backUp();
    expect(m.ui.backup, BackupState.diverged);
    expect(m.ui.seq, liftingLines.length);
  });

  test('restore says what it did, or why nothing changed', () async {
    final restored = <String>[];
    final m = model(
      Server(backup: liftingLines),
      restoreLog: (text) async {
        restored.add(text);
        return liftingLines.length;
      },
      signedIn: true,
    );
    await m.restore();
    expect(restored.single, '${liftingLines.join('\n')}\n');
    expect(
      m.ui.notice,
      'Restored ${liftingLines.length} log entries from your backup.',
    );
    expect(m.ui.noticeFrom, AccountBusy.restoring);

    final empty = model(Server(), signedIn: true);
    await empty.restore();
    expect(empty.ui.notice, 'Your backup is empty, so nothing changed.');

    final noProgram = model(
      Server(backup: liftingLines),
      restoreLog: (_) async =>
          throw const Refused('No program found in that log'),
      signedIn: true,
    );
    await noProgram.restore();
    expect(
      noProgram.ui.notice,
      'Your backup holds no program, so nothing changed.',
    );
  });

  test('sign out forgets the session at once', () async {
    final server = Server();
    final m = model(server, signedIn: true);
    m.signOut();
    expect(m.ui.signedIn, isFalse);
    expect(m.account.session, isNull);
    await m.net.idle;
    expect(server.sent, ['POST auth/v1/logout']);
  });
}
