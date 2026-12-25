import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/rhythm.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/remind/habit.dart';

const pst = -8 * 3600;
const pdt = -7 * 3600;
final today = Day(2030, 3, 14);
final _days = Programs.of(Programs.gzclp).days;

typedef Lift = ({Day day, int hour, int offset, int duration, String dayId});

Lift lift(
  int ago, {
  int hour = 18,
  int offset = pst,
  int duration = 3000,
  String? dayId,
}) => (
  day: today.minusDays(ago),
  hour: hour,
  offset: offset,
  duration: duration,
  dayId: dayId ?? _days.first.id,
);

AppState fold(List<(Stamp, Event)> entries) => AppState.fold([
  for (final (i, (ts, e)) in entries.indexed) Entry(i + 1, ts, e),
]);

List<(Stamp, Event)> session(
  Lift l, {
  String id = 's',
  List<(String, String, int, int, int?)> sets = const [],
}) {
  final start = Stamp(l.day, l.hour * 3600, l.offset);
  final sid = '$id${l.day}${l.hour}';
  return [
    (
      start,
      SessionStart(sessionId: sid, program: Programs.gzclp, day: l.dayId),
    ),
    for (final (i, (ex, tier, setIndex, reps, rest)) in sets.indexed)
      (
        start.plusSeconds(60 * (i + 1)),
        SetLogged(
          sessionId: sid,
          exercise: ex,
          tier: tier,
          stage: '5x3',
          setIndex: setIndex,
          targetReps: reps,
          actualReps: reps,
          targetWeight: 135,
          weight: 135,
          amrap: false,
          restSec: rest,
        ),
      ),
    if (sets.isEmpty)
      (
        start.plusSeconds(60),
        SetLogged(
          sessionId: sid,
          exercise: 'squat',
          tier: 't1',
          stage: '5x3',
          setIndex: 1,
          targetReps: 3,
          actualReps: 3,
          targetWeight: 135,
          weight: 135,
          amrap: false,
        ),
      ),
    (
      start.plusSeconds(l.duration),
      SessionEnd(
        sessionId: sid,
        program: Programs.gzclp,
        day: l.dayId,
        startedAt: start.format(),
        durationSec: l.duration,
      ),
    ),
  ];
}

AppState lifted(List<Lift> lifts) =>
    fold([for (final l in lifts) ...session(l)]);

