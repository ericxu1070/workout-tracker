import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/settings_ui/rows.dart';

void main() {
  test('every preset day is marked by the muscles of all its lifts', () {
    const u = DayFocus.upper, l = DayFocus.lower, f = DayFocus.full;
    const want = {
      'gzclp': [f, f, f, f],
      'bbr': [f, f],
      'wendler': [u, f, f, f],
      'wendler_bbb': [u, f, u, f],
      'bro': [u, f, u, l, u],
      'ppl': [u, f, l, u, u, l],
      'upper_lower': [u, l, u, l],
      'full_body': [f, f, f],
      'chest_back_legs': [u, f, l],
      'chest_back_arms_legs': [u, u, l],
    };
    expect(
      {
        for (final p in Programs.all)
          p.id: [for (final d in p.days) DayFocus.of(d)],
      },
      want,
      reason: 'a new plan needs its own row in `want`, a mark per day',
    );
  });

  test('a day with no lift whose muscles are known is known as nothing', () {
    ProgramDay day(List<String> ids) =>
        ProgramDay('d', 'D', [for (final id in ids) Slot(id, Tier.custom)]);
    expect(DayFocus.known(day([])), isNull);
    expect(DayFocus.known(day(['zorb'])), isNull);
    expect(DayFocus.of(day(['zorb'])), DayFocus.full);
    expect(DayFocus.known(day(['zorb', 'squat'])), DayFocus.lower);
    expect(DayFocus.known(day(['plank'])), DayFocus.full);
  });

  test('a cycle shows each workout once, a week ends after every perWeek '
      'figures, and the last week fills with the cycle continued', () {
    for (var days = 2; days <= 6; days++) {
      for (var perWeek = 2; perWeek <= 6; perWeek++) {
        final figures = cycleFigures(days, perWeek);
        final why = '$days at $perWeek';
        expect(figures.length % perWeek, 0, reason: why);
        expect(figures.length - days, inInclusiveRange(0, perWeek - 1));
        for (final (i, f) in figures.indexed) {
          expect(f.day, i % days, reason: why);
          expect(f.continued, i >= days, reason: why);
        }
      }
    }
    String shown(int days, int perWeek) => [
      for (final (i, f) in cycleFigures(days, perWeek).indexed)
        '${i > 0 && i % perWeek == 0 ? '| ' : ''}'
            '${f.continued ? '(${f.day})' : '${f.day}'}',
    ].join(' ');
    expect(shown(4, 3), '0 1 2 | 3 (0) (1)');
    expect(shown(4, 2), '0 1 | 2 3');
    expect(shown(4, 4), '0 1 2 3');
    expect(shown(3, 4), '0 1 2 (0)');
    expect(shown(6, 5), '0 1 2 3 4 | 5 (0) (1) (2) (3)');
    expect(shown(2, 3), '0 1 (0)');
  });
}
