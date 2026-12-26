import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account.dart';
import 'package:repsilon/account/account_model.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/supabase.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart' show accountOf;
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import '../app/fakes.dart';
import '../log/digest.dart';

final t0 = Stamp.parse('2026-12-26T09:00:00-08:00');

/// `log_lines` by the server's own rules (20261128000000_accounts_backup_
/// friends.sql): lines 1 to N with none missing, each a JSON object saying
/// its own number, a stored line sent again only word for word.
final class LogServer {
  final lines = <String>[];

  /// Answers this many uploads, then loses the network.
  int? uploads;

  Future<Reply> call(
    String method,
    String url,
    Map<String, String> headers,
    String? body,
  ) async {
    final uri = Uri.parse(url);
    if (!uri.path.endsWith('log_lines')) {
      return Reply(method == 'GET' ? 200 : 201, method == 'GET' ? '[]' : '');
    }
    if (method == 'GET') {
      final after = uri.queryParameters['seq']?.substring('gt.'.length);
      final rows = [
        for (final (i, l) in lines.indexed)
          if (i + 1 > int.parse(after ?? '0')) {'seq': i + 1, 'line': l},
      ];
      return Reply(
        200,
        jsonEncode(
          uri.queryParameters['order'] == 'seq.desc'
              ? rows.reversed.take(1).toList()
              : rows.take(int.parse(uri.queryParameters['limit']!)).toList(),
        ),
      );
    }
    if (uploads case final left?) {
      if (left == 0) throw const SocketException('offline');
      uploads = left - 1;
    }
    final next = [...lines];
    for (final row in (jsonDecode(body!) as List).cast<Map>()) {
      final seq = row['seq'] as int;
      final line = row['line'] as String;
      if (utf8.encode(line).length > 16384 ||
          (jsonDecode(line) as Map)['seq'] != seq) {
        return const Reply(400, '{"code":"23514","message":"violates check"}');
      }
      if (seq <= next.length) {
        if (next[seq - 1] != line) {
          return const Reply(400, '{"message":"log_conflict"}');
        }
      } else if (seq == next.length + 1) {
        next.add(line);
      } else {
        return const Reply(400, '{"message":"log_gap"}');
      }
    }
    lines
      ..clear()
      ..addAll(next);
    return const Reply(201, '');
  }
}

WaterLogged cup(int n) =>
    WaterLogged(id: 'wt$n', at: t0.plusSeconds(n).format(), ml: 250);

/// One line of the log, as the app writes it.
String line(int seq, Event e) =>
    LogCodec.encode(Entry(seq, t0.plusSeconds(seq), e));

String cupLine(int seq, int n) => line(seq, cup(n));

/// A program and a workout with one squat set, open.
Store lifting() {
  final store = Store()
    ..dispatch(
      t0,
      (_) => Commands.setup({
        Lift.squat: 225,
        Lift.bench: 155,
        Lift.deadlift: 275,
        Lift.ohp: 95,
      }, Programs.gzclp),
    );
  for (Exercise? ex; (ex = Commands.missingWeight(store.state)) != null;) {
    store.dispatch(t0, (s) => Commands.startingWeight(s, ex!, 50));
  }
  return store
    ..dispatch(t0, (s) => Commands.start(s, t0))
    ..dispatch(t0.plusSeconds(60), (s) => squat(s, 1));
}

List<Event> squat(AppState s, int set) => Commands.logSet(
  s,
  s.sessionExercises().first,
  set,
  3,
  190,
  t0.plusSeconds(60 * set),
  {for (final t in Tier.values) t: 90},
);

