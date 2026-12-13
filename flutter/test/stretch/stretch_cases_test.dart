import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_move.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_player.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch/stretch_schedule.dart';
import 'package:test/test.dart';

import '../engine/cases.dart';

final _day = Day(2030, 3, 14);
final _at = Stamp(_day, 19 * 3600 + 5 * 60 + 7, -7 * 3600);

String _stage(Stage s) => switch (s) {
  Stage.ready => 'READY',
  Stage.hold => 'HOLD',
  Stage.switchSides => 'SWITCH',
};

List<Object?> _span(Span s) => [_stage(s.stage), s.side, s.startMs, s.lengthMs];

List<Object?>? _rep(RepPosition? r) => r == null
    ? null
    : [
        r.rep,
        r.reps,
        r.phase.name.toUpperCase(),
        r.phaseFraction,
        r.repFraction,
      ];

List<Object?> _cues(List<Cue> cs) => [
  for (final c in cs) [c.atMs, c.words],
];

StretchMove _move(Object? m) {
  final x = m as Map<String, Object?>;
  return StretchMoves.of(x['move'] as String)!
      .copyWith(holdSec: x['hold'] as int, isDynamic: x['dynamic'] as bool);
}

List<Object?> _snap(StretchPlayerState p) => [
  p.moveIndex,
  p.msIntoMove,
  p.span == null ? null : _span(p.span!),
  p.readyRemaining,
  p.secondsRemaining,
  p.countdownSec,
  p.countdownMsLeft,
  _rep(p.rep),
  p.repPhase == null
      ? null
      : [p.repPhase!.$1, p.repPhase!.$2.name.toUpperCase()],
  p.elapsedTotalSec,
  p.isPaused,
  p.isFinished,
  p.isSecondSide,
  p.isGettingReady,
  p.completedMoves,
  p.progressFraction,
  _cues(p.drainCues()),
];

StretchRoutine _routine(Input i) {
  if (i['custom'] case final List<Object?> moves) {
    return StretchRoutine(i['routine'] as String, 'Custom', '', '', [
      for (final m in moves) _move(m),
    ], custom: true);
  }
  return [
    ...StretchRoutines.all(null, _day),
    StretchRoutines.flexibilityBack(),
    StretchRoutines.flexibilityRest(),
  ].firstWhere((r) => r.id == i['routine'] && r.name == i['name']);
}

Object? _player(Input i) {
  final p = StretchPlayerState(
    _routine(i),
    initialMoveIndex: i['start'] as int,
  );
  final steps = <Object?>[_snap(p)];
  for (final op in (i['ops'] as List<Object?>).cast<List<Object?>>()) {
    switch (op[0]) {
      case 'pause':
        p.pause();
      case 'resume':
        p.resume();
      case 'toggle':
        p.togglePause();
      case 'next':
        p.skipNext();
      case 'prev':
        p.skipPrev();
      case 'tick':
        p.tick();
      default:
        p.advance(op[1] as int);
    }
    steps.add(_snap(p));
  }
  return {
    'steps': steps,
    'line': LogCodec.encode(Entry(1, _at, p.createLoggedEvent(at: _at))),
    'named': LogCodec.encode(
      Entry(2, _at, p.createLoggedEvent(id: 'st1', at: _at)),
    ),
  };
}

Map<String, Object?> _routineOut(StretchRoutine x) => {
  'id': x.id,
  'name': x.name,
  'description': x.description,
  'frequency': x.frequency,
  'note': x.note,
  'custom': x.custom,
  'goal': x.goal,
  'pick': x.pick,
  'key': x.key,
  'minutes': x.estimatedMinutes,
  'total': x.totalDurationSec,
  'moves': [
    for (final m in x.moves) [m.id, m.holdSec, m.isDynamic, m.isUnilateral],
  ],
};

void main() {
  replay('stretch_pacing', 0, (i) {
    final p = motionPacing(StretchMoves.of(i['move'] as String)!);
    return [p.stretch, p.hold, p.release];
  });

  replay('stretch_schedule', 0, (i) {
    final move = _move(i);
    final pacing = switch (i['pacing']) {
      null => null,
      final List<Object?> p => Pacing(num_(p[0]), num_(p[1]), num_(p[2])),
      _ => throw ArgumentError(i['pacing']),
    };
    final s = MoveSchedule(move, pacing);
    final at = (i['at'] as List<Object?>).cast<int>();
    return {
      'spans': [for (final x in s.spans) _span(x)],
      'total': s.totalMs,
      'cues': _cues(s.cues),
      'reps': [for (final x in s.spans) s.reps(x.lengthMs)],
      'spanAt': [for (final t in at) s.spans.indexOf(s.spanAt(t))],
      'repAt': [for (final t in at) _rep(s.repAt(t))],
    };
  });

  replay('stretch_player', 0, _player);

  replay('stretch_routines', 0, (i) {
    final day = Day.parse(i['date'] as String);
    final lines = (i['lines'] as List<Object?>?)?.cast<String>();
    final state = lines == null
        ? null
        : AppState.fold([for (final l in lines) ?LogCodec.decode(l)]);
    return {
      'all': [
        for (final r in StretchRoutines.all(state, day))
          r.custom || r.id == StretchRoutines.idAfterWorkout || state == null
              ? _routineOut(r)
              : r.key,
      ],
      'of': {
        for (final id in [
          ...(state == null && day == _day
              ? [...(StretchRoutines.ids.toList()..sort()), '', 'nope']
              : [
                  StretchRoutines.idAfterWorkout,
                  StretchRoutines.idFlexibility,
                ]),
          ...?state?.customStretches.keys,
        ])
          id: _routineOut(StretchRoutines.of(id, state, day)),
      },
    };
  });
}
