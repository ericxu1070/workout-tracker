import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/backup.dart';
import 'package:repsilon/account/lifts.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart' show javaUtf8;
import 'package:repsilon/settings/store.dart';

const url = 'https://example.supabase.co';
const key = 'sb_publishable_test';
const now = 1796500000;

AppState fold(List<String> lines) =>
    AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);

Object? backupResult(BackupResult r) => switch (r) {
  BackupDone(:final lines) => {'done': lines},
  BackupDiverged(:final lines) => {'diverged': lines},
  BackupFull() => 'full',
  BackupServerFull() => 'server_full',
  BackupStuck(:final seq) => {'stuck': seq},
};

List<Object?> friendLift(FriendLift l) => [
  l.user,
  l.session,
  l.exercise,
  l.name,
  l.startedAt.epochSecond,
  l.startedAt.offset,
  l.e1rm,
];

const _liftsNames = {
  LiftsResult.done: 'Done',
  LiftsResult.serverFull: 'ServerFull',
  LiftsResult.full: 'Full',
};

const _answers = {
  RequestAnswer.requested: 'Requested',
  RequestAnswer.friends: 'Friends',
  RequestAnswer.notFound: 'NotFound',
  RequestAnswer.ownCode: 'OwnCode',
  RequestAnswer.tooManyPending: 'TooManyPending',
  RequestAnswer.rateLimited: 'RateLimited',
};

Object? _none(Object? _) => null;

Future<Object?> _after(Future<void> f) async {
  await f;
  return null;
}

Future<Map<String, Object?>> play(Map<String, Object?> input) async {
  final prefs = MemoryStore();
  for (final MapEntry(:key, :value) in (input['prefs']! as Map).entries) {
    await prefs.put(key as String, value);
  }
  final replies = [...(input['replies']! as List).cast<List<Object?>>()];
  final sent = <Object?>[];
  final api = Supabase(url, key, (method, url, headers, body) async {
    sent.add({
      'method': method,
      'url': url,
      'headers': [
        for (final e in headers.entries) [e.key, e.value],
      ],
      'body': body,
    });
    if (replies.isEmpty) throw const SocketException('no network');
    final r = replies.removeAt(0);
    return Reply(r[0]! as int, r[1]! as String);
  });
  final account = Account(api, prefs, now: () => now);
  final backup = Backup(api, account);
  final lifts = Lifts(api, account, prefs);
  final social = Social(api, account);
  var lines = (input['log']! as List).cast<String>();
  final results = <Object?>[];
  for (final op in (input['ops']! as List).cast<Map<String, Object?>>()) {
    String s(String k) => op[k]! as String;
    try {
      results.add(switch (op['op']) {
        'signIn' => (await account.signIn(s('idToken'), s('nonce'))).encode(),
        'adopt' => _none(account.adopt(Session.decode(s('session'))!)),
        'signOut' => account.signOut()?.encode(),
        'logout' => await _after(account.logout(Session.decode(s('session'))!)),
        'log' => () {
          lines = [...lines, ...(op['lines']! as List).cast<String>()];
          return null;
        }(),
        'backup' => backupResult(
          await backup.run(javaUtf8(lines.map((l) => '$l\n').join())),
        ),
        'head' => switch (await backup.head()) {
          null => null,
          (final seq, final line) => [seq, line],
        },
        'download' => await backup.download(),
        'deleteBackup' => await _after(backup.delete()),
        'deleteAccount' => await _after(backup.deleteAccount()),
        'lifts' =>
          _liftsNames[await lifts.sync(
            fold(lines),
            parseOffsetDateTime(s('now'))!,
          )],
        'liftsCleared' => await _after(lifts.cleared()),
        'circle' => switch (await social.circle()) {
          final c => {
            'name': c.name,
            'code': c.code,
            'friends': [
              for (final p in c.friends) [p.id, p.name],
            ],
            'incoming': [
              for (final p in c.incoming) [p.id, p.name],
            ],
            'outgoing': c.outgoing,
          },
        },
        'createProfile' => await _after(social.createProfile(s('name'))),
        'rename' => await _after(social.rename(s('name'))),
        'request' => _answers[await social.request(s('code'))],
        'accept' => await _after(social.accept(s('id'))),
        'remove' => await _after(social.remove(s('id'))),
        'history' => [
          for (final l in await social.history(s('id'))) friendLift(l),
        ],
        final other => throw StateError('unknown op $other'),
      });
    } on Waits catch (e) {
      results.add({
        'throws': 'Waits',
        'message': e.message,
        'offline': e.offline,
      });
    } on AccountException catch (e) {
      results.add({'throws': e.runtimeType.toString(), 'message': e.message});
    } on Object {
      results.add({'throws': 'other'});
    }
  }
  return {
    'sent': sent,
    'results': results,
    'prefs': {for (final k in prefs.keys.toList()..sort()) k: prefs[k]},
  };
}

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/cases/account.json').readAsStringSync(),
  ) as List).cast<Map<String, Object?>>();

  for (final c in cases) {
    final input = c['in']! as Map<String, Object?>;
    test(input['name']! as String, () async {
      final want = c['out']! as Map<String, Object?>;
      final got = await play(input);
      final sentWant = want['sent']! as List;
      final sentGot = got['sent']! as List;
      for (var i = 0; i < sentWant.length && i < sentGot.length; i++) {
        expect(sentGot[i], sentWant[i], reason: 'request $i');
      }
      expect(sentGot.length, sentWant.length, reason: 'requests');
      expect(got['results'], want['results']);
      expect(got['prefs'], want['prefs']);
    });
  }
}
