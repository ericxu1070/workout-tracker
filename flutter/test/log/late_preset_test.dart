import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

const _stamp = Stamp(Day(2026, 11, 20), 0, 0);

const _days = [
  ProgramDay('mine', 'Mine', [
    Slot('squat', Tier.custom, Wave(3, [8, 8, 8])),
  ]),
];

AppState _log(List<Event> events) =>
    events.fold(AppState(), (s, e) => s.apply(Entry(0, _stamp, e)));

SetLogged _set(String session) => SetLogged(
  sessionId: session,
  exercise: 'squat',
  tier: Tier.custom.id,
  stage: '',
  setIndex: 1,
  targetReps: 8,
  actualReps: 8,
  targetWeight: 100,
  weight: 100,
  amrap: false,
);

void main() {
  // The IDs the builder could give a user's program before these presets
  // shipped.
  for (final id in ['bbr', 'wendler', 'wendler_bbb']) {
    final own = Program(id, 'Mine', _days, 'gzclp');

    test("a user's own program named $id before the preset shipped stays, with "
        'its history and the sessions logged on the preset since', () {
      final late = Programs.of(id).days.last.id;
      final s = _log([
        own.toDefine(),
        ProgramChosen(program: id),
        SessionStart(sessionId: 'a', program: id, day: 'mine'),
        _set('a'),
        SessionEnd(
          sessionId: 'a',
          program: id,
          day: 'mine',
          startedAt: _stamp.toString(),
          durationSec: 60,
        ),
        SessionStart(sessionId: 'b', program: id, day: late),
        _set('b'),
        SessionEnd(
          sessionId: 'b',
          program: id,
          day: late,
          startedAt: _stamp.toString(),
          durationSec: 60,
        ),
      ]);
      expect(s.customPrograms[id]?.name, 'Mine');
      expect(s.program.name, 'Mine');
      expect([for (final x in s.sessions) x.day.id], ['mine', late]);
      expect(s.sessions.last.program.custom, isFalse);
      expect(s.nextDay.id, 'mine');
      expect(s.presets.map((p) => p.id), isNot(contains(id)));
      final gone = s.apply(Entry(0, _stamp, ProgramRemove(program: id)));
      expect(gone.programId, 'gzclp');
      expect(gone.presets.map((p) => p.id), contains(id));
    });
  }

  test(
    'a program defined with the ID of an older preset is still left out',
    () {
      final s = _log([const Program('ppl', 'Mine', _days, 'gzclp').toDefine()]);
      expect(s.customPrograms, isEmpty);
    },
  );

  test('a new program never gets a hyphen, which every new preset has, nor '
      "a preset's ID", () {
    for (final name in [
      'my-plan',
      '5-3-1',
      '--',
      'Näme – x',
      for (final p in Programs.all) ...[p.id, p.name],
    ]) {
      final events = Commands.saveProgram(
        AppState(),
        Program('', name, _days, 'gzclp'),
        use: false,
      );
      final id = events.whereType<ProgramDefine>().single.program;
      expect(id, isNot(contains('-')), reason: name);
      expect(Programs.all.map((p) => p.id), isNot(contains(id)));
    }
  });
}
