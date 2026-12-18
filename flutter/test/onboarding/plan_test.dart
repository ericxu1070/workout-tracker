import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';

void main() {
  final state = AppState();

  test('each time a week is one line for every goal, and no two share a '
      'day or an hour', () {
    expect(
      [for (final t in WeekTime.values) t.line],
      [
        '2 days, 1 to 1.5 hours a week',
        '3 to 4 days, about 2 hours a week',
        '5 to 6 days, 2.5 to 3 hours a week',
      ],
    );
    for (final t in WeekTime.values) {
      for (final aim in [null, ...Aim.values]) {
        expect(timeLine(state, aim, t), t.line, reason: '$aim $t');
      }
    }
    for (var i = 1; i < WeekTime.values.length; i++) {
      final (a, b) = (WeekTime.values[i - 1], WeekTime.values[i]);
      expect(a.most, lessThan(b.fewest), reason: '$a $b');
      expect(a.longest, lessThan(b.least), reason: '$a $b');
    }
  });

  test('every plan lifts on its time\'s days, and its lifting and cardio '
      'fit its hours; Leaner holds 30 min of cardio inside them', () {
    for (final aim in [null, ...Aim.values]) {
      for (final t in WeekTime.values) {
        final plan = planFor(aim, t);
        final why = '$aim $t';
        expect(plan.perWeek, inInclusiveRange(t.fewest, t.most), reason: why);
        final lifting = liftingMinutes(
          state,
          Programs.of(plan.program),
          plan.perWeek,
        );
        final total = lifting + plan.cardio;
        expect(
          (total / 30).round() * 30,
          inInclusiveRange(t.least, t.longest),
          reason: '$why: $total min',
        );
        expect(plan.cardio, aim == Aim.leaner ? 30 : 0, reason: why);
      }
    }
    expect(
      [
        for (final t in WeekTime.values)
          () {
            final plan = planFor(Aim.leaner, t);
            return liftingMinutes(
              state,
              Programs.of(plan.program),
              plan.perWeek,
            );
          }(),
      ],
      [50, 80, 145],
    );
  });

  test('a program picked on Your plan runs on its time\'s days, within its '
      'hours beside the cardio wherever some count of days fits them', () {
    int week(Program p, int n, int cardio) =>
        ((liftingMinutes(state, p, n) + cardio) / 30).round() * 30;
    for (final aim in [null, ...Aim.values]) {
      for (final t in WeekTime.values) {
        final plan = planFor(aim, t);
        expect(
          daysFor(state, Programs.of(plan.program), t, plan.cardio),
          plan.perWeek,
          reason: '$aim $t',
        );
        for (final p in Programs.all) {
          final why = '$aim $t ${p.id}';
          final n = daysFor(state, p, t, plan.cardio);
          expect(n, inInclusiveRange(t.fewest, t.most), reason: why);
          final fits = [
            for (var k = t.fewest; k <= t.most; k++)
              if (week(p, k, plan.cardio) >= t.least &&
                  week(p, k, plan.cardio) <= t.longest)
                k,
          ];
          if (fits.isNotEmpty) expect(fits, contains(n), reason: why);
        }
      }
    }
    expect(daysFor(state, Programs.of('upper_lower'), WeekTime.normal, 30), 3);
  });

  test('how often a muscle is trained reads in whole times', () {
    for (final p in Programs.all) {
      for (var n = 1; n <= 7; n++) {
        final line = timesAWeekLine(state, p, n);
        expect(line, isNot(contains('.')), reason: '${p.id} $n: $line');
      }
    }
    expect(
      timesAWeekLine(state, Programs.of(Programs.gzclp), 3),
      'Each muscle 1 to 3 times a week',
    );
    expect(
      timesAWeekLine(state, Programs.of('full_body'), 2),
      'Each muscle up to 2 times a week',
    );
  });

  test('a program line\'s per_week plans the week and reads back; without it '
      'the program\'s own count holds; the digest is the same either way', () {
    const line = ProgramChosen(program: 'gzclp', perWeek: 2);
    final at = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);
    final text = LogCodec.encode(Entry(1, at, line));
    expect(text, contains('"per_week":2'));
    final back = LogCodec.decode(text)!.event as ProgramChosen;
    expect((back.program, back.perWeek), ('gzclp', 2));

    final planned = Store()..dispatch(at, (s) => [line]);
    expect(planned.state.workoutsAWeek, 2);
    expect(Store().state.workoutsAWeek, 3);
    expect(Commands.chooseProgram(planned.state, 'gzclp', perWeek: 2), isEmpty);
    expect(
      (Store()..dispatch(
            at,
            (s) => [line, const ProgramChosen(program: 'gzclp')],
          ))
          .state
          .workoutsAWeek,
      3,
    );

    final plain = Store()
      ..dispatch(at, (s) => const [ProgramChosen(program: 'gzclp')]);
    final today = Day(2030, 3, 15);
    expect(
      digest(logLines(planned.bytes), today),
      digest(logLines(plain.bytes), today),
    );
  });
}
