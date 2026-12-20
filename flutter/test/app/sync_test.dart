import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/mirror.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'fakes.dart';

final t0 = Stamp.parse('2030-03-11T07:00:00-08:00');

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sync');
    file = File('${dir.path}/$logName');
  });
  tearDown(() => dir.delete(recursive: true));

  final started = Commands.setup({
    for (final l in Lift.values) l: 135,
  }, Programs.gzclp);
  List<Event> cup(int n) => [WaterLogged(id: 'c$n', at: t0.format(), ml: 250)];
  Prefs chosen() => Prefs(MemoryStore())..folderUri = tree;

  test('each line reaches the folder, one sync at a time', () async {
    final folder = FakeFolder();
    final model = await openModel(
      dir,
      Clock(t0),
      prefs: chosen(),
      folder: folder,
    );
    await model.apply(started);
    for (var n = 0; n < 5; n++) {
      await model.apply(cup(n));
      if (n.isEven) await model.syncLater();
    }
    await Future.wait([model.syncLater(), model.syncLater()]);
    expect(folder.log, file.readAsBytesSync());
    expect(model.prefs.lastSyncError, isNull);
    expect(model.prefs.lastSyncMillis, t0.epochSecond * 1000);
  });

  test('a folder another device appended to is left alone until restored '
      'from', () async {
    final folder = FakeFolder();
    final model = await openModel(
      dir,
      Clock(t0),
      prefs: chosen(),
      folder: folder,
    );
    await model.apply(started);
    await model.syncLater();
    final elsewhere = await Directory('${dir.path}/elsewhere').create();
    file.copySync('${elsewhere.path}/$logName');
    final device = await openModel(elsewhere, Clock(t0));
    await device.apply(cup(9));
    final foreign = File('${elsewhere.path}/$logName').readAsBytesSync();
    folder.log = List.of(foreign);
    await model.apply(cup(1));
    await model.syncLater();
    expect(folder.log, foreign);
    expect(model.syncRefused, isTrue);
    expect(model.prefs.lastSyncError, notHere);
    await model.restore();
    final lines = utf8.decode(foreign).split('\n').where((l) => l.isNotEmpty);
    expect(model.notice, 'Restored ${lines.length} log entries');
    expect(model.syncRefused, isFalse);
    expect(folder.log!.sublist(0, foreign.length), foreign);
    expect(folder.log, file.readAsBytesSync());
    expect(model.state.water.keys, ['c9']);
  });

  test(
    'a folder picked to restore from is kept only once its log loaded',
    () async {
      final folder = FakeFolder();
      final model = await openModel(dir, Clock(t0), folder: folder);
      await model.restore();
      expect(model.notice, isNull, reason: 'no folder picked');
      folder.picks = tree;
      folder.log = utf8.encode('not a log\n');
      await model.restore();
      expect(model.restoreFailed, isTrue);
      expect(model.notice, 'No program found in that log');
      expect(model.prefs.folderUri, isNull);
      expect(model.restoring, isFalse);
      final other = await openModel(
        await Directory('${dir.path}/other').create(),
        Clock(t0),
      );
      await other.apply(started);
      folder.log = File('${dir.path}/other/$logName').readAsBytesSync();
      await model.restore();
      expect(model.restoring, isFalse);
      expect(model.restoreFailed, isFalse);
      expect(model.prefs.folderUri, tree);
      expect(model.folderName, 'Sync');
      expect(model.state.started, isTrue);
    },
  );

  test('a carried-over folder without its grant is an error, and stays '
      'chosen', () async {
    final model = await openModel(
      dir,
      Clock(t0),
      prefs: chosen(),
      folder: FakeFolder()..granted = false,
    );
    await model.apply(started);
    await model.syncLater();
    expect(model.prefs.lastSyncError, 'Permission Denial: no grant for $tree');
    expect(model.prefs.folderUri, tree);
  });

  test('choosing a folder syncs the whole log into it', () async {
    final folder = FakeFolder()..picks = tree;
    final model = await openModel(dir, Clock(t0), folder: folder);
    await model.apply(started);
    expect(folder.log, isNull, reason: 'no folder yet');
    await model.chooseFolder();
    await model.syncLater();
    expect(model.prefs.folderUri, tree);
    expect(model.folderName, 'Sync');
    expect(folder.log, file.readAsBytesSync());
  });

  test('a restore keeps both logs it replaced in one second', () async {
    final folder = FakeFolder();
    final model = await openModel(
      dir,
      Clock(t0),
      prefs: chosen(),
      folder: folder,
    );
    await model.apply(started);
    final mine = file.readAsBytesSync();
    folder.log = mine;
    await model.restore();
    await model.restore();
    final stamp = '20300311T070000';
    expect(File('${file.path}.replaced-$stamp').readAsBytesSync(), mine);
    expect(File('${file.path}.replaced-$stamp-2').existsSync(), isTrue);
    expect(File('${file.path}.replaced-$stamp-3').existsSync(), isFalse);
  });

  test(
    'bg.merge-on-open: opening and each restore write the merge pass',
    () async {
      final first = await openModel(dir, Clock(t0));
      await first.apply(started);
      await first.apply([
        const ExerciseDefine(
          exercise: 'pull_ups',
          name: 'Pull-ups',
          lower: false,
        ),
      ]);
      final pending = Commands.merge(first.state);
      expect(pending, isNotEmpty);
      final before = file.readAsBytesSync().length;

      final model = await openModel(dir, Clock(t0));
      expect(Commands.merge(model.state), isNotEmpty);
      await model.open();
      expect(Commands.merge(model.state), isEmpty);
      final added = utf8.decode(file.readAsBytesSync().sublist(before));
      expect(added.trim().split('\n'), hasLength(pending.length));

      final folder = FakeFolder()..picks = tree;
      final other = await Directory('${dir.path}/other').create();
      final source = await openModel(other, Clock(t0));
      await source.apply(started);
      await source.apply([
        const ExerciseDefine(
          exercise: 'pull_ups',
          name: 'Pull-ups',
          lower: false,
        ),
      ]);
      folder.log = File('${other.path}/$logName').readAsBytesSync();
      final restored = await openModel(dir, Clock(t0), folder: folder);
      await restored.restore();
      expect(restored.restoreFailed, isFalse);
      expect(Commands.merge(restored.state), isEmpty);
      expect(restored.state.remappedFrom, contains('pull_ups'));
    },
  );
}
