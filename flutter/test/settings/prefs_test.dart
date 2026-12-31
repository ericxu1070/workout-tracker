import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/settings/carryover.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/theme.dart';

typedef Json = Map<String, Object?>;

final _cases = (jsonDecode(
  File('test/fixtures/cases/prefs.json').readAsStringSync(),
) as List<Object?>).cast<Json>();

/// The Kotlin getters' answers without Save to gallery, which the app no
/// longer has: every meal photo lives in the gallery (ADR 75).
/// The Kotlin app's answers [out], with the theme each of its tints is now;
/// its default, Blue, is this app's Iris.
String _kotlin(Object? out) {
  final o = {...out! as Json}..remove('saveToGallery');
  final theme = o['theme'] as Json;
  o['theme'] = {...theme, 'tint': _now[theme['tint']] ?? theme['tint']};
  return jsonEncode(o);
}

const _now = {
  'Blue': 'Iris',
  'Purple': 'Iris',
  'Pink': 'Iris',
  'Orange': 'Pine',
  'Green': 'Pine',
  'Teal': 'Pine',
};

Json _out(String kind) =>
    _cases.singleWhere((c) => (c['in'] as Json)['kind'] == kind)['out'] as Json;

Json values(Prefs p) => {
  'theme': {'mode': p.theme.mode.id, 'tint': p.theme.tint.id},
  'rest': {for (final t in Prefs.restDefaults.keys) t: p.rest(t)},
  'folderUri': p.folderUri,
  'lastSyncMillis': p.lastSyncMillis,
  'lastSyncError': p.lastSyncError,
  'restEndMillis': p.restEndMillis,
  'restTotalSec': p.restTotalSec,
  'restLabel': p.restLabel,
  'warmups': p.warmups,
  'showPlates': p.showPlates,
  'plates': {
    'bar': p.plates.bar,
    'pairs': {for (final s in Plates.sizes) Plates.label(s): p.plates.pairs[s]},
  },
  'bodyFemale': p.bodyFemale,
  'birthYear': p.birthYear,
  'bodyBuild': p.bodyBuild,
  'weighInReminder': p.weighInReminder,
  'weighInMinutes': p.weighInMinutes,
  'workoutMode': p.workoutMode,
  'cardioGoalMin': p.cardioGoalMin,
  'autoAdaptWeights': p.autoAdaptWeights,
  'waterGoalOverrideMl': p.waterGoalOverrideMl,
  'waterCupMl': p.waterCupMl,
  'waterReminder': p.waterReminder,
  'waterRemindedMillis': p.waterRemindedMillis,
  'mealReminder': p.mealReminder,
  'scanNoticeSeen': p.scanNoticeSeen,
  'stretchReminder': p.stretchReminder,
  'stretchReminderMinutes': p.stretchReminderMinutes,
  'stretchSound': p.stretchSound,
  'stretchHaptics': p.stretchHaptics,
  'stretchRoutine': p.stretchRoutine,
  'onboarding': p.onboarding,
};

List<int> _steps(Steps s) => [s.min, s.max, s.step];

final _setters = <String, void Function(Prefs, Json)>{
  'theme': (p, o) => p.theme = Appearance(
    Mode.values.firstWhere((m) => m.id == (o['theme'] as Json)['mode']),
    Tint.values.firstWhere((t) {
      final kotlin = (o['theme'] as Json)['tint'] as String;
      return t.id == (_now[kotlin] ?? kotlin);
    }),
  ),
  'rest': (p, o) {
    for (final MapEntry(:key, :value) in (o['rest'] as Json).entries) {
      p.setRest(key, value as int);
    }
  },
  'folderUri': (p, o) => p.folderUri = o['folderUri'] as String?,
  'lastSyncMillis': (p, o) => p.lastSyncMillis = o['lastSyncMillis'] as int,
  'lastSyncError': (p, o) => p.lastSyncError = o['lastSyncError'] as String?,
  'restEndMillis': (p, o) => p.restEndMillis = o['restEndMillis'] as int,
  'restTotalSec': (p, o) => p.restTotalSec = o['restTotalSec'] as int,
  'restLabel': (p, o) => p.restLabel = o['restLabel'] as String,
  'warmups': (p, o) => p.warmups = o['warmups'] as bool,
  'showPlates': (p, o) => p.showPlates = o['showPlates'] as bool,
  'plates': (p, o) {
    final pl = o['plates'] as Json;
    p.plates = Plates(
      bar: pl['bar'] as int,
      pairs: {
        for (final MapEntry(:key, :value) in (pl['pairs'] as Json).entries)
          double.parse(key): value as int,
      },
    );
  },
  'bodyFemale': (p, o) => p.bodyFemale = o['bodyFemale'] as bool,
  'birthYear': (p, o) => p.birthYear = o['birthYear'] as int?,
  'birthYearCleared': (p, o) => p.birthYear = o['birthYear'] as int?,
  'bodyBuild': (p, o) => p.bodyBuild = o['bodyBuild'] as String,
  'weighInReminder': (p, o) => p.weighInReminder = o['weighInReminder'] as bool,
  'weighInMinutes': (p, o) => p.weighInMinutes = o['weighInMinutes'] as int,
  'workoutMode': (p, o) => p.workoutMode = o['workoutMode'] as int,
  'cardioGoalMin': (p, o) => p.cardioGoalMin = o['cardioGoalMin'] as int,
  'autoAdaptWeights': (p, o) =>
      p.autoAdaptWeights = o['autoAdaptWeights'] as bool,
  'waterGoalOverrideMl': (p, o) =>
      p.waterGoalOverrideMl = o['waterGoalOverrideMl'] as int?,
  'waterGoalOverrideMlCleared': (p, o) =>
      p.waterGoalOverrideMl = o['waterGoalOverrideMl'] as int?,
  'waterCupMl': (p, o) => p.waterCupMl = o['waterCupMl'] as int,
  'waterReminder': (p, o) => p.waterReminder = o['waterReminder'] as bool,
  'waterRemindedMillis': (p, o) =>
      p.waterRemindedMillis = o['waterRemindedMillis'] as int,
  'mealReminder': (p, o) => p.mealReminder = o['mealReminder'] as bool,
  'scanNoticeSeen': (p, o) => p.scanNoticeSeen = o['scanNoticeSeen'] as bool,
  'stretchReminder': (p, o) => p.stretchReminder = o['stretchReminder'] as bool,
  'stretchReminderMinutes': (p, o) =>
      p.stretchReminderMinutes = o['stretchReminderMinutes'] as int,
  'stretchSound': (p, o) => p.stretchSound = o['stretchSound'] as bool,
  'stretchHaptics': (p, o) => p.stretchHaptics = o['stretchHaptics'] as bool,
  'stretchRoutine': (p, o) => p.stretchRoutine = o['stretchRoutine'] as String,
  'onboarding': (p, o) => p.onboarding = o['onboarding'] as String?,
};

