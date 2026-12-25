import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';

import '../log/digest.dart';

import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';

import '../log/golden_test.dart' show goldenDigest;
import 'fakes.dart';

const fixtures = 'test/fixtures/logs';
final t0 = Stamp.parse('2030-03-11T07:00:00-08:00');
final today = Day(2030, 3, 15);

BodyWeightLogged weighIn(Stamp at, double lb) => BodyWeightLogged(
  entryId: 'w${at.epochSecond}',
  at: at.format(),
  weight: lb,
);

/// The same taps on the pure store, whose bytes the commands scripts prove
/// equal to Kotlin's.
List<int> pure(List<(Stamp, List<Event>)> taps, [List<int> start = const []]) {
  final s = Store(start);
  for (final (at, events) in taps) {
    s.dispatch(at, (_) => events);
  }
  return s.bytes;
}

String digestOf(List<int> bytes) => digest(logLines(bytes), today);

void main() {
  late Directory dir;
  late File file;
  final clock = Clock(t0);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('log');
    file = File('${dir.path}/$logName');
    clock.now = t0;
  });
  tearDown(() => dir.delete(recursive: true));

  final started = Commands.setup({
    for (final l in Lift.values) l: 135,
  }, Programs.gzclp);

  test('each tap is appended, synced, then shown', () async {
    final model = await openModel(dir, clock);
    var shown = 0;
    model.addListener(() => shown++);
    final first = model.apply(started);
    expect(shown, 0, reason: 'nothing shows before it is on disk');
    expect(await first, hasLength(started.length));
    final w = weighIn(t0.plusSeconds(60), 181.4);
    await model.apply([w], at: t0.plusSeconds(60));
    expect(shown, 2);
    expect(
      file.readAsBytesSync(),
      pure([
        (t0, started),
        (t0.plusSeconds(60), [w]),
      ]),
    );
    expect(model.state.lastSeq, started.length + 1);
  });

  test(
    'a second tap while the first is being written writes nothing',
    () async {
      final model = await openModel(dir, clock);
      await model.apply(started);
      final cup = WaterLogged(id: 'c1', at: t0.format(), ml: 250);
      final again = WaterLogged(id: 'c2', at: t0.format(), ml: 250);
      final first = model.apply([cup]);
      final second = model.apply([again]);
      expect(await second, isEmpty);
      expect(await first, hasLength(1));
      expect(model.state.water.keys, ['c1']);
      expect(
        await model.apply([again]),
        hasLength(1),
        reason: 'once it landed',
      );
      expect(
        file.readAsBytesSync(),
        pure([
          (t0, started),
          (t0, [cup]),
          (t0, [again]),
        ]),
      );
    },
  );

  test('an append the disk refuses shows nothing, and the next one lands '
      'in its place', () async {
    final model = await openModel(dir, clock);
    await model.apply(started);
    final cup = WaterLogged(id: 'c1', at: t0.format(), ml: 250);
    await Process.run('chmod', ['a-w', file.path]);
    await expectLater(model.apply([cup]), throwsA(isA<FileSystemException>()));
    expect(model.state.water, isEmpty);
    expect(model.state.lastSeq, started.length);
    await Process.run('chmod', ['u+w', file.path]);
    expect(await model.apply([cup]), hasLength(1));
    expect(
      file.readAsBytesSync(),
      pure([
        (t0, started),
        (t0, [cup]),
      ]),
    );
  });

  test('a restart reads back the same log and goes on numbering it', () async {
    final model = await openModel(dir, clock);
    await model.apply(started);
    for (var d = 1; d <= 3; d++) {
      await model.apply([weighIn(t0.plusSeconds(d * 86400), 180.0 + d)]);
    }
    final before = file.readAsBytesSync();
    final reopened = await openModel(dir, clock);
    expect(reopened.state.lastSeq, model.state.lastSeq);
    expect(reopened.state.bodyWeights.keys, model.state.bodyWeights.keys);
    final w = weighIn(t0.plusSeconds(5 * 86400), 179.0);
    await reopened.apply([w]);
    expect(
      file.readAsBytesSync(),
      pure([
        (t0, [w]),
      ], before),
    );
    expect(
      digestOf(file.readAsBytesSync()),
      digestOf(
        pure([
          (t0, [w]),
        ], before),
      ),
    );
  });

  test('a crash mid-append loses only the line it was writing', () async {
    final model = await openModel(dir, clock);
    await model.apply(started);
    final whole = file.readAsBytesSync();
    await model.apply([weighIn(t0.plusSeconds(60), 180.0)]);
    final full = file.readAsBytesSync();
    final at = t0.plusSeconds(120);
    final w = weighIn(at, 181.0);
    for (final cut in [whole.length + 1, full.length - 1]) {
      await file.writeAsBytes(full.sublist(0, cut));
      final reopened = await openModel(dir, clock);
      expect(file.readAsBytesSync(), whole, reason: 'the torn line is cut');
      expect(reopened.state.lastSeq, started.length);
      expect(digestOf(file.readAsBytesSync()), digestOf(whole));
      await reopened.apply([w], at: at);
      expect(
        file.readAsBytesSync(),
        pure([
          (at, [w]),
        ], whole),
      );
    }
  });

  test('a log no line of which decodes is set aside as .old', () async {
    final old = utf8.encode('{"v":1,"type":"start"}\nnot json\n');
    await file.writeAsBytes(old);
    final model = await openModel(dir, clock);
    expect(model.state.started, isFalse);
    expect(file.existsSync(), isFalse);
    expect(File('${file.path}.old').readAsBytesSync(), old);
    await model.apply(started);
    expect(file.readAsBytesSync(), pure([(t0, started)]));
  });

  test('opening asks whether the log is empty without copying it', () async {
    await file.writeAsBytes(pure([(t0, started)]));
    Store.copies = 0;
    final model = await openModel(dir, clock);
    await model.open();
    await model.apply([weighIn(clock.now, 180)]);
    expect(model.state.started, isTrue);
    expect(Store.copies, 0);
  });

  test('a Kotlin log reads as Kotlin folds it, and appends after it', () async {
    final golden = File('$fixtures/golden-log.jsonl').readAsBytesSync();
    await file.writeAsBytes(golden);
    final model = await openModel(dir, clock);
    expect(digestOf(file.readAsBytesSync()), goldenDigest());
    final w = weighIn(t0, 182.2);
    await model.apply([w]);
    final after = file.readAsBytesSync();
    expect(after.sublist(0, golden.length), golden);
    expect(
      after,
      pure([
        (t0, [w]),
      ], golden),
    );
    expect(model.state.lastSeq, Store(after).state.lastSeq);
  });

  test(
    'undo and Finish workout write their lines at the times they name',
    () async {
      final model = await openModel(dir, clock);
      final taps = <(Stamp, List<Event>)>[];
      Future<void> tap(List<Event> Function(AppState) build, Stamp at) async {
        final events = build(model.state);
        taps.add((at, events));
        await model.apply(events, at: at);
      }

      await tap((_) => started, t0);
      for (
        var ex = Commands.missingWeight(model.state);
        ex != null;
        ex = Commands.missingWeight(model.state)
      ) {
        await tap((s) => Commands.startingWeight(s, ex!, 95), t0);
      }
      await tap((s) => Commands.start(s, t0), t0);
      final a = model.state.active!;
      final ex = model.state.exercises(a.program, a.day).first;
      final rest = {for (final t in Tier.values) t: 90};
      final set0 = t0.plusSeconds(300), set1 = t0.plusSeconds(600);
      await tap((s) => Commands.logSet(s, ex, 0, 5, 95, set0, rest), set0);
      await tap((s) => Commands.logSet(s, ex, 1, 5, 95, set1, rest), set1);
      final saved = model
          .state
          .active!
          .sets[(exercise: ex.id, tier: ex.tier, setIndex: 1)]!;
      final cleared = t0.plusSeconds(900);
      await tap((s) => Commands.clearSet(s, ex, 1), cleared);
      clock.now = t0.plusSeconds(960);
      await tap((s) => Commands.restoreSet(s, saved.event), saved.ts);
      expect(model.state.active!.sets.values.map((s) => s.ts), [set0, set1]);

      clock.now = set1.plusSeconds(stillLiftingAfterSec);
      expect(
        model.stillLifting,
        isNull,
        reason: 'exactly 3 hours is still lifting',
      );
      clock.now = set1.plusSeconds(stillLiftingAfterSec + 1);
      expect(model.stillLifting, set1);
      await tap((s) => Commands.end(s, set1, null), set1);
      expect(model.state.active, isNull);
      expect(model.state.sessions.last.durationSec, 600);
      expect(file.readAsBytesSync(), pure(taps));
      final lines = const LineSplitter().convert(file.readAsStringSync());
      expect(lines.last, contains('"ts":"${set1.format()}"'));
    },
  );

  test('Keep going stops the question for that workout only', () async {
    final model = await openModel(dir, clock);
    await model.apply(started);
    for (
      var ex = Commands.missingWeight(model.state);
      ex != null;
      ex = Commands.missingWeight(model.state)
    ) {
      await model.apply(Commands.startingWeight(model.state, ex, 95));
    }
    await model.apply(Commands.start(model.state, t0));
    clock.now = t0.plusSeconds(stillLiftingAfterSec + 1);
    expect(model.stillLifting, t0, reason: 'no set yet: its start');
    model.keepGoing();
    expect(model.stillLifting, isNull);
    await model.apply(Commands.end(model.state, clock.now, null));
    final next = clock.now;
    await model.apply(Commands.start(model.state, next));
    expect(model.stillLifting, isNull);
    clock.now = next.plusSeconds(stillLiftingAfterSec + 1);
    expect(model.stillLifting, next);
  });
}
