import 'dart:convert';

import '../account/backup.dart' show Backup;
import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import 'app_state.dart';
import 'commands.dart';
import 'events.dart';
import 'store.dart' show javaUtf8;
import 'time.dart';

/// Why a plan file cannot be imported, or a program not saved, in one sentence
/// for the user.
final class PlanProblem implements Exception {
  const PlanProblem(this.text);

  final String text;
}

/// A plan someone wrote outside the app, as `docs/plan-format.md` describes.
abstract final class PlanFile {
  static const version = 1;
  static const bytesMax = 64 * 1024;
  static const daysMax = 7;
  static const tooLarge = PlanProblem('This file is too large to be a plan.');

  /// The program in [bytes], with no id of its own yet. Throws [PlanProblem].
  static Program read(AppState state, List<int> bytes) {
    if (bytes.length > bytesMax) throw tooLarge;
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      _no('This file is not a plan the app can read.');
    }
    if (json is! Map<String, Object?>) {
      _no('This file is not a plan the app can read.');
    }
    final v = json['version'];
    if (v is int && v > version) {
      _no('This plan needs a newer version of the app.');
    }
    if (v != version) _no('The plan must say "version": $version.');
    final name = _text(json['name'], 'The plan', 'name');
    final weekdays = json['weekdays'];
    if (weekdays != null &&
        !(weekdays is List &&
            weekdays.isNotEmpty &&
            weekdays.every((d) => _within(d, 1, 7)) &&
            weekdays.toSet().length == weekdays.length)) {
      _no('Weekdays must be different numbers from 1 to 7.');
    }
    final days = json['days'];
    if (days is! List || days.isEmpty || days.length > daysMax) {
      _no('A plan must have 1 to $daysMax days.');
    }
    if (weekdays is List && weekdays.length != days.length) {
      _no(
        'The plan must have as many weekdays as days, but it has '
        '${weekdays.length} and ${days.length}.',
      );
    }
    final ids = <String>{};
    final checked = [
      for (final (i, d) in days.indexed) _day(state, i + 1, d, ids),
    ];
    final line = jsonEncode({
      'v': LogCodec.version,
      'seq': 0,
      'ts': '2000-01-01T00:00:00Z',
      'type': 'program_define',
      'program': '',
      'name': name,
      'from': state.program.from ?? state.programId,
      'weekdays': weekdays is List ? ([...weekdays]..sort()) : null,
      'days': [for (final d in checked) d.json],
    });
    final event = LogCodec.decode(line)?.event;
    if (event is! ProgramDefine) {
      _no('This file is not a plan the app can read.');
    }
    final program = event.toProgram();
    for (final (i, d) in program.days.indexed) {
      for (final (j, s) in d.slots.indexed) {
        final (:at, :rule) = checked[i].exercises[j];
        if (rule == null) continue;
        if (s.wave!.reps.toSet().length > 1) {
          _no('$at must have the same reps each week to use a progression.');
        }
        if (s.plan == null) {
          final wrong = _wrongIn(rule, s.wave!.reps.first);
          _no('$at needs a progression with $wrong.');
        }
      }
    }
    Commands.saveProgram(state, program, use: false);
    return program;
  }

  /// The part of [rule] that is wrong for an exercise of [reps], and what it
  /// takes.
  static String _wrongIn(Object? rule, int reps) {
    const whole = 'a whole number from';
    final (kind, weeks, top) = rule is Map
        ? (rule['kind'], rule['weeks'], rule['top'])
        : (null, null, null);
    return switch (kind) {
      'weight' when !_within(weeks, 0, Plans.weeksMax) =>
        '"weeks", $whole 0 to ${Plans.weeksMax}',
      'reps' when !_within(top, reps, Wave.repsMax) =>
        '"top", $whole $reps (its reps) to ${Wave.repsMax}',
      'weight' || 'reps' => '"lb", $whole 0 to ${Plans.lbMax}',
      _ => '"kind": "weight", "reps" or "none"',
    };
  }

  /// The line that saves [program] in place of [old]. Throws [PlanProblem]
  /// when it is too long for the backup, which stops for good at such a line,
  /// unless it is shorter than [old]'s.
  static ProgramDefine define(Program program, [Program? old]) {
    final e = program.toDefine();
    final size = _bytes(e, e.days);
    if (size > Backup.maxLine) {
      final was = old?.toDefine();
      if (was == null || size >= _bytes(was, was.days)) _no(_tooLong(e, size));
    }
    return e;
  }

  static String _tooLong(ProgramDefine e, int size) {
    final over = size - Backup.maxLine;
    final bare = _bytes(e, [
      for (final d in e.days)
        SplitDay(day: d.day, title: d.title, exercises: const []),
    ]);
    if (bare > Backup.maxLine) {
      final days = e.days.length;
      final cut = ((bare - Backup.maxLine) * days / bare).ceil();
      return 'This program has too many days to save. '
          'Take out about $cut of its $days.';
    }
    final count = e.days.fold(0, (n, d) => n + d.exercises.length);
    final cut = (over * count / (over + Backup.maxLine - bare)).ceil();
    return 'This program has too many exercises to save. '
        'Take out about $cut of its $count.';
  }

  /// The size of [e]'s log line with [days], at the longest number and time.
  static int _bytes(ProgramDefine e, List<SplitDay> days) => javaUtf8(
    LogCodec.encode(
      Entry(
        999999999,
        const Stamp(Day(2000, 1, 1), 0, 3600),
        ProgramDefine(
          program: e.program,
          name: e.name,
          from: e.from,
          days: days,
          weekdays: e.weekdays,
        ),
      ),
    ),
  ).length;

  static ({
    Map<String, Object?> json,
    List<({String at, Object? rule})> exercises,
  })
  _day(AppState state, int n, Object? d, Set<String> ids) {
    if (d is! Map<String, Object?>) _no('Day $n is not written as a day.');
    final title = _text(d['title'], 'Day $n', 'title');
    final list = d['exercises'];
    if (list is! List || list.isEmpty) {
      _no('Day $n ($title) must have at least one exercise.');
    }
    final seen = <String>{};
    final exercises = <({String at, Object? rule})>[];
    final slots = <Map<String, Object?>>[];
    for (final (i, e) in list.indexed) {
      final at = 'Day $n ($title), exercise ${i + 1}';
      if (e is! Map<String, Object?>) _no('$at is not written as an exercise.');
      final id = e['exercise'];
      if (id is! String) _no('$at must have an exercise ID.');
      if (!state.moves.containsKey(id)) {
        _no('$at uses "${_short(id)}", which is not in the app.');
      }
      final named = '$at (${state.name(id)})';
      if (!seen.add(id)) _no('$named is already in that day.');
      if (!_within(e['sets'], 1, Wave.setsMax)) {
        _no('$named must have 1 to ${Wave.setsMax} sets.');
      }
      final reps = e['reps'];
      if (reps is! List ||
          reps.length != 3 ||
          !reps.every((r) => _within(r, 1, Wave.repsMax))) {
        _no('$named must have three reps numbers from 1 to ${Wave.repsMax}.');
      }
      final rule = e['progression'];
      exercises.add((at: named, rule: rule));
      slots.add({
        'exercise': id,
        'sets': e['sets'],
        'reps': reps,
        if (rule is Map<String, Object?>)
          'progression': {
            for (final MapEntry(:key, :value) in rule.entries)
              if (value is int || value is String) key: value,
          },
      });
    }
    final day = Commands.slugId(title, 'day', ids.contains);
    ids.add(day);
    return (
      json: {'day': day, 'title': title, 'exercises': slots},
      exercises: exercises,
    );
  }

  /// [v] on one line without control characters or half characters, which the
  /// app cannot draw.
  static String _clean(String v) =>
      v.replaceAll(RegExp(r'[\s\p{Cc}\p{Cs}]+', unicode: true), ' ').trim();

  static String _short(String v) {
    final s = _clean(v);
    return s.runes.length <= Commands.splitNameMax
        ? s
        : '${String.fromCharCodes(s.runes.take(Commands.splitNameMax))}…';
  }

  static String _text(Object? v, String of, String what) {
    final s = v is String ? _clean(v) : '';
    if (s.isEmpty || s.length > Commands.splitNameMax) {
      _no('$of must have a $what of 1 to ${Commands.splitNameMax} characters.');
    }
    return s;
  }

  static bool _within(Object? v, int min, int max) =>
      v is int && v >= min && v <= max;

  static Never _no(String text) => throw PlanProblem(text);
}