void main() {
  late Directory phone;
  late Directory empty;
  late LogServer server;

  setUp(() {
    phone = Directory.systemTemp.createTempSync('phone');
    empty = Directory.systemTemp.createTempSync('empty');
    server = LogServer();
  });
  tearDown(() {
    phone.deleteSync(recursive: true);
    empty.deleteSync(recursive: true);
  });

  Future<(AppModel, AccountModel)> open(Directory dir) async {
    final clock = Clock(t0.plusSeconds(7200));
    final model = await openModel(dir, clock, prefs: Prefs(MemoryStore()));
    final account = accountOf(model, MemoryStore(), server.call)
      ..account.adopt(
        const Session('a', 'r', 1999999999, 'me', email: 'sam@example.com'),
      );
    return (model, account);
  }

  File logOf(Directory dir) => File('${dir.path}/$logName');

  List<String> read(Directory dir) =>
      const LineSplitter().convert(logOf(dir).readAsStringSync());

  Map<String, Object?> unnumbered(String line) =>
      (jsonDecode(line) as Map).cast<String, Object?>()..remove('seq');

  /// Backs [log] up from one phone, restores it on an empty one, and checks
  /// that no entry was lost, doubled or changed on the way.
  Future<void> roundTrip(List<String> log) async {
    final text = '${log.join('\n')}\n';
    logOf(phone).writeAsStringSync(text);
    final (here, account) = await open(phone);
    await account.backUp();
    expect(account.ui.backup, BackupState.idle);
    expect(server.lines.map(unnumbered), log.map(unnumbered));
    expect(logOf(phone).readAsStringSync(), text, reason: 'the log file');

    final (there, other) = await open(empty);
    await other.restore();
    expect(read(empty), server.lines);
    expect(other.ui.backup, BackupState.idle);
    String shown(AppModel m) =>
        stateDigest(m.state.copyWith(lastSeq: 0), t0.date);
    expect(shown(there), isNot('threw'));
    expect(shown(there), shown(here));
  }

  test('two open copies numbered their entries alone: all of them back up, '
      'and a restore gives the same workout', () async {
    final before = lifting().bytes;
    final one = Store(before);
    final two = Store(before);
    String said(Entry e) => LogCodec.encode(e);
    final log = [
      ...const LineSplitter().convert(utf8.decode(before)),
      ...two.dispatch(t0.plusSeconds(100), (_) => [cup(100)]).map(said),
      ...two.dispatch(t0.plusSeconds(120), (s) => squat(s, 2)).map(said),
      ...one.dispatch(t0.plusSeconds(120), (s) => squat(s, 2)).map(said),
      ...two.dispatch(t0.plusSeconds(130), (_) => [cup(130)]).map(said),
      ...one.dispatch(t0.plusSeconds(140), (_) => [cup(140)]).map(said),
      ...one.dispatch(t0.plusSeconds(180), (s) => squat(s, 3)).map(said),
    ];
    final numbers = [for (final l in log) LogCodec.seqOf(l)!];
    expect(numbers.toSet().length, lessThan(numbers.length));
    await roundTrip(log);
  });

  test('a log whose numbers jump ahead backs up', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    await roundTrip([
      ...log,
      cupLine(log.length + 5, 100),
      cupLine(log.length + 6, 101),
    ]);
  });

  test('what the backup already holds still matches, and entries logged '
      'after the repeats go up too', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    final n = log.length;
    server.lines.addAll(log);
    logOf(phone).writeAsStringSync(
      '${[...log, cupLine(n + 1, 1), cupLine(n + 1, 2)].join('\n')}\n',
    );
    final (model, account) = await open(phone);
    await account.backUp();
    expect(account.ui.backup, BackupState.idle);
    expect(server.lines.take(n), log);
    expect(server.lines.length, n + 2);

    await model.apply([cup(3)]);
    await account.backUp();
    expect(account.ui.backup, BackupState.idle);
    expect(server.lines.length, n + 3);
    expect(server.lines.map(unnumbered), read(phone).map(unnumbered));

    final (_, reopened) = await open(phone);
    await reopened.backUp();
    expect(reopened.ui.backup, BackupState.idle);
    expect(server.lines.length, n + 3);
  });

  test('a backup cut off halfway goes on where it stopped', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    final all = [
      ...log,
      for (var i = 0; i < 2500; i++) cupLine(log.length + 1 + i ~/ 2, i),
    ];
    logOf(phone).writeAsStringSync('${all.join('\n')}\n');
    server.uploads = 2;
    final (_, account) = await open(phone);
    await account.backUp();
    expect(account.ui.backup, BackupState.offline);
    expect(server.lines.length, 2000);

    server.uploads = null;
    final (_, reopened) = await open(phone);
    await reopened.backUp();
    expect(reopened.ui.backup, BackupState.idle);
    expect(server.lines.map(unnumbered), all.map(unnumbered));
  });

  test('a backup that holds other entries is still asked about', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    final n = log.length;
    server.lines.addAll([...log, cupLine(n + 1, 1), cupLine(n + 2, 9)]);
    final held = [...server.lines];
    logOf(phone).writeAsStringSync(
      '${[...log, cupLine(n + 1, 1), cupLine(n + 1, 2)].join('\n')}\n',
    );
    final (_, account) = await open(phone);
    await account.backUp();
    expect(account.ui.backup, BackupState.diverged);
    expect(server.lines, held);
  });

  test('a line that cannot be read stops the backup there, with the lines '
      'before it sent', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    final n = log.length;
    logOf(phone).writeAsStringSync(
      '${[...log, cupLine(n + 1, 1), cupLine(n + 1, 2), '{"v":2,"seq":${n + 2},"ts', cupLine(n + 2, 3)].join('\n')}\n',
    );
    final (_, account) = await open(phone);
    await account.backUp();
    expect(account.ui.backup, BackupState.stuck);
    expect(account.ui.seq, n + 3);
    expect(server.lines.length, n + 2);
  });

  test('a line with no number of its own, or none that is a number, stops the '
      'backup and is not changed', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    for (final odd in [
      '{"v":2,"ts":"${t0.format()}","type":"note","text":"\\"seq\\":3,"}',
      '{"v":2,"seq":null,"ts":"${t0.format()}","type":"note"}',
      '{"v":2,"seq":1.5,"ts":"${t0.format()}","type":"note"}',
      '{"v":2,"seq":"x","ts":"${t0.format()}","type":"note"}',
    ]) {
      server.lines.clear();
      final text = '${[...log, odd, cupLine(log.length + 1, 1)].join('\n')}\n';
      logOf(phone).writeAsStringSync(text);
      final (_, account) = await open(phone);
      await account.backUp();
      expect(account.ui.backup, BackupState.stuck, reason: odd);
      expect(account.ui.seq, log.length + 1);
      expect(server.lines, log);
      expect(logOf(phone).readAsStringSync(), text);
    }
  });

  test('only the number of the entry changes, not the same text in a '
      'name', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    final n = log.length;
    final move = ExerciseDefine(
      exercise: 'odd',
      name: '{"v":2,"seq":${n + 1}, "seq":${n + 1},',
      lower: false,
    );
    await roundTrip([...log, cupLine(n + 1, 1), line(n + 1, move)]);
    expect(LogCodec.decode(server.lines.last)!.seq, n + 2);
    expect(
      (LogCodec.decode(server.lines.last)!.event as ExerciseDefine).name,
      move.name,
    );
  });

  test('the length limit counts the text that is sent', () async {
    final log = const LineSplitter().convert(utf8.decode(lifting().bytes));
    String long(int seq, int bytes) {
      final head =
          '{"v":2,"seq":$seq,"ts":"${t0.format()}","type":"note","t":"';
      return '$head${'x' * (bytes - head.length - 2)}"}';
    }

    final cups = [for (var i = log.length; i < 999; i++) cupLine(i + 1, i)];
    Future<BackupState> sent(String last) async {
      logOf(phone).writeAsStringSync('${[...log, ...cups, last].join('\n')}\n');
      final (_, account) = await open(phone);
      await account.backUp();
      return account.ui.backup;
    }

    expect(await sent(long(999, 16384)), BackupState.stuck);
    expect(server.lines.length, 999);
    expect(await sent(long(10000, 16385)), BackupState.idle);
    expect(server.lines.last.length, 16384);
  });

  test('a set deleted right after a log with repeats is opened is gone in the '
      'open app, after a restart and on a restored phone', () async {
    final before = lifting().bytes;
    final one = Store(before);
    final two = Store(before);
    final log = [
      ...const LineSplitter().convert(utf8.decode(before)),
      for (final n in [100, 101, 102])
        ...two
            .dispatch(t0.plusSeconds(n), (_) => [cup(n)])
            .map(LogCodec.encode),
      ...one
          .dispatch(t0.plusSeconds(120), (s) => squat(s, 2))
          .map(LogCodec.encode),
      ...one
          .dispatch(
            t0.plusSeconds(600),
            (s) => Commands.end(s, t0.plusSeconds(600), null),
          )
          .map(LogCodec.encode),
    ];
    logOf(phone).writeAsStringSync('${log.join('\n')}\n');
    final (model, account) = await open(phone);
    final deleted = await model.apply(
      Commands.delete(
        model.state,
        WorkoutDeletion(model.state.sessions.single.id),
      ).sublist(1),
    );
    expect(model.state.sessions.single.sets, hasLength(1));
    expect(deleted.single.seq, log.length + 1, reason: 'numbered by its place');
    await account.backUp();

    String shown(AppModel m) => stateDigest(m.state, t0.date);
    final (reloaded, _) = await open(phone);
    final (restored, other) = await open(empty);
    await other.restore();
    expect(shown(reloaded), shown(model));
    expect(shown(restored), shown(model));
  });

  test('a set deleted after its workout ended stays deleted, though its '
      'number is lower than the end\'s', () async {
    final before = lifting().bytes;
    final log = const LineSplitter().convert(utf8.decode(before));
    final done = Store(before);
    final end = done.dispatch(
      t0.plusSeconds(600),
      (s) => Commands.end(s, t0.plusSeconds(600), null),
    );
    final clear = Commands.delete(
      done.state,
      WorkoutDeletion(done.state.sessions.single.id),
    );
    await roundTrip([
      ...log,
      ...end.map(LogCodec.encode),
      line(log.length + 1, clear.single),
    ]);
  });
}
