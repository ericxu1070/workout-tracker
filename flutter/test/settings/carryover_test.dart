import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/carryover.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

typedef Files = Map<String, Map<String, List<Object?>>?>;

final _session =
    '{"access":"a.b.c","refresh":"r1","expiresAt":1900000000,"userId":"u-1","email":"lifter@example.com"}';

final Files _full = {
  'gzclp': {
    'mode': ['String', 'Light'],
    'tint': ['String', 'Green'],
    'rest_t1': ['Int', 240],
    'last_sync': ['Long', 1900000000123],
    'warmups': ['Boolean', false],
    'plate_pairs_2.5': ['Int', 3],
    'birth_year': ['Int', 1991],
    'onboarding': ['String', 'done'],
    'save_to_gallery': ['Boolean', true],
    'water_goal_override_ml': ['Int', 3100],
    'stretch_routine': ['String', 'my-evening'],
  },
  'account': {
    'session': ['String', _session],
    'expired': ['Boolean', false],
    'backup': ['String', 'Idle'],
    'backupSeq': ['Long', 420],
    'lastBackup': ['Long', 1900000000999],
    'autoBackup': ['Boolean', false],
    'liftsSent': ['String', 's1\tsquat\t77'],
  },
  'celebrations': {
    'milestone': ['String', '2030-01-14:14'],
  },
};

final _calls = <MethodCall>[];

void _answer(Object? Function(String file) files) {
  _calls.clear();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(legacyChannel, (call) async {
        _calls.add(call);
        return files(call.arguments as String);
      });
}

Map<String, Object?> _dump(Stores s) => {
  for (final (name, store) in [
    ('gzclp', s.gzclp),
    ('account', s.account),
    ('celebrations', s.celebrations),
    ('carryover', s.carryover),
  ])
    for (final k in store.keys) '$name/$k': store[k],
};

