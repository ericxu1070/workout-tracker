import 'dart:io';

import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/week.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a stamp keeps its own offset, whatever the machine zone', () {
    final late = Stamp.parse('2030-03-10T23:30:00-08:00');
    final early = Stamp.parse('2030-03-11T07:30:00Z');
    expect(late.toLocalDate(), Day(2030, 3, 10));
    expect(early.toLocalDate(), Day(2030, 3, 11));
    expect(late.epochSecond, early.epochSecond);
    expect(late.isBefore(early), isFalse);
    expect(late.compareTo(early), lessThan(0));
    expect(late == early, isFalse);
    expect(
      Stamp.parse('2030-03-14T23:00:00+14:00').toLocalDate(),
      Day(2030, 3, 14),
    );
  });

  test('toString drops zero seconds and prints a zero offset as Z', () {
    expect(
      Stamp.parse('2030-03-04T18:00:00-08:00').toString(),
      '2030-03-04T18:00-08:00',
    );
    expect(
      Stamp.parse('2030-03-04T18:00:05+00:00').toString(),
      '2030-03-04T18:00:05Z',
    );
    expect(
      Stamp.parse('2030-03-04T18:00:00Z').format(),
      '2030-03-04T18:00:00Z',
    );
  });

  test('weeks start on Monday', () {
    expect(mondayOf(Day(2030, 3, 10)), Day(2030, 3, 4));
    expect(mondayOf(Day(2030, 3, 11)), Day(2030, 3, 11));
    expect(mondayOf(Day(2030, 3, 15)), Day(2030, 3, 11));
    expect(mondayOf(Day(2028, 1, 1)), Day(2027, 12, 27));
  });

  test('days count across leap years both ways', () {
    expect(Day(2028, 2, 28).plusDays(1), Day(2028, 2, 29));
    expect(Day(2030, 1, 1).minusDays(1), Day(2029, 12, 31));
    expect(Day.ofEpochDay(0), Day(1970, 1, 1));
    expect(Day(-1, 12, 31).plusDays(1), Day(0, 1, 1));
    expect(Day(1999, 3, 7).toString(), '1999-03-07');
    expect(Day(12030, 3, 4).toString(), '+12030-03-04');
  });

  test('the log library never reads the machine clock or zone', () {
    final mine = [
      ...Directory('lib/log').listSync(),
      ...Directory('lib/stretch').listSync(),
      for (final n in ['program', 'programs', 'cycle', 'strength', 'ladders'])
        File('lib/engine/$n.dart'),
    ].whereType<File>().where((f) => f.path.endsWith('.dart'));
    final banned = RegExp(
      r'DateTime|\.toLocal\(\)|timeZone|package:flutter/|dart:ui',
    );
    final hits = [
      for (final f in mine)
        if (banned.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(hits, isEmpty);
  });
}
