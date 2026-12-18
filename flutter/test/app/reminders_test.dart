import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/reminders.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'fakes.dart';

const pst = -8 * 3600;
final monday = Day(2030, 3, 11);

Stamp at(Day d, int hour, [int minute = 0]) =>
    Stamp(d, hour * 3600 + minute * 60, pst);

DateTime wall(Day d, int hour, [int minute = 0]) =>
    DateTime.utc(d.year, d.month, d.day, hour, minute);

AppState fold(List<Event> events, Stamp ts) =>
    AppState.fold([for (final (i, e) in events.indexed) Entry(i + 1, ts, e)]);

BodyWeightLogged weighIn(Stamp t) =>
    BodyWeightLogged(entryId: 'w${t.epochSecond}', at: t.format(), weight: 180);

void main() {
  final started = Commands.setup({
    for (final l in Lift.values) l: 135,
  }, Programs.gzclp);
  int offsetOf(int _) => pst;

  Map<HabitKind, List<DateTime>> times(
    List<Event> events, {
    Stamp? now,
    List<Stamp> meals = const [],
    void Function(Prefs)? prefs,
    List<(Stamp, Event)> timed = const [],
  }) {
    final p = Prefs(MemoryStore());
    prefs?.call(p);
    final n = now ?? at(monday, 6);
    final entries = [
      for (final e in [...started, ...events]) (n, e),
      ...timed,
    ];
    return reminderTimes(
      AppState.fold([
        for (final (i, (ts, e)) in entries.indexed) Entry(i + 1, ts, e),
      ]),
      meals,
      p,
      n,
      offsetOf,
    );
  }

  List<DateTime> daily(int hour, int minute, {int from = 0}) => [
    for (var i = from; i < reminderDays; i++)
      wall(monday.plusDays(i), hour, minute),
  ];

  test('the defaults: a weigh-in at 7:00 for 14 days, the rest off', () {
    expect(times([]), {
      HabitKind.weighIn: daily(7, 0),
      HabitKind.meal: <DateTime>[],
      HabitKind.stretch: <DateTime>[],
      HabitKind.water: <DateTime>[],
      HabitKind.workout: <DateTime>[],
    });
    expect(
      times([], now: at(monday, 7, 1))[HabitKind.weighIn],
      daily(7, 0, from: 1),
    );
  });

  test('a weigh-in in drops that day, and a turned-off reminder has none', () {
    expect(
      times([weighIn(at(monday, 6, 40))])[HabitKind.weighIn],
      daily(7, 0, from: 1),
    );
    expect(
      times([], prefs: (p) => p.weighInReminder = false)[HabitKind.weighIn],
      isEmpty,
    );
  });

  test('three weigh-ins teach the time; before 4 a.m. is the next date', () {
    final learned = [
      for (var d = 1; d <= 3; d++) weighIn(at(monday.minusDays(d), 6, 30)),
    ];
    expect(times(learned)[HabitKind.weighIn], daily(6, 30));
    expect(
      times(
        [],
        prefs: (p) => p.weighInMinutes = 3 * 60 + 30,
      )[HabitKind.weighIn],
      [for (var i = 1; i <= reminderDays; i++) wall(monday.plusDays(i), 3, 30)],
    );
  });

  test('a fresh install starts every reminder off (Eric 2026-12-17)', () {
    expect(
      times([], prefs: (p) => p.startRemindersOff()).values,
      everyElement(isEmpty),
    );
  });

  test('the workout reminder fires at its time on the program\'s weekdays, '
      'else its likely days, and skips a day with a workout '
      '(Eric 2026-12-17)', () {
    void on(Prefs p) => p.workoutReminder = true;
    List<DateTime> on5pm(Iterable<int> days) => [
      for (final d in days) wall(monday.plusDays(d), 17),
    ];
    expect(times([], prefs: on)[HabitKind.workout], on5pm([0, 2, 5, 7, 9, 12]));
    final mine = Commands.saveProgram(
      fold(started, at(monday, 6)),
      Program(
        '',
        'Mine',
        [
          ProgramDay('a', 'Workout A', [
            Slot('bench', Tier.custom, Wave(3, [5, 5, 5]), WeightPlan(0, 5)),
          ]),
        ],
        null,
        const [1, 4],
      ),
      use: true,
    );
    expect(times(mine, prefs: on)[HabitKind.workout], on5pm([0, 3, 7, 10]));
    expect(
      times(
        mine,
        prefs: (p) => p
          ..workoutReminder = true
          ..workoutReminderMinutes = 6 * 60 + 30,
        now: at(monday, 6),
      )[HabitKind.workout],
      [
        for (final d in [0, 3, 7, 10]) wall(monday.plusDays(d), 6, 30),
      ],
    );
    final session = SessionStart(
      sessionId: 's1',
      program: Programs.gzclp,
      day: Programs.of(Programs.gzclp).days.first.id,
    );
    expect(
      times(
        [...mine, session],
        prefs: on,
        now: at(monday, 10),
      )[HabitKind.workout],
      on5pm([3, 7, 10]),
    );
  });

  test('the workout reminder skips a day with a Quick log set or cardio '
      '(Eric 2026-12-18)', () {
    void on(Prefs p) => p.workoutReminder = true;
    final oneOff = OneOff(
      id: 'o1',
      exercise: 'bench',
      setIndex: 1,
      actualReps: 10,
      weight: 95,
    );
    final cardio = CardioLogged(
      entryId: 'c1',
      activity: 'run',
      name: 'Run',
      startedAt: at(monday.plusDays(2), 7).format(),
      durationSec: 1800,
    );
    expect(
      times([oneOff, cardio], prefs: on, now: at(monday, 9))[HabitKind.workout],
      [
        for (final d in [5, 7, 9, 12]) wall(monday.plusDays(d), 17),
      ],
    );
  });

  List<(Stamp, Event)> lifted(String id, Stamp start) => [
    (
      start,
      SessionStart(
        sessionId: id,
        program: Programs.gzclp,
        day: Programs.of(Programs.gzclp).days.first.id,
      ),
    ),
    (
      start.plusSeconds(600),
      SetLogged(
        sessionId: id,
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
      start.plusSeconds(3000),
      SessionEnd(
        sessionId: id,
        program: Programs.gzclp,
        day: Programs.of(Programs.gzclp).days.first.id,
        startedAt: start.format(),
        durationSec: 3000,
      ),
    ),
  ];

  test('three workouts move the workout reminder to their usual start; one '
      'set by hand stays (Eric 2026-12-18)', () {
    final week = [
      for (final d in [7, 5, 3])
        ...lifted('s$d', at(monday.minusDays(d), 18, 10)),
    ];
    void on(Prefs p) => p.workoutReminder = true;
    final days = [0, 2, 5, 7, 9, 12];
    expect(times([], prefs: on, timed: week.sublist(0, 6))[HabitKind.workout], [
      for (final d in days) wall(monday.plusDays(d), 17),
    ]);
    expect(times([], prefs: on, timed: week)[HabitKind.workout], [
      for (final d in days) wall(monday.plusDays(d), 18, 10),
    ]);
    expect(
      times(
        [],
        prefs: (p) => p
          ..workoutReminder = true
          ..workoutReminderMinutes = 17 * 60,
        timed: week,
      )[HabitKind.workout],
      [for (final d in days) wall(monday.plusDays(d), 17)],
    );
  });

  test('the stretch reminder skips a day that has a stretch', () {
    void on(Prefs p) => p
      ..stretchReminder = true
      ..stretchReminderMinutes = 21 * 60 + 30;
    expect(times([], prefs: on)[HabitKind.stretch], daily(21, 30));
    final stretched = StretchLogged(
      id: 's1',
      at: at(monday, 9).format(),
      routine: 'after_workout',
      durationSec: 600,
    );
    expect(
      times([stretched], prefs: on)[HabitKind.stretch],
      daily(21, 30, from: 1),
    );
  });

  test(
    'meal reminders come 20 minutes after a learned meal, unless it was eaten',
    () {
      final lunches = [
        for (var w = 1; w <= 3; w++) at(monday.minusDays(7 * w), 12),
      ];
      final mondays = [wall(monday, 12, 20), wall(monday.plusDays(7), 12, 20)];
      expect(times([], meals: lunches)[HabitKind.meal], mondays);
      expect(
        times(
          [],
          meals: [...lunches, at(monday, 12)],
          now: at(monday, 12, 10),
        )[HabitKind.meal],
        mondays.skip(1),
      );
    },
  );

  test(
    'water reminds every 30 minutes while behind pace, and stops on pace',
    () {
      void on(Prefs p) => p.waterReminder = true;
      final today = [
        for (final t in times([], prefs: on)[HabitKind.water]!)
          if (t.day == monday.day) t,
      ];
      expect(today, [
        for (var m = 180; m < 14 * 60; m += 30) wall(monday, 7, m),
      ]);
      final drank = WaterLogged(id: 'w', at: at(monday, 6).format(), ml: 2000);
      expect(
        times([
          drank,
        ], prefs: on)[HabitKind.water]!.where((t) => t.day == monday.day),
        isEmpty,
      );
    },
  );

  test('a fresh install starts every reminder off at open; an install with '
      'a log, or one that set a reminder, keeps Weigh-in and Meals on '
      '(Eric 2026-12-17)', () async {
    Future<Prefs> opened(List<Event> log, [void Function(Prefs)? set]) async {
      final dir = await Directory.systemTemp.createTemp('remind');
      addTearDown(() => dir.delete(recursive: true));
      if (log.isNotEmpty) {
        final model = await openModel(dir, Clock(at(monday, 6)));
        await model.apply(log);
      }
      final prefs = Prefs(MemoryStore());
      set?.call(prefs);
      final alarms = FakeAlarms();
      final model = await openModel(
        dir,
        Clock(at(monday, 6)),
        prefs: prefs,
        alarms: alarms,
      );
      await model.open();
      return prefs;
    }

    final fresh = await opened([]);
    expect([fresh.weighInReminder, fresh.mealReminder], [false, false]);
    final kept = await opened(started);
    expect([kept.weighInReminder, kept.mealReminder], [true, true]);
    final chose = await opened([], (p) => p.mealReminder = true);
    expect([chose.weighInReminder, chose.mealReminder], [true, true]);
  });

  test(
    'the model sets every kind at open, after each line and each change',
    () async {
      final dir = await Directory.systemTemp.createTemp('remind');
      addTearDown(() => dir.delete(recursive: true));
      final alarms = FakeAlarms();
      final model = await openModel(
        dir,
        Clock(at(monday, 6)),
        prefs: Prefs(MemoryStore())..weighInReminder = true,
        alarms: alarms,
      );
      await model.open();
      expect(alarms.reminders, {HabitKind.weighIn: daily(7, 0)});
      await model.apply(started);
      await model.apply([weighIn(at(monday, 6))]);
      await pumpEventQueue();
      expect(alarms.reminders[HabitKind.weighIn], daily(7, 0, from: 1));
      expect(alarms.dismissed, [HabitKind.weighIn]);
      model.changeSettings((p) => p.stretchReminder = true);
      await pumpEventQueue();
      expect(alarms.reminders[HabitKind.stretch], daily(20, 0));
      model.changeSettings((p) => p.weighInReminder = false);
      await pumpEventQueue();
      expect(alarms.reminders.keys, [HabitKind.stretch]);
    },
  );

  test('a Quick log set or cardio clears a workout reminder showing, once a '
      'day (Eric 2026-12-18)', () async {
    final dir = await Directory.systemTemp.createTemp('remind');
    addTearDown(() => dir.delete(recursive: true));
    final alarms = FakeAlarms();
    final model = await openModel(
      dir,
      Clock(at(monday, 18)),
      prefs: Prefs(MemoryStore())..workoutReminder = true,
      alarms: alarms,
    );
    await model.open();
    await model.apply(started);
    OneOff set(String id) => OneOff(
      id: id,
      exercise: 'bench',
      setIndex: 1,
      actualReps: 10,
      weight: 95,
    );
    await model.apply([set('o1')]);
    await model.apply([set('o2')]);
    await pumpEventQueue();
    expect(alarms.dismissed, [HabitKind.workout]);
  });
}
