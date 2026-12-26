import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/notice_log.dart'
    show noticeLog, noticeMark, noticeUndo;
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/alarms.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/theme.dart' show Palettes;
import 'package:repsilon/ui/theme.dart' as look show Tint;
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/format.dart';

import '../onboarding/harness.dart'
    show Rig, guard, launch, settle, tapLabel, tapText;
import '../workout/harness.dart' show answer, lines, shownNumber;
import 'fakes.dart';
import 'workout_bar_content_test.dart' show lifting;
import '../looks.dart' show darkTheme;

final t0 = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);

void main() {
  late Directory dir;
  late File file;
  late Clock clock;
  late AppModel model;

  FakeAlarms alarms() => model.alarms as FakeAlarms;
  Exercise lift() =>
      model.prefs.plates.prescribe(model.state.sessionExercises().first);
  int logged() => model.state.active!.sets.length;
  void wait(int sec) => clock.now = clock.now.plusSeconds(sec);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notice');
    file = File('${dir.path}/$logName');
    clock = Clock(t0);
    model = await openModel(dir, clock);
    await model.apply(
      Commands.setup({for (final l in Lift.values) l: 135}, Programs.gzclp),
    );
    for (var m = Commands.missingWeight(model.state); m != null;) {
      await model.apply(Commands.startingWeight(model.state, m, 60));
      m = Commands.missingWeight(model.state);
    }
    await model.apply(Commands.start(model.state, clock.now));
    wait(60);
  });
  tearDown(() => dir.delete(recursive: true));

  test('Log on the notice says its set, writes what Log in the app writes, '
      'starts the rest and backs up', () async {
    var backups = 0;
    model.appended = () => backups++;
    final ex = lift();
    expect(alarms().next, '${ex.name} set 1 · ${ex.weight} lb × 3');
    expect(alarms().log?.label, 'Log ${ex.weight} lb × 3');
    expect(alarms().undo, isNull);
    final before = model.state;
    final inApp = setEvents(before, model.prefs, ex, 1, ex.weight!, 3, t0);
    await model.noticeTap(alarms().log!.tap);
    final set = model.state.active!.at(ex, 1)!;
    expect(lines([set.event]), lines(inApp));
    expect(set.ts, clock.now);
    expect(alarms().rest?.label, restLabel(ex, 1));
    expect(model.prefs.restLabel, restLabel(ex, 1));
    expect(alarms().next, startsWith('${ex.name} set 2 · '));
    expect(alarms().undo?.label, 'Undo');
    expect(backups, 1);
    expect((await openModel(dir, clock)).state.active!.sets, hasLength(1));
  });

  test('a color picked during a workout or a run shows on its notice at once, '
      'and changes nothing else on it', () async {
    final a = alarms();
    void pick(Tint tint) =>
        model.changeSettings((p) => p.theme = (mode: p.theme.mode, tint: tint));
    await model.noticeTap(a.log!.tap);
    expect(a.workoutColors, Palettes.of(true, look.Tint.iris));
    final before = (a.workout, a.next, a.log, a.undo, a.rest);
    pick(Tint.pine);
    expect(a.workoutColors, Palettes.of(true, look.Tint.pine));
    expect((a.workout, a.next, a.log, a.undo, a.rest), before);
    expect(a.cardioColors, isNull);
    await model.apply(Commands.end(model.state, clock.now, null));
    await model.apply(
      Commands.startCardio(model.state, Activities.all.first, clock.now),
    );
    expect(a.cardioColors, Palettes.of(true, look.Tint.pine));
    final run = a.cardio;
    pick(Tint.graphite);
    expect(a.cardioColors, Palettes.of(true, look.Tint.graphite));
    expect(a.cardio, run);
  });

  test('two taps at once, a tap on the button that takes its place, and an '
      'old notification each log nothing more', () async {
    final tap = alarms().log!.tap;
    await [model.noticeTap(tap), model.noticeTap(tap)].wait;
    expect(logged(), 1);
    await model.noticeTap(alarms().log!.tap);
    await model.noticeTap(alarms().undo!.tap);
    expect(logged(), 1);
    wait(10);
    await model.noticeTap(tap);
    expect(logged(), 1);
    await model.noticeTap(alarms().log!.tap);
    expect(logged(), 2);
  });

  test('a tap while the app writes the same set logs it once, and one while '
      'it writes something else is not lost', () async {
    final ex = lift();
    final tap = alarms().log!.tap;
    final app = model.apply(
      Commands.logSet(model.state, ex, 1, 3, ex.weight!, clock.now, {}),
    );
    await model.noticeTap(tap);
    expect(await app, hasLength(1));
    expect(logged(), 1);
    expect(alarms().undo, isNull, reason: 'logged in the app');
    wait(10);
    final cup = model.apply([
      WaterLogged(id: 'c', at: clock.now.format(), ml: 250),
    ]);
    await model.noticeTap(alarms().log!.tap);
    expect(await cup, hasLength(1));
    expect(logged(), 2);
  });

  test('Undo takes back the sets the notice logged, newest first, and not '
      'one edited since', () async {
    await model.noticeTap(alarms().log!.tap);
    wait(60);
    await model.noticeTap(alarms().log!.tap);
    wait(60);
    expect(alarms().undo?.tap, contains('"set_index":2,'));
    await model.noticeTap(alarms().undo!.tap);
    expect(alarms().rest, isNull);
    expect(model.prefs.restEndMillis, 0);
    expect(alarms().undo?.tap, contains('"set_index":1,'));
    final old = alarms().undo!.tap;
    final ex = lift();
    await model.apply(
      Commands.logSet(model.state, ex, 1, 2, ex.weight!, clock.now, {}),
    );
    expect(alarms().undo, isNull);
    wait(60);
    await model.noticeTap(old);
    expect(logged(), 1);
  });

  test('Undo is gone once anything in the set was edited in the app, and a tap '
      'on the old one takes nothing', () async {
    await model.apply(
      Commands.swap(model.state, lift(), 'Single-leg calf raise'),
    );
    List<Event> set(int i, {int l = 3, int r = 3, double? rpe}) => setEvents(
      model.state,
      model.prefs,
      lift(),
      i,
      50,
      l,
      clock.now,
      right: r,
      rpe: rpe,
    );
    await model.apply(set(1));
    for (final edit in [
      () => set(2, rpe: 8),
      () => set(2, l: 5),
      () => set(2, r: 5),
      () => set(2, l: 2),
    ]) {
      wait(60);
      await model.noticeTap(alarms().log!.tap);
      final old = alarms().undo!.tap;
      wait(60);
      expect(await model.apply(edit()), hasLength(1));
      expect(alarms().undo, isNull);
      final bytes = file.readAsBytesSync();
      await model.noticeTap(old);
      expect(file.readAsBytesSync(), bytes);
      await model.apply(Commands.clearSet(model.state, lift(), 2));
    }
  });

  test('Undo is gone once a two-sided set got an RPE', () async {
    await model.noticeTap(alarms().log!.tap);
    final old = alarms().undo!.tap;
    wait(60);
    final ex = lift();
    await model.apply(
      setEvents(
        model.state,
        model.prefs,
        ex,
        1,
        ex.weight!,
        3,
        clock.now,
        rpe: 8,
      ),
    );
    expect(model.state.active!.at(ex, 1)!.event.rpe, 8);
    expect(alarms().undo, isNull);
    await model.noticeTap(old);
    expect(logged(), 1);
  });

  for (final (name, weight, label, check)
      in <(String, int, String, bool Function(SetLogged))>[
        ('Assisted pull-up', 40, 'Log 40 lb × 3', (e) => e.addedLb == -40),
        (
          'Single-leg calf raise',
          50,
          'Log 50 lb × 3',
          (e) => (e.left, e.right, e.actualReps) == (3, 3, 3),
        ),
      ]) {
    test('Log on the notice writes $name as the page does, and Undo takes it '
        'back', () async {
      await model.apply(Commands.swap(model.state, lift(), name));
      expect(lift().name, name);
      expect(alarms().log, isNull, reason: 'no weight yet');
      await model.apply(
        setEvents(model.state, model.prefs, lift(), 1, weight, 3, clock.now),
      );
      wait(60);
      expect(alarms().next, startsWith('$name set 2 · '));
      expect(alarms().log?.label, label);
      final inApp = setEvents(
        model.state,
        model.prefs,
        lift(),
        2,
        weight,
        3,
        clock.now,
      );
      await model.noticeTap(alarms().log!.tap);
      final set = model.state.active!.at(lift(), 2)!.event;
      expect(lines([set]), lines(inApp));
      expect(check(set), isTrue);
      final again = (await openModel(dir, clock)).state.active!;
      expect(
        alarms().undo?.tap,
        'undo|${noticeMark(again, again.at(lift(), 2)!)}',
        reason: 'the same after the app was closed',
      );
      wait(10);
      await model.noticeTap(alarms().undo!.tap);
      expect(logged(), 1);
    });
  }

  test('an exercise added to the day is logged from the notice after the '
      'ones before it', () async {
    final s = model.state;
    await model.apply(
      Commands.addExercise(
        s,
        s.program,
        s.active!.day,
        'Single-leg calf raise',
      ),
    );
    final ex = model.state.sessionExercises().firstWhere(
      (e) => e.name == 'Single-leg calf raise',
    );
    await model.apply(Commands.editWeight(model.state, ex, 50));
    while (nextOpen(model.state).id != ex.id) {
      final e = nextOpen(model.state);
      final i = [
        for (var i = 1; i <= e.scheme.sets; i++)
          if (model.state.active!.at(e, i) == null) i,
      ].first;
      await model.apply(
        Commands.logSet(model.state, e, i, 9, 60, clock.now, {}),
      );
      wait(60);
    }
    expect(alarms().next, startsWith('${ex.name} set 1 · 50 lb'));
    await model.noticeTap(alarms().log!.tap);
    final set = model.state.active!.at(ex, 1)!.event;
    final reps = ex.scheme.reps;
    expect((set.weight, set.left, set.right), (50, reps, reps));
  });

  test('a set done to its limit has no Log, the last one ends the rest, and '
      'an ended workout takes no tap', () async {
    final id = model.state.active!.id;
    final ex = lift();
    var tap = '';
    while (alarms().log != null) {
      tap = alarms().log!.tap;
      await model.noticeTap(tap);
      wait(60);
    }
    expect(logged(), ex.scheme.sets - 1);
    final open = nextOpen(model.state);
    expect(open.scheme.amrap, isTrue);
    for (final e in model.state.sessionExercises()) {
      for (var i = 1; i <= e.scheme.sets; i++) {
        if (model.state.active!.at(e, i) != null) continue;
        if (alarms().log case final b?) {
          await model.noticeTap(b.tap);
        } else {
          await model.apply(
            Commands.logSet(model.state, e, i, 9, 60, clock.now, {}),
          );
        }
        wait(60);
      }
    }
    expect(unloggedSets(model.state), 0);
    expect(alarms().log, isNull);
    await model.apply(Commands.end(model.state, clock.now, null));
    final bytes = file.readAsBytesSync();
    await model.noticeTap(tap);
    await model.noticeTap('undo|$id');
    expect(file.readAsBytesSync(), bytes);
    expect(alarms().workout, isNull);
  });

  test('a workout left open for hours takes no tap until Keep going', () async {
    final tap = alarms().log!.tap;
    wait(stillLiftingAfterSec + 60);
    await model.noticeTap(tap);
    expect(logged(), 0);
    expect(alarms().log, isNull);
    model.keepGoing();
    expect(alarms().log?.tap, tap);
    await model.noticeTap(tap);
    expect(logged(), 1);
  });

  test('a set the disk refuses is not shown as logged, and the tap says so '
      'to the phone', () async {
    final bytes = file.readAsBytesSync();
    file.deleteSync();
    Directory(file.path).createSync();
    final tap = alarms().log!.tap;
    await expectLater(
      model.noticeTap(tap),
      throwsA(isA<FileSystemException>()),
    );
    expect(alarms().rest, isNull);
    Directory(file.path).deleteSync();
    file.writeAsBytesSync(bytes);
  });

  for (final broken in ['["s1', '{}', '[7,null]']) {
    test(
      'with $broken stored for the sets logged from the notice, Log writes '
      'its set once, tells the page, starts the rest and offers Undo',
      () async {
        final store = MemoryStore();
        await store.put('notice_sets', broken);
        final model = await openModel(dir, clock, prefs: Prefs(store));
        final alarms = model.alarms as FakeAlarms;
        final ex = model.prefs.plates.prescribe(
          model.state.sessionExercises().first,
        );
        var told = 0;
        model.addListener(() => told++);
        final tap = noticeLog(model.state, model.prefs)!.button.tap;
        await model.noticeTap(tap);
        expect(model.state.active!.sets, hasLength(1));
        expect(told, greaterThan(0));
        expect(alarms.rest?.label, restLabel(ex, 1));
        expect(alarms.next, startsWith('${ex.name} set 2'));
        wait(60);
        await model.noticeTap(tap);
        expect(model.state.active!.sets, hasLength(1));
        await model.noticeTap(alarms.undo!.tap);
        expect(model.state.active!.sets, isEmpty);
      },
    );
  }

  test('a bad row beside a set logged from the notice leaves that set logged, '
      'with its Undo', () async {
    await model.noticeTap(alarms().log!.tap);
    final [mark] = model.prefs.noticeSets;
    final store = MemoryStore();
    await store.put('notice_sets', jsonEncode([7, mark, null]));
    final again = await openModel(dir, clock, prefs: Prefs(store));
    expect(again.state.active!.sets, hasLength(1));
    expect(noticeUndo(again.state, again.prefs)?.button.tap, 'undo|$mark');
    expect(noticeLog(again.state, again.prefs)?.i, 2);
    await store.put('notice_sets', '[7]');
    expect(noticeUndo(again.state, again.prefs), isNull);
    expect(noticeLog(again.state, again.prefs)?.i, 2);
  });

  testWidgets('a tap reaches the app over the channel, and the open workout '
      'page shows the set', (tester) async {
    final Rig rig = lifting(darkTheme, restLeft: null);
    await launch(tester, rig);
    rig.alarms.action = NoticeAction.openWorkout;
    Future<void> send(String method, [Object? args]) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          alarmsChannel.name,
          alarmsChannel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
    await send('action');
    await settle(tester);
    final ex = rig.model.state.sessionExercises().first;
    expect(find.bySemanticsLabel('Log ${ex.name} set 2'), findsWidgets);
    await rig.model.resumed();
    await send('tap', rig.alarms.log!.tap);
    await settle(tester);
    expect(find.bySemanticsLabel('Clear ${ex.name} set 2'), findsWidgets);
    expect(rig.model.state.active!.at(ex, 2), isNotNull);
    await tester.pump(const Duration(seconds: 9));
  });

  for (final (where, weight, set2) in [
    ('page', 45, 55),
    ('notice', 45, 55),
    ('page', 65, 65),
    ('notice', 65, 65),
  ]) {
    testWidgets('Easy after set 1 at 45 lb, cleared and logged again on the '
        '$where at $weight lb: set 2 is $set2 lb', (tester) async {
      final rig = Rig()..prefs.onboarding = Onboarding.done;
      final model = rig.model;
      Exercise squat() => model.state.sessionExercises().first;
      Future<void> write(String label) async {
        await guard(tester);
        await tapLabel(tester, label);
      }

      await launch(tester, rig);
      await tapText(tester, 'Start workout');
      await write('Log Squat set 1');
      await answer(tester, 'Easy');
      expect(shownNumber(tester, 'Squat set 2 weight'), '55');
      await write('Clear Squat set 1');
      expect(model.state.active!.sets, isEmpty);
      if (weight != 45) {
        await model.apply(Commands.editWeight(model.state, squat(), weight));
        await settle(tester);
      }
      if (where == 'page') {
        await write('Log Squat set 1');
      } else {
        await model.noticeTap(rig.alarms.log!.tap);
        await settle(tester);
      }
      expect(model.state.active!.at(squat(), 1)!.event.weight, weight);
      expect(shownNumber(tester, 'Squat set 2 weight'), '$set2');
      expect(rig.alarms.next, startsWith('Squat set 2 · $set2 lb'));
      await tester.pump(const Duration(seconds: 9));
    });
  }
}

Exercise nextOpen(AppState s) => s.sessionExercises().firstWhere(
  (e) =>
      [for (var i = 1; i <= e.scheme.sets; i++) s.active!.at(e, i)]
          .contains(null),
);
