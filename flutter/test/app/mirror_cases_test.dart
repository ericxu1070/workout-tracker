import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/mirror.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'fakes.dart';

typedef Json = Map<String, Object?>;

final mergeAt = Stamp.parse('2026-06-01T12:00:00-07:00');

List<int>? _bytes(Object? b64) =>
    b64 == null ? null : base64.decode(b64 as String);

String? _b64(List<int>? bytes) => bytes == null ? null : base64.encode(bytes);

/// [case_]'s Kotlin output and what Dart did, for each case that differs.
Future<List<String>> _differ(
  Iterable<Json> cases,
  Future<Json> Function(Json) run,
) async => [
  for (final c in cases)
    if (jsonEncode(await run(c['in']! as Json)) case final got
        when got != jsonEncode(c['out']))
      '${jsonEncode(c['in'])}\n  dart:   $got\n  kotlin: ${jsonEncode(c['out'])}',
];

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/cases/mirror.json').readAsStringSync(),
  ) as List<Object?>).cast<Json>();
  Iterable<Json> of(String kind) =>
      cases.where((c) => (c['in']! as Json)['kind'] == kind);

  test('a sync writes what Mirror.sync writes', () async {
    final wrong = await _differ(of('sync'), (input) async {
      final folder = FakeFolder(_bytes(input['folder']));
      final prefs = Prefs(MemoryStore())..folderUri = tree;
      final ok = await Mirror(
        folder,
        prefs,
        () => mergeAt,
      ).sync(_bytes(input['local'])!);
      return {
        'ok': ok,
        'error': prefs.lastSyncError,
        'folder': _b64(folder.log),
      };
    });
    expect(of('sync'), hasLength(greaterThan(90)));
    expect(wrong.take(3), isEmpty, reason: '${wrong.length} differ');
  });

  test(
    'a restore writes what Store.restore and the sync after it write',
    () async {
      final root = await Directory.systemTemp.createTemp('restore');
      addTearDown(() => root.delete(recursive: true));
      var n = 0;
      final wrong = await _differ(of('restore'), (input) async {
        final dir = await Directory('${root.path}/${n++}').create();
        final file = File('${dir.path}/$logName');
        if (_bytes(input['local']) case final local?) {
          await file.writeAsBytes(local);
        }
        final folder = FakeFolder();
        final prefs = Prefs(MemoryStore())..folderUri = tree;
        final model = await openModel(
          dir,
          Clock(mergeAt),
          prefs: prefs,
          folder: folder,
        );
        for (final f in input['folders']! as List<Object?>) {
          folder.log = _bytes(f);
          prefs.lastSyncError = null;
          await model.restore();
        }
        final replaced = [
          for (final f in dir.listSync().whereType<File>())
            if (f.uri.pathSegments.last.startsWith('$logName.replaced-')) f,
        ]..sort((a, b) => a.path.compareTo(b.path));
        return {
          'notice': model.notice,
          'failed': model.restoreFailed,
          'error': prefs.lastSyncError,
          'log': _b64(file.existsSync() ? file.readAsBytesSync() : null),
          'replaced': [for (final f in replaced) _b64(f.readAsBytesSync())],
          'folder': _b64(folder.log),
        };
      });
      expect(of('restore'), hasLength(greaterThan(20)));
      expect(wrong.take(3), isEmpty, reason: '${wrong.length} differ');
    },
  );
}