void main() {
  test('checked warm-ups that cannot be read count as none', () async {
    final store = MemoryStore();
    final p = Prefs(store);
    p.setWarmed('s1', {('squat', Tier.t1)});
    expect(p.warmed('s1'), {('squat', Tier.t1)});
    expect(p.warmed('s2'), isEmpty);
    for (final broken in ['', '["s1",["squ', '{}', 'null', '7', '["s1"]', 7]) {
      await store.put('warmed', broken);
      expect(p.warmed('s1'), isEmpty, reason: '$broken');
    }
    await store.put(
      'warmed',
      '["s1",["squat","t9"],["squat"],["squat",1],null,"x",["bench","t2"]]',
    );
    expect(p.warmed('s1'), {('bench', Tier.t2)});
  });

  test('Hard and Easy answers that cannot be read count as none, and the '
      'good ones stay', () async {
    final store = MemoryStore();
    final p = Prefs(store);
    p.setEfforts('s1', {('squat', Tier.t1, 1): 195});
    expect(p.efforts('s1'), {('squat', Tier.t1, 1): 195});
    expect(p.efforts('s2'), isEmpty);
    for (final broken in ['', '["s1",["squ', '{}', 'null', '7', '["s1"]', 7]) {
      await store.put('efforts', broken);
      expect(p.efforts('s1'), isEmpty, reason: '$broken');
    }
    await store.put(
      'efforts',
      '["s1",["squat","t9",1,195],["squat","t1",1],["squat","t1","1",195],'
          '[7,"t1",1,195],["squat","t1",1,null],null,"x",["bench","t2",1,140]]',
    );
    expect(p.efforts('s1'), {('bench', Tier.t2, 1): 140});
  });

  test('sets logged from the notification that cannot be read count as none, '
      'and the good ones stay', () async {
    final store = MemoryStore();
    final p = Prefs(store);
    p.noticeSets = ['s1|a', 's1|b'];
    expect(p.noticeSets, ['s1|a', 's1|b']);
    for (final broken in ['', '["s1|a","s1', '{}', 'null', '7', 7]) {
      await store.put('notice_sets', broken);
      expect(p.noticeSets, isEmpty, reason: '$broken');
    }
    await store.put('notice_sets', '["s1|a",7,null,["s1|c"],"s1|b"]');
    expect(p.noticeSets, ['s1|a', 's1|b']);
  });

  final carries = _cases
      .where((c) => (c['in'] as Json)['kind'] == 'carry')
      .toList();

  test(
    'every Kotlin file carried in gives the Kotlin getters\' answers',
    () async {
      final failed = <String>[];
      for (final c in carries) {
        final file = (c['in'] as Json)['gzclp'] as Json;
        final stores = memoryStores();
        final done = await carryOver(
          stores,
          (name) async => name == 'gzclp' ? file : null,
        );
        final got = jsonEncode(values(Prefs(stores.gzclp)));
        final unknown = [
          for (final k in file.keys)
            if (!gzclpTypes.containsKey(k)) 'gzclp/$k',
        ];
        if (!listEquals(done!.skipped, unknown) || got != _kotlin(c['out'])) {
          failed.add('${jsonEncode(file)}: got $got, skipped ${done.skipped}');
        }
      }
      expect(carries.length, greaterThan(300));
      expect(failed.take(3), isEmpty, reason: '${failed.length} differ');
    },
  );

  test('defaults on an empty store are the Kotlin defaults', () {
    final empty = carries.firstWhere(
      (c) => ((c['in'] as Json)['gzclp'] as Json).isEmpty,
    );
    expect(jsonEncode(values(Prefs(MemoryStore()))), _kotlin(empty['out']));
  });

  test('every key a Kotlin setter writes has its Kotlin type here', () {
    final written = {
      for (final c in carries)
        if ((c['in'] as Json)['setting'] case final String s when s != 'legacy')
          for (final MapEntry(:key, :value)
              in ((c['in'] as Json)['gzclp'] as Json).entries)
            key: (value as List<Object?>).first,
    };
    final current = {...gzclpTypes}
      ..remove('theme')
      ..remove('laptop_theme')
      ..remove('cardio_mode')
      ..remove('water_goal_ml')
      ..remove('save_to_gallery');
    written.remove('save_to_gallery');
    expect(written, current);
    expect(gzclpTypes['save_to_gallery'], 'Boolean');
  });

  test('a Dart setter writes what the Kotlin setter wrote', () async {
    final probes = [
      for (final c in carries)
        if ((c['in'] as Json)['setting'] case final String s
            when s != 'legacy' && s != 'saveToGallery')
          (s, (c['in'] as Json)['gzclp'] as Json, c['out'] as Json),
    ];
    expect(probes.map((p) => p.$1).toSet(), _setters.keys.toSet());
    for (final (name, file, out) in probes) {
      final store = MemoryStore();
      _setters[name]!(Prefs(store), out);
      // A theme that is gone is saved as the one it became.
      final gone = _now[(file['tint'] as List<Object?>?)?[1]];
      expect(
        {
          for (final k in store.keys) k: [gzclpTypes[k], store[k]],
        },
        {
          ...file,
          if (gone != null) 'tint': ['String', gone],
        },
        reason: name,
      );
    }
  });

  test('ranges and choices match the Kotlin settings rows', () {
    final r = _out('ranges');
    expect(_steps(Prefs.restSteps), r['rest']);
    expect(_steps(Prefs.plateBarSteps), r['plateBar']);
    expect(_steps(Prefs.platePairSteps), r['platePairs']);
    expect(_steps(Prefs.cardioGoalSteps), r['cardioGoalMin']);
    expect(_steps(Prefs.waterGoalSteps), r['waterGoalMl']);
    expect(_steps(Prefs.waterCupSteps), r['waterCupMl']);
    final years = Prefs.birthYears(2030);
    expect([2030 - years.max, 2030 - years.min], r['birthYearsBack']);
    expect([Prefs.minutesOfDay.min, Prefs.minutesOfDay.max], r['minutesOfDay']);
    expect([Prefs.workoutModes.min, Prefs.workoutModes.max], r['workoutMode']);
    expect(Mode.values.map((m) => m.id), r['modes']);
    for (final id in (r['tints'] as List<Object?>).cast<String>()) {
      final store = MemoryStore()..put('tint', id);
      expect(Prefs(store).theme.tint.id, _now[id] ?? id, reason: id);
    }
    expect(Prefs.builds, r['builds']);
    expect(Prefs.restDefaults.keys, r['tiers']);
    expect(Plates.sizes.map(Plates.label), r['plateSizes']);
  });

  test('account keys, types and defaults match AccountModel and Account', () {
    final a = _out('account');
    expect(a['file'], 'account');
    final keys = a['keys'] as Json;
    expect({
      for (final MapEntry(:key, :value) in keys.entries)
        key: (value as Json)['type'],
    }, accountTypes);
    final p = AccountPrefs(MemoryStore());
    final defaults = {
      'session': p.session,
      'expired': p.expired,
      'backup': p.backup,
      'backupSeq': p.backupSeq,
      'lastBackup': p.lastBackup,
      'autoBackup': p.autoBackup,
      'backupWaitUntil': p.backupWaitUntil,
      'liftsFull': p.liftsFull,
      'liftsSent': p.liftsSent,
      'socialSentTo': p.socialSentTo,
    };
    expect(defaults, {
      for (final MapEntry(:key, :value) in keys.entries)
        key: (value as Json)['default'],
    });
  });

  test('the celebrations file keeps the last milestone as a string', () async {
    final c = _out('celebrations');
    expect(c['file'], 'celebrations');
    final file = c['keys'] as Json;
    expect(
      file.map((k, v) => MapEntry(k, (v as List<Object?>).first)),
      celebrationTypes,
    );
    final stores = memoryStores();
    await carryOver(
      stores,
      (name) async => name == 'celebrations' ? file : null,
    );
    expect(CelebrationPrefs(stores.celebrations).milestone, '2030-01-14:14');
  });
}
