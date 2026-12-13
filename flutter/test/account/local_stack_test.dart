import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/backup.dart';
import 'package:repsilon/account/lifts.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/home/format.dart' show thousands;
import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/events.dart' show LogCodec;
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/store.dart';

import '../social/people.dart';
import 'account_cases_test.dart' show fold;

/// The Dart account against the local stack (`supabase start`), as
/// `LocalStackTest.kt` runs the Kotlin one: skipped unless the stack's
/// values are in the environment, failing instead under
/// `LOCAL_STACK=required`, as CI's database job sets it.
void main() {
  const names = ['API_URL', 'PUBLISHABLE_KEY', 'JWT_SECRET', 'DB_URL'];
  final env = {for (final n in names) n: Platform.environment[n]};
  final missing = [
    for (final MapEntry(:key, :value) in env.entries)
      if (value == null || value.isEmpty) key,
  ];
  final required = Platform.environment['LOCAL_STACK'] == 'required';

  setUpAll(() => HttpOverrides.global = null);

  test('requests reach a real server, not the test binding', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(
      (r) => r.response
        ..statusCode = 201
        ..close(),
    );
    final reply = await httpTransport(
      'GET',
      'http://127.0.0.1:${server.port}/rest/v1/x',
      const {},
      null,
    );
    expect(reply.code, 201);
  });

  test('the stack is there when CI says it is', () {
    expect(missing, isEmpty, reason: 'the local stack values are missing');
  }, skip: !required);

  final traffic = <String>[];
  String seen() => traffic.join('\n');
  final api = Supabase(env['API_URL'] ?? '', env['PUBLISHABLE_KEY'] ?? '', (
    method,
    url,
    headers,
    body,
  ) async {
    final at = '$method ${url.replaceFirst(env['API_URL'] ?? '', '')}';
    try {
      final r = await httpTransport(method, url, headers, body);
      final text = r.body.length > 300 ? r.body.substring(0, 300) : r.body;
      traffic.add('$at -> ${r.code} $text');
      return r;
    } on Object catch (e) {
      traffic.add('$at threw $e');
      rethrow;
    }
  });

  Future<String> psql(String sql) async {
    final r = await Process.run('psql', [
      env['DB_URL']!,
      '-qtAX',
      '-v',
      'ON_ERROR_STOP=1',
      '-c',
      sql,
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    return (r.stdout as String).trim();
  }

  String b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  Future<String> jwt(String sub, int exp) async {
    final head = b64(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
    final body = b64(
      utf8.encode(
        '{"sub":"$sub","role":"authenticated","aud":"authenticated","exp":$exp}',
      ),
    );
    final dir = await Directory.systemTemp.createTemp('jwt');
    final file = File('${dir.path}/in')..writeAsStringSync('$head.$body');
    final r = await Process.run('openssl', [
      'dgst',
      '-sha256',
      '-hmac',
      env['JWT_SECRET']!,
      '-binary',
      file.path,
    ], stdoutEncoding: null);
    await dir.delete(recursive: true);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return '$head.$body.${b64(r.stdout as List<int>)}';
  }

  Future<Session> user(int n) async {
    final id =
        '00000000-0000-4000-8000-0000000000${(0xd0 + n).toRadixString(16)}';
    await psql(
      "delete from auth.users where id = '$id'; "
      "insert into auth.users (id, aud, role) values ('$id', 'authenticated', 'authenticated')",
    );
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    return Session(
      await jwt(id, exp),
      'none',
      exp,
      id,
      email: 'user$n@example.com',
    );
  }

  final now = Stamp.parse('2026-11-30T19:00:00-08:00');

  Future<(AccountModel, LogFile)> phone(Directory dir, Session s) async {
    final log = LogFile(File('${dir.path}/$logName'));
    final model = AccountModel(
      prefs: MemoryStore(),
      api: api,
      bytes: log.bytes,
      state: () => lifting,
      restoreLog: (text) => log.restore(javaUtf8(text), now),
      now: () => now,
      offsetOf: (_) => -8 * 3600,
      google: () => throw UnimplementedError(),
      forget: () async {},
    );
    model.account.adopt(s);
    return (model, log);
  }

  test('a backup restored to an empty phone folds to the same history', () async {
    final s = await user(1);
    final lines = [
      for (final l in liftingLines) l.replaceAll(r'\ud800', r'\u00e9'),
      for (var i = liftingLines.length + 1; i <= 2600; i++)
        '{"v":2,"seq":$i,"ts":"2026-11-30T18:42:05-08:00","type":"water","ml":250}',
    ];
    final dir = await Directory.systemTemp.createTemp('local-stack');
    addTearDown(() => dir.delete(recursive: true));
    final a = Directory('${dir.path}/a')..createSync();
    final b = Directory('${dir.path}/b')..createSync();
    File('${a.path}/$logName').writeAsStringSync('${lines.join('\n')}\n');

    final sender = Account(api, MemoryStore())..adopt(s);
    final backup = Backup(api, sender);
    final sent = await backup.run(
      await File('${a.path}/$logName').readAsBytes(),
    );
    expect(
      sent,
      isA<BackupDone>().having((d) => d.lines, 'lines', lines.length),
      reason: seen(),
    );
    expect(
      await Lifts(api, sender, MemoryStore()).sync(lifting, now),
      LiftsResult.done,
      reason: seen(),
    );
    expect(Backup.lines(javaUtf8(await backup.download())), lines);

    final (empty, emptyLog) = await phone(b, s);
    await empty.backUp(byUser: false);
    await empty.net.idle;
    expect(empty.ui.backup, BackupState.diverged, reason: seen());
    expect(empty.ui.seq, lines.length);
    await empty.restore();
    await empty.net.idle;
    expect(
      empty.ui.notice,
      reason: seen(),
      'Restored ${thousands(lines.where((l) => LogCodec.decode(l) != null).length)} log entries from your backup.',
    );
    final restored = kotlinLines(readLogText(await emptyLog.bytes()));
    const today = Day(2026, 11, 30);
    expect(digest(restored, today), digest(lines, today));
    expect(fold(restored).sessions, hasLength(lifting.sessions.length));

    await empty.deleteAccount();
    await empty.net.idle;
    expect(empty.account.session, isNull);
    expect(
      await psql("select count(*) from auth.users where id = '${s.userId}'"),
      '0',
    );
  }, skip: missing.isNotEmpty);
}
