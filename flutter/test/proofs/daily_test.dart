import 'dart:io';

import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/log/time.dart';
import 'package:test/test.dart';

import 'vectors.dart';

final _notice = RegExp(r'enum class Notice\(val id: Int\) \{([^}]*)\}');
final _habit = RegExp(r'^\s+(\w+)\((\d+), "', multiLine: true);
final _pair = RegExp(r'\("?(\w+)"?, (\d+)\)');
final _kotlinPair = RegExp(r'(\w+)\((\d+)\)');

const _kotlin = 'android/app/src/main/kotlin/dev/gzclp/tracker';

Map<String, int> _lean(String def) {
  final text = File('../proofs/RepsilonProofs/Daily/Notices.lean')
      .readAsStringSync();
  final line = text.split('\n').firstWhere((l) => l.startsWith('def $def '));
  return {
    for (final m in _pair.allMatches(line.substring(line.indexOf(':='))))
      m[1]!: int.parse(m[2]!),
  };
}

void main() {
  test('every hour of the day groups its meal as the Lean model', () {
    final rows = (leanVectors('meals')['hours']! as List).cast<List<Object?>>();
    expect(rows, hasLength(48));
    for (final [h as int, m as int, group as String, back as int] in rows) {
      final at = Stamp.parse(
        '2026-03-01T${'$h'.padLeft(2, '0')}:${'$m'.padLeft(2, '0')}:59-08:00',
      );
      expect(MealGroup.of(at).name, group, reason: '$h:$m');
      expect(at.date.epochDay - foodDay(at).epochDay, back, reason: '$h:$m');
    }
  });

  test('the notification ids Lean proves unique are the app\'s table', () {
    final alarms = File('$_kotlin/Alarms.kt').readAsStringSync();
    expect(_lean('notices'), {
      for (final m in _kotlinPair.allMatches(_notice.firstMatch(alarms)![1]!))
        m[1]!: int.parse(m[2]!),
    });
  });

  test('the reminder request codes Lean proves unique are the app\'s', () {
    final reminders = File('$_kotlin/remind/Reminders.kt').readAsStringSync();
    expect(_lean('habitCodes'), {
      for (final m in _habit.allMatches(reminders)) m[1]!: int.parse(m[2]!),
    });
  });

  test(
    'every notification posted or cancelled takes its id from the table',
    () {
      final call = RegExp(
        r'(?:nm|NotificationManager::class\.java\))\s*\.\s*(?:notify|cancel)\(\s*([^,)]+)',
      );
      var calls = 0;
      for (final f in Directory(
        _kotlin,
      ).listSync(recursive: true).whereType<File>()) {
        for (final m in call.allMatches(f.readAsStringSync())) {
          expect(
            m[1]!,
            contains(RegExp(r'Notice\.|\.notice\.id')),
            reason: f.path,
          );
          calls++;
        }
      }
      expect(calls, greaterThanOrEqualTo(6));
    },
  );
}
