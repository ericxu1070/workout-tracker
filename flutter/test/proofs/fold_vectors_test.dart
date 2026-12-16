import 'dart:convert';

import 'package:repsilon/account/backup.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:test/test.dart';

import 'vectors.dart';

final _base = Stamp.parse('2026-01-05T08:00:00-08:00');

int _at(Stamp t) => Stamp.secondsBetween(_base, t);

Map<String, Object?> project(AppState s) => {
  'lastSeq': s.lastSeq,
  'active': switch (s.active) {
    null => null,
    final a => {
      'id': a.id,
      'day': a.day.id,
      'start': _at(a.startedAt),
      'clock': a.clock,
      'sets': {
        for (final MapEntry(:key, :value) in a.sets.entries)
          '${key.exercise}/${key.tier.id}/${key.setIndex}':
              value.event.actualReps,
      },
    },
  },
  'sessions': [
    for (final r in s.sessions)
      {
        'id': r.id,
        'day': r.day.id,
        'start': _at(r.startedAt),
        'dur': r.durationSec,
        'clock': r.clock,
        'quick': r.quick,
        'sets': [
          for (final x in r.sets)
            [x.exercise, x.tier, x.setIndex, x.actualReps],
        ],
      },
  ],
  'next': s.nextDay.id,
  'oneOffs': {
    for (final MapEntry(:key, :value) in s.oneOffs.entries)
      key: {
        'stage': value.sets.isEmpty ? '' : value.sets.first.stage,
        'sets': [
          for (final x in value.sets) [x.setIndex, x.actualReps],
        ],
      },
  },
  'water': {
    for (final MapEntry(:key, :value) in s.water.entries) key: value.ml,
  },
  'gz': {
    for (final MapEntry(:key, :value) in s.gz.entries)
      '${key.$1}/${key.$2.id}': [value.weight, value.stage],
  },
};

void main() {
  final v = leanVectors('fold');
  final lines = (v['lines']! as List).cast<String>();
  final expects = v['expects']! as List;
  final cases = v['cases']! as List;

  test('the Dart fold of every Lean case is the Lean fold', () {
    var checked = 0;
    for (final (i, c) in cases.cast<List>().indexed) {
      final text = [
        for (final l in (c[0] as List).cast<int>()) '${lines[l]}\n',
      ];
      final torn = c.length > 2 ? c[2] as String : '';
      final store = Store(utf8.encode([...text, torn].join()));
      expect(
        project(store.state),
        expects[c[1] as int],
        reason: 'case $i:\n${text.join()}$torn',
      );
      checked++;
    }
    expect(checked, cases.length);
    expect(checked, greaterThan(10000));
  });

  final appended = [
    for (final [i as int, want as int] in (v['appended']! as List).cast<List>())
      (
        [for (final l in ((cases[i] as List)[0] as List).cast<int>()) lines[l]],
        expects[want],
      ),
  ];

  void replay(bool reused) {
    var checked = 0;
    for (final (text, want) in appended) {
      final entries = [for (final l in text) LogCodec.decode(l)!];
      if (reusesDeleted(entries) != reused) continue;
      final store = Store();
      for (final e in entries) {
        store.dispatch(e.ts, (_) => [e.event]);
      }
      final reason = text.join('\n');
      expect(project(store.state), want, reason: reason);
      expect(
        project(store.state),
        project(Store(store.bytes).state),
        reason: reason,
      );
      store.dispatch(
        entries.last.ts,
        (_) => [WaterLogged(id: 'more', at: entries.last.ts.format(), ml: 1)],
      );
      for (final (i, l) in Backup.lines(store.bytes).indexed) {
        expect(Backup.sendable(i + 1, l), isTrue, reason: '$reason\n$l');
      }
      checked++;
    }
    expect(checked, greaterThan(reused ? 100 : 9000));
  }

  test(
    'appending each line as the app does folds to what Lean appends, '
    'the reload of what it wrote',
    () => replay(false),
  );

  test(
    'appending folds to the reloaded history after a session id comes back',
    () => replay(true),
  );

  test(
    'a line whose time cannot be read is skipped like any malformed line',
    () {
      const head = '{"v":2,"seq":2,"ts":"2026-01-05T08:02:00-08:00","type":';
      const water =
          '{"v":2,"seq":1,"ts":"2026-01-05T08:01:00-08:00","type":"water",'
          '"id":"w1","at":"2026-01-05T08:01:00-08:00","ml":250}';
      for (final bad in [
        '$head"body_weight","entry_id":"b1","at":"nope","weight":180}',
        '$head"cardio","entry_id":"c1","activity":"running",'
            '"name":"Running","started_at":"nope","duration_sec":60}',
      ]) {
        expect(
          project(Store(utf8.encode('$water\n$bad\n')).state),
          project(Store(utf8.encode('$water\n')).state)..['lastSeq'] = 2,
          reason: bad,
        );
      }
    },
  );

  test('a line whose seq does not read counts for nothing and opens', () {
    const water =
        '{"v":2,"seq":1,"ts":"2026-01-05T08:01:00-08:00","type":"water",'
        '"id":"w1","at":"2026-01-05T08:01:00-08:00","ml":250}';
    for (final seq in [
      '"x"',
      '1.5',
      'null',
      '[2]',
      '{}',
      'true',
      '99999999999999999999999',
      '-5',
    ]) {
      final bad =
          '{"v":2,"seq":$seq,"ts":"2026-01-05T08:02:00-08:00",'
          '"type":"future_type"}';
      expect(
        project(Store(utf8.encode('$water\n$bad\n')).state),
        project(Store(utf8.encode('$water\n')).state),
        reason: bad,
      );
    }
  });
}

/// Whether a session restarts after it ended, or a line names a session
/// after a delete that followed its end: what only a reused session id
/// writes.
bool reusesDeleted(List<Entry> entries) {
  final ended = <String>{};
  final deleted = <String>{};
  for (final e in entries) {
    final sid = switch (e.event) {
      SessionStart(:final sessionId) ||
      SetLogged(:final sessionId) ||
      SetCleared(:final sessionId) ||
      SessionEnd(:final sessionId) ||
      SessionDiscard(:final sessionId) => sessionId,
      ProgressionEvent(:final sessionId) => sessionId,
      _ => null,
    };
    if (sid == null) continue;
    if (deleted.contains(sid)) return true;
    if (e.event is SessionStart && ended.contains(sid)) return true;
    if (e.event is SessionEnd) ended.add(sid);
    if (e.event is SetCleared && ended.contains(sid)) deleted.add(sid);
  }
  return false;
}