void main() {
  group('usualWeekdays', () {
    test('one week of workouts teaches nothing', () {
      expect(
        usualWeekdays(lifted([lift(1), lift(3), lift(5)]), today),
        isEmpty,
      );
      expect(usualWeekdays(AppState(), today), isEmpty);
    });

    test('weekdays lifted on in two of the last four weeks', () {
      final mwf = [
        for (final d in [3, 6, 8, 10, 13, 15]) lift(d),
      ];
      expect(usualWeekdays(lifted(mwf), today), {1, 3, 5});
      expect(usualWeekdays(lifted([...mwf, lift(5)]), today), {1, 3, 5});
      expect(usualWeekdays(lifted([...mwf, lift(5), lift(12)]), today), {
        1,
        3,
        5,
        6,
      });
    });

    test('one weekday twice beside others is not a schedule (ADR 82\'s '
        'playtest)', () {
      expect(
        usualWeekdays(lifted([lift(7), lift(3), lift(0)]), today),
        isEmpty,
      );
    });

    test('irregular weeks teach nothing', () {
      final spread = [
        for (final d in [1, 6, 9, 16, 19, 25]) lift(d),
      ];
      expect(usualWeekdays(lifted(spread), today), isEmpty);
    });

    test('a month away forgets them', () {
      final old = [
        for (final d in [31, 33, 35, 38, 40, 42]) lift(d),
      ];
      expect(usualWeekdays(lifted(old), today), isEmpty);
      expect(likelyDays(lifted(old), today, 2), [today, today.plusDays(2)]);
    });

    test('each workout counts on its own local date, across a zone change '
        'and DST', () {
      final moved = [
        lift(7, hour: 23, offset: pst),
        lift(0, hour: 1, offset: 9 * 3600),
        lift(14, hour: 18, offset: pst),
        lift(21, hour: 18, offset: pdt),
      ];
      expect(usualWeekdays(lifted(moved), today), {today.dayOfWeek});
    });
  });

  group('usualMinutes', () {
    final day = _days.first.id;

    test('three sessions of a workout teach its median', () {
      final two = [lift(1, duration: 3000), lift(3, duration: 3600)];
      expect(usualMinutes(lifted(two), Programs.gzclp, day), isNull);
      final three = [...two, lift(5, duration: 3120)];
      expect(usualMinutes(lifted(three), Programs.gzclp, day), 52);
    });

    test('only that workout counts, and only its last nine', () {
      final other = _days[1].id;
      final mixed = [
        for (var i = 0; i < 9; i++) lift(30 - i * 3, duration: 2400),
        lift(0, duration: 9000),
        lift(1, duration: 600, dayId: other),
        lift(2, duration: 600, dayId: other),
        lift(3, duration: 600, dayId: other),
      ];
      expect(usualMinutes(lifted(mixed), Programs.gzclp, day), 40);
      expect(usualMinutes(lifted(mixed), Programs.gzclp, other), 10);
      expect(usualMinutes(lifted(mixed), 'ppl', day), isNull);
    });

    test('a session with no logged length goes by its last set', () {
      final zero = [
        lift(1, duration: 0),
        lift(2, duration: 0),
        lift(3, duration: 0),
      ];
      expect(usualMinutes(lifted(zero), Programs.gzclp, day), 1);
    });
  });

  group('LearnedRests', () {
    AppState rested(List<(String, String, int, int, int?)> sets) =>
        fold(session(lift(1), sets: sets));

    test('five rests teach a tier, less a set of work, to 15 s', () {
      final four = [for (var i = 2; i <= 5; i++) ('squat', 't1', i, 3, 190)];
      expect(LearnedRests.of(rested(four)).tiers, isEmpty);
      final five = [...four, ('squat', 't1', 6, 3, 260)];
      expect(LearnedRests.of(rested(five)).tiers, {Tier.t1: 150});
    });

    test('a first set\'s gap is a change of exercise, not a rest', () {
      final firsts = [
        for (final ex in ['a', 'b', 'c', 'd', 'e']) (ex, 't3', 1, 15, 400),
      ];
      expect(LearnedRests.of(rested(firsts)).tiers, isEmpty);
    });

    test('a user who rests what the timer says keeps that rest', () {
      for (final t in [Tier.t1, Tier.t2, Tier.t3, Tier.cycle]) {
        final obeyed = [
          for (var i = 2; i <= 6; i++) ('x', t.id, i, 5, t.defaultRestSec + 40),
        ];
        expect(LearnedRests.of(rested(obeyed)).tiers, {t: t.defaultRestSec});
      }
    });

    test('a learned rest stays between half the default and 10 minutes', () {
      final short = [for (var i = 2; i <= 6; i++) ('squat', 't1', i, 3, 45)];
      expect(LearnedRests.of(rested(short)).tiers, {Tier.t1: 90});
      final long = [for (var i = 2; i <= 6; i++) ('squat', 't1', i, 3, 2000)];
      expect(LearnedRests.of(rested(long)).tiers, {Tier.t1: 600});
    });

    test('a custom set goes by its exercise, then its rep band, then the '
        'default, and one set by hand wins', () {
      final sets = [
        for (var i = 2; i <= 6; i++) ('bench', 'custom', i, 5, 140),
        for (var i = 2; i <= 4; i++) ('row', 'custom', i, 5, 100),
      ];
      final learned = LearnedRests.of(rested(sets));
      expect(learned.exercises, {'bench': 105});
      expect(learned.bands, {180: 105});
      final rests = Rests(learned, (_) => null);
      expect(rests.custom('bench', 5), 105);
      expect(rests.custom('row', 5), 105);
      expect(rests.custom('row', 8), 120);
      final byHand = Rests(learned, (k) => k == 'custom_180' ? 200 : null);
      expect(byHand.custom('bench', 5), 200);
      expect(byHand.custom('bench', 12), 105);
      expect(Rests(learned, (k) => k == 't1' ? 240 : null).tier(Tier.t1), 240);
      expect(Rests(learned, (_) => null).tier(Tier.t1), 180);
    });
  });

  test('the workout reminder\'s time keeps the local clock across DST', () {
    final springForward = DateTime.utc(2030, 3, 10, 10);
    Zoned at(int day, int offset) {
      final local = DateTime.utc(2030, 3, day, 18, 10);
      final utc = local.subtract(Duration(seconds: offset));
      return (at: utc, offset: Duration(seconds: offset));
    }

    final model = HabitModel.of(
      weighIns: const [],
      stretches: const [],
      meals: const [],
      workouts: [at(4, pst), at(6, pst), at(8, pst), at(11, pdt), at(13, pdt)],
    );
    expect(springForward.isAfter(at(8, pst).at), isTrue);
    expect(model.count(HabitKind.workout), 5);
    expect(model.predict(HabitKind.workout, DateTime.utc(2030, 3, 15)), [
      (hour: 18, minute: 10),
    ]);
  });
}
