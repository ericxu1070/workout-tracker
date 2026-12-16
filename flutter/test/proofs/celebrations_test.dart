import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';

import 'vectors.dart';

void main() {
  final v = leanVectors('celebrations');
  final base = Day.parse('2026-01-01');
  String key(Object? pair) {
    final [t as int, d as int] = pair! as List;
    return '${base.plusDays(t)}:$d';
  }

  test('a streak milestone falls where the Lean model says', () {
    for (final [d as int, step] in (v['step']! as List).cast<List<Object?>>()) {
      expect(milestoneStep(d), step, reason: '$d');
    }
  });

  test('the celebration queue plays what the Lean model says', () {
    final runs = (v['runs']! as List).cast<List<Object?>>();
    expect(runs, hasLength(2 * 4681));
    for (final [seed, ops as List, queue, seen] in runs) {
      final prefs = CelebrationPrefs(MemoryStore());
      if (seed != null) prefs.milestone = key(seed);
      final c = Celebrations(prefs);
      for (final op in ops) {
        switch (op) {
          case 'record':
            c.record('r', null);
          case 'start':
            if (c.queue case [final first, ...]) c.started(first);
          case 'finish':
            if (c.queue case [final first, ...]) c.finished(first);
          case [final t as int, final d as int]:
            c.streak(
              Streak(
                d,
                DayNeeds(base.plusDays(t), true, true, true, true),
                null,
              ),
            );
        }
      }
      final why = '$seed $ops';
      expect(
        [
          for (final p in c.queue)
            switch (p) {
              RecordCelebration() => 'record',
              MilestoneCelebration(:final key) => key,
            },
        ],
        [for (final p in queue! as List) p == 'record' ? p : key(p)],
        reason: why,
      );
      expect(prefs.milestone, seen == null ? null : key(seen), reason: why);
    }
  });
}