List<Object?> _plain(CarryOver? d) => [
  d!.carried,
  d.skipped,
  d.missing,
  d.failed,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(legacyChannel, null),
  );

  test('full: every file carries over and only read is asked', () async {
    _answer((f) => _full[f]);
    final s = memoryStores();
    final done = await carryOver(s);
    expect(_plain(done), [19, <String>[], <String>[], <String>[]]);
    expect(_calls.map((c) => c.method).toSet(), {'read'});
    expect(_calls.map((c) => c.arguments), [
      'gzclp',
      'account',
      'celebrations',
    ]);
    final p = Prefs(s.gzclp);
    expect(p.theme, (mode: Mode.light, tint: Tint.green));
    expect(p.rest('t1'), 240);
    expect(p.rest('t2'), 120);
    expect(p.lastSyncMillis, 1900000000123);
    expect(p.warmups, false);
    expect(p.plates.pairs[2.5], 3);
    expect(p.birthYear, 1991);
    expect(p.onboarding, Prefs.onboarded);
    expect(p.saveToGallery, true);
    expect(p.waterGoalOverrideMl, 3100);
    expect(p.stretchRoutine, 'my-evening');
    final a = AccountPrefs(s.account);
    expect(a.session, _session);
    expect(a.backupSeq, 420);
    expect(a.autoBackup, false);
    expect(a.liftsSent, 's1\tsquat\t77');
    expect(a.socialSentTo, null);
    expect(CelebrationPrefs(s.celebrations).milestone, '2030-01-14:14');
    expect(s.carryover['migrated'], true);
  });

  test('empty files: nothing but the fresh-install answer', () async {
    _answer((f) => <String, Object?>{});
    final s = memoryStores();
    expect(_plain(await carryOver(s)), [1, <String>[], <String>[], <String>[]]);
    expect(_dump(s), {
      'gzclp/save_to_gallery': true,
      'carryover/migrated': true,
    });
  });

  test('no Kotlin app: every file missing, marker still written', () async {
    _answer((f) => null);
    final s = memoryStores();
    expect(_plain(await carryOver(s)), [
      0,
      <String>[],
      ['gzclp', 'account', 'celebrations'],
      <String>[],
    ]);
    expect(_dump(s), {'carryover/migrated': true});
    expect(Prefs(s.gzclp).saveToGallery, true);
  });

  test('partial: a missing file carries the rest', () async {
    _answer((f) => f == 'account' ? null : _full[f]);
    final s = memoryStores();
    expect(_plain(await carryOver(s)), [
      12,
      <String>[],
      ['account'],
      <String>[],
    ]);
    expect(AccountPrefs(s.account).session, null);
    expect(Prefs(s.gzclp).rest('t1'), 240);
    expect(s.carryover['migrated'], true);
  });

  test(
    'a failed read writes nothing, and the next launch carries all',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(legacyChannel, (call) async {
            return switch (call.arguments) {
              'account' => throw PlatformException(code: 'io'),
              final f => _full[f],
            };
          });
      final s = memoryStores();
      expect(_plain(await carryOver(s)), [
        0,
        <String>[],
        <String>[],
        ['account'],
      ]);
      expect(_dump(s), isEmpty);
      _answer((f) => _full[f]);
      expect((await carryOver(s))!.carried, 19);
      expect(AccountPrefs(s.account).session, _session);
    },
  );

  test('no channel handler is a failed read, not a crash', () async {
    final s = memoryStores();
    final done = await carryOver(s);
    expect(done!.failed, ['gzclp', 'account', 'celebrations']);
    expect(_dump(s), isEmpty);
  });

  test('wrong types and malformed entries are skipped and counted', () async {
    _answer(
      (f) => switch (f) {
        'gzclp' => {
          'warmups': ['Int', 1],
          'rest_t1': ['Long', 240],
          'last_sync': ['Int', 5],
          'mode': ['String', 7],
          'tint': 'Blue',
          'birth_year': ['Int'],
          'body_build': ['String', 'normal'],
          'onboarding': ['Float', 1.5],
          'stretch_routine': [
            'StringSet',
            <String>['a'],
          ],
          'cardio_goal_min': ['Unknown', null],
        },
        'account' => {
          'session': [
            'StringSet',
            <String>['x'],
          ],
          'expired': ['Boolean', 'yes'],
        },
        _ => null,
      },
    );
    final s = memoryStores();
    final done = await carryOver(s);
    expect(done!.skipped, [
      'gzclp/warmups',
      'gzclp/rest_t1',
      'gzclp/last_sync',
      'gzclp/mode',
      'gzclp/tint',
      'gzclp/birth_year',
      'gzclp/onboarding',
      'gzclp/stretch_routine',
      'gzclp/cardio_goal_min',
      'account/session',
      'account/expired',
    ]);
    expect(_dump(s), {
      'gzclp/body_build': 'normal',
      'gzclp/save_to_gallery': false,
      'carryover/migrated': true,
    });
    final p = Prefs(s.gzclp);
    expect(p.warmups, true);
    expect(p.rest('t1'), 180);
    expect(p.bodyBuild, 'normal');
  });

  test('unknown keys are skipped; a string set is read as a list', () async {
    _answer(
      (f) => f == 'gzclp'
          ? {
              'glass': ['Boolean', true],
              'future_key': [
                'StringSet',
                ['b', 'a'],
              ],
              'warmups': ['Boolean', false],
            }
          : null,
    );
    final s = memoryStores();
    final done = await carryOver(s);
    expect(done!.skipped, ['gzclp/glass', 'gzclp/future_key']);
    expect(_dump(s), {
      'gzclp/warmups': false,
      'gzclp/save_to_gallery': false,
      'carryover/migrated': true,
    });
  });

  test('the second run reads nothing and changes nothing', () async {
    _answer((f) => _full[f]);
    final s = memoryStores();
    await carryOver(s);
    Prefs(s.gzclp).warmups = true;
    final before = _dump(s);
    _answer(
      (f) => {
        'warmups': ['Boolean', false],
      },
    );
    expect(await carryOver(s), null);
    expect(_calls, isEmpty);
    expect(_dump(s), before);
  });

  test(
    'legacy keys become current ones and are not counted as skipped',
    () async {
      _answer(
        (f) => f == 'gzclp'
            ? {
                'theme': ['String', 'laptop'],
                'laptop_theme': [
                  'String',
                  'mode = "light"\naccent = "#ff0000"',
                ],
                'cardio_mode': ['Boolean', true],
                'water_goal_ml': ['Int', 2500],
              }
            : null,
      );
      final s = memoryStores();
      final done = await carryOver(s);
      expect(done!.skipped, isEmpty);
      expect(_dump(s), {
        'gzclp/mode': 'Light',
        'gzclp/tint': 'Orange',
        'gzclp/save_to_gallery': false,
        'gzclp/workout_mode': 1,
        'gzclp/water_goal_override_ml': 0,
        'carryover/migrated': true,
      });
    },
  );
}
