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
import 'package:repsilon/settings_ui/program_builder.dart' show Place;

void main() {
  final state = AppState();

  test('each time a week is one line for every goal, and no two share a '
      'day or an hour', () {
    expect(
      [for (final t in WeekTime.values) t.line],
      [
        '2 to 3 days, 1 to 1.5 hours a week',
        '4 days, 2 to 3 hours a week',
        '5 to 6 days, 3.5 to 4 hours a week',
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

  test('every plan, at every level, goal, time and place, trains on its '
      'time\'s days, and its lifting as fitted to the place, warm-ups '
      'included, and cardio fit its hours; Leaner and no goal hold cardio, '
      'no goal hard cardio', () {
    final weeks = <String, String>{};
    final misses = <String>[];
    for (final level in Level.values) {
      for (final aim in [null, ...Aim.values]) {
        for (final t in WeekTime.values) {
          for (final place in Place.values) {
            final plan = planFor(level, aim, t, place);
            final why = '${level.name} $aim $t ${place.name}';
            expect(
              plan.perWeek + plan.cardioDays,
              inInclusiveRange(t.fewest, t.most),
              reason: why,
            );
            final chosen = fold(
              state,
              Commands.chooseProgram(
                state,
                plan.program,
                perWeek: plan.perWeek,
              ),
            );
            final fitted = fold(chosen, fitPlace(chosen, place).events);
            final total =
                liftingMinutes(fitted, fitted.program, plan.perWeek) +
                cardioMinutes(plan);
            final week = (total / 30).round() * 30;
            if (week < t.least || week > t.longest) misses.add('$why: $total');
            if (aim == Aim.leaner || aim == null) {
              expect(plan.cardioDays, greaterThan(0), reason: why);
            }
            if (aim == null) expect(plan.hard, isTrue, reason: why);
            if (aim == Aim.leaner) expect(plan.hard, isFalse, reason: why);
            if (aim == null) {
              expect(plan.perWeek, inInclusiveRange(2, 3), reason: why);
            }
            expect(runsAt(plan.program, place), isTrue, reason: why);
            expect(
              runsAt(otherProgram(aim, plan, place), place),
              isTrue,
              reason: why,
            );
            if (place == Place.gym) {
              weeks['${level.name} ${aim?.name ?? 'none'} ${t.name}'] =
                  '${plan.program} ${plan.perWeek}'
                  '${plan.cardioDays > 0 ? ' + ${plan.cardioDays}x${plan.cardioMin}' : ''}'
                  ' = $total';
            }
          }
        }
      }
    }
    for (final level in [Level.noob, Level.regular]) {
      expect(planFor(level, Aim.stronger, WeekTime.less), (
        program: 'gzclp',
        perWeek: 2,
        cardioDays: 0,
        cardioMin: 0,
        hard: false,
      ));
    }
    expect(misses, isEmpty);
    print(weeks.entries.map((e) => '${e.key}: ${e.value}').join('\n'));
  });

  test('a workout\'s minutes count its warm-up', () {
    final gzclp = Programs.of(Programs.gzclp);
    expect(warmUpMin, 10);
    expect(workoutMinutes(state, gzclp), 41);
  });

  test('a program picked on Your plan runs on its time\'s days, within its '
      'hours beside the cardio wherever some count of days fits them', () {
    int week(Program p, int n, WeekPlan plan) =>
        ((liftingMinutes(state, p, n) + cardioMinutes(plan)) / 30).round() * 30;
    for (final aim in [null, ...Aim.values]) {
      for (final t in WeekTime.values) {
        final plan = planFor(Level.regular, aim, t);
        expect(
          daysFor(state, Programs.of(plan.program), t, plan),
          plan.perWeek,
          reason: '$aim $t',
        );
        for (final p in Programs.all) {
          final why = '$aim $t ${p.id}';
          final n = daysFor(state, p, t, plan);
          expect(
            n + plan.cardioDays,
            inInclusiveRange(t.fewest, t.most),
            reason: why,
          );
          expect(n, greaterThanOrEqualTo(1), reason: why);
          final fits = [
            for (var k = 1; k <= t.most - plan.cardioDays; k++)
              if (k + plan.cardioDays >= t.fewest &&
                  week(p, k, plan) >= t.least &&
                  week(p, k, plan) <= t.longest)
                k,
          ];
          if (fits.isNotEmpty) expect(fits, contains(n), reason: why);
        }
      }
    }
    expect(
      daysFor(
        state,
        Programs.of('upper_lower'),
        WeekTime.normal,
        planFor(Level.regular, Aim.leaner, WeekTime.normal),
      ),
      3,
    );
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
