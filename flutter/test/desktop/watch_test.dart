import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/desktop/watch.dart';

final class _FakeFs {
  final existing = <String>{};
  final streams = <String, StreamController<Object?>>{};
  final armed = <List<String>>[];

  bool exists(String p) => existing.contains(p);

  Stream<Object?> watch(String p) =>
      (streams[p] = StreamController<Object?>()).stream;

  void change(String p) => streams[p]!.add(p);
}

void main() {
  testWidgets('a rename-over burst reloads once, 250 ms after its last '
      'event, and the watch re-arms before the read', (tester) async {
    final fs = _FakeFs()
      ..existing.addAll(['/home', '/home/sync', '/home/sync/log.jsonl']);
    var reads = 0;
    final watch = Watch(
      () {
        final t = logTargets('/home/sync/log.jsonl', fs.exists);
        fs.armed.add(t);
        return t;
      },
      () => reads++,
      watch: fs.watch,
    );
    expect(reads, 1);
    expect(fs.armed.single, ['/home/sync', '/home/sync/log.jsonl']);

    for (var i = 0; i < 5; i++) {
      fs.change('/home/sync');
      await tester.pump(const Duration(milliseconds: 40));
    }
    fs.change('/home/sync/log.jsonl');
    await tester.pump(const Duration(milliseconds: 249));
    expect(reads, 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(reads, 2);
    expect(fs.armed, hasLength(2));
    await tester.pump(const Duration(seconds: 1));
    expect(reads, 2);
    watch.dispose();
  });

  testWidgets('a missing folder is watched from the nearest one that '
      'exists, and picked up once it appears', (tester) async {
    final fs = _FakeFs()..existing.add('/home');
    var reads = 0;
    final watch = Watch(
      () => logTargets('/home/sync/log.jsonl', fs.exists),
      () => reads++,
      watch: fs.watch,
    );
    expect(fs.streams.keys, ['/home']);

    fs.existing.add('/home/sync');
    fs.change('/home');
    await tester.pump(const Duration(milliseconds: 250));
    expect(reads, 2);
    expect(fs.streams.keys, contains('/home/sync'));

    fs.existing.add('/home/sync/log.jsonl');
    fs.change('/home/sync');
    await tester.pump(const Duration(milliseconds: 250));
    expect(reads, 3);
    expect(fs.streams.keys, contains('/home/sync/log.jsonl'));
    watch.dispose();
  });

  test('the theme watch covers each folder a theme switch replaces', () {
    final fs = {'/s', '/s/omarchy', '/s/omarchy/current'};
    expect(themeTargets('/s/omarchy/current', fs.contains), [
      '/s/omarchy/current',
      '/s/omarchy',
    ]);
    fs.addAll([
      '/s/omarchy/current/theme',
      '/s/omarchy/current/theme/colors.toml',
    ]);
    expect(themeTargets('/s/omarchy/current', fs.contains), [
      '/s/omarchy/current',
      '/s/omarchy',
      '/s/omarchy/current/theme',
      '/s/omarchy/current/theme/colors.toml',
    ]);
    expect(themeTargets('/s/gone/current', fs.contains), ['/s']);
  });

  test('on disk: the feed follows Syncthing renaming a temp file over the '
      'log, into a folder that appears later', () async {
    final dir = await Directory.systemTemp.createTemp('desk');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/sync/gzclp-log.jsonl';
    final feed = LogFeed(path);
    addTearDown(feed.dispose);
    expect(feed.value.status, LogStatus.missing);
    var loads = 0;
    feed.addListener(() => loads++);

    Future<void> settled(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(done(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    Future<void> deliver(String text) async {
      final tmp = File('${dir.path}/sync/.syncthing.gzclp-log.jsonl.tmp');
      await tmp.writeAsString(text);
      await tmp.rename(path);
    }

    await Directory('${dir.path}/sync').create();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(loads, 0);

    await deliver('');
    await settled(() => feed.value.status == LogStatus.empty);
    expect(loads, 1);

    await deliver(
      File('test/desktop/fixtures/fixture.jsonl').readAsStringSync(),
    );
    await settled(() => feed.value.status == LogStatus.ready);
    expect(loads, 2);
    expect(feed.value.data!.workouts, 27);
    expect(feed.value.syncedAt, isNotNull);

    await deliver(
      '{"v":2,"seq":1,"ts":"2026-11-20T08:00:00-08:00","type":"water",'
      '"id":"wt1","at":"2026-11-20T08:00:00-08:00","ml":500}\n',
    );
    await settled(() => feed.value.data!.workouts == 0);
    expect(loads, 3);
    expect(feed.value.data!.water.single.v, 500);
  });
}
