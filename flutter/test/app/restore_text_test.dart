import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';

import 'fakes.dart';

final t0 = Stamp.parse('2030-03-11T07:00:00-08:00');

/// A synthetic backup: a started log and a weigh-in, as the server would
/// hand its lines back, with no final newline and a blank line inside.
String backup() {
  final s = Store();
  s.dispatch(
    t0.minusDays(3),
    (_) =>
        Commands.setup({for (final l in Lift.values) l: 135}, Programs.gzclp),
  );
  s.dispatch(
    t0.minusDays(2),
    (st) => Commands.logBodyWeight(st, null, t0.minusDays(2), 181.4),
  );
  final lines = logLines(s.bytes);
  return [lines.first, '', ...lines.skip(1)].join('\n');
}

void main() {
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('restore');
    file = File('${dir.path}/$logName');
  });
  tearDown(() => dir.delete(recursive: true));

  List<Event> cup(int n) => [WaterLogged(id: 'c$n', at: t0.format(), ml: 250)];

  test('a backup replaces the log as read, keeps the old one aside, and '
      'never asks for a backup of itself', () async {
    final model = await openModel(dir, Clock(t0));
    var appended = 0;
    model.appended = () => appended++;
    await model.apply(cup(1));
    expect(appended, 1);
    final before = file.readAsBytesSync();

    final text = backup();
    final n = await model.restoreText(text);

    expect(n, logLines(utf8.encode('$text\n')).length);
    final now = file.readAsBytesSync();
    expect(now.take(text.length + 1), utf8.encode('$text\n'));
    expect(
      File('${file.path}.replaced-20300311T070000').readAsBytesSync(),
      before,
    );
    expect(model.state.started, isTrue);
    expect(model.state.bodyWeights.values.single.lb, 181.4);
    expect(await model.bytes(), now);
    expect(appended, 1);
  });

  test('a backup with no program is refused and changes nothing', () async {
    final model = await openModel(dir, Clock(t0));
    await model.apply(cup(1));
    final before = file.readAsBytesSync();
    await expectLater(
      model.restoreText(LogCodec.encode(Entry(1, t0, cup(2).single))),
      throwsA(isA<Refused>()),
    );
    expect(file.readAsBytesSync(), before);
    expect(dir.listSync().whereType<File>().length, 1);
    expect(model.state.started, isFalse);
  });

  test('a second restore in the same second keeps the first log too', () async {
    final model = await openModel(dir, Clock(t0));
    await model.apply(cup(1));
    await model.restoreText(backup());
    await model.restoreText(backup());
    expect(File('${file.path}.replaced-20300311T070000').existsSync(), isTrue);
    expect(
      File('${file.path}.replaced-20300311T070000-2').existsSync(),
      isTrue,
    );
  });
}
