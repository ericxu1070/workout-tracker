import 'dart:math';

import '../form/motions.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import 'stretch_move.dart';
import 'stretch_routine.dart';
import 'stretch_schedule.dart';

Pacing? _pacing(StretchMove m) => m.isDynamic ? Motions.pacing(m) : null;

/// The guided stretch player, run in milliseconds along each move's
/// [MoveSchedule]: a [readySec] get-ready countdown, then its hold; a
/// one-sided move holds its first side, counts [switchSec] to change sides,
/// then holds the second. A dynamic move fills its holds with paced reps.
final class StretchPlayerState {
  StretchPlayerState(
    this.routine, {
    int initialMoveIndex = 0,
    Pacing? Function(StretchMove) pacing = _pacing,
  }) : moves = routine.moves,
       _pacingOf = pacing {
    _moveIndex = initialMoveIndex.clamp(0, max(moves.length - 1, 0));
    final move = currentMove;
    _schedule = move == null ? null : MoveSchedule(move, _pacingOf(move));
    _span = _schedule?.spans.first;
    _readyRemaining = moves.isEmpty ? 0 : readySec;
    _secondsRemaining = move?.firstSideSec ?? 0;
    _isFinished = moves.isEmpty;
    _pending.addAll(_schedule?.cues.where((c) => c.atMs == 0) ?? const []);
    _sync();
  }

  static const readySec = MoveSchedule.readyMs ~/ 1000;
  static const switchSec = MoveSchedule.switchMs ~/ 1000;

  final StretchRoutine routine;
  final List<StretchMove> moves;
  final Pacing? Function(StretchMove) _pacingOf;

  late int _moveIndex;
  MoveSchedule? _schedule;
  var _msIntoMove = 0;
  Span? _span;
  late int _readyRemaining;
  late int _secondsRemaining;
  (int, Phase)? _repPhase;
  var _playedMs = 0;
  var _isPaused = false;
  late bool _isFinished;
  final _completed = <String>[];
  final _pending = <Cue>[];

  int get moveIndex => _moveIndex;
  StretchMove? get currentMove =>
      _moveIndex < moves.length ? moves[_moveIndex] : null;
  StretchMove? get nextMove =>
      _moveIndex + 1 < moves.length ? moves[_moveIndex + 1] : null;

  /// The current move's timeline; null once there is none.
  MoveSchedule? get schedule => _schedule;

  int get msIntoMove => _msIntoMove;

  /// The getting ready, hold or switch under way.
  Span? get span => _span;

  bool get isSecondSide => _span?.side == 1;

  bool get isGettingReady =>
      _span?.stage == Stage.ready || _span?.stage == Stage.switchSides;

  /// Whole seconds left to get into position or switch sides, rounded up; 0
  /// while holding.
  int get readyRemaining => _readyRemaining;

  /// Whole seconds left of this side's hold, rounded up; the whole side while
  /// getting ready for it.
  int get secondsRemaining => _secondsRemaining;

  int get countdownSec => (_span?.lengthMs ?? 0) ~/ 1000;

  int get countdownMsLeft =>
      _span == null ? 0 : max(_span!.endMs - _msIntoMove, 0);

  RepPosition? get rep => _schedule?.repAt(_msIntoMove);

  /// Seconds into the move's motion where its reps are, for its figure to
  /// keep in step with them; 0 outside a rep.
  double get motionSec => switch ((rep, currentMove)) {
    (final r?, final m?) => Motions.motionSec(m, r),
    _ => 0,
  };

  (int, Phase)? get repPhase => _repPhase;

  int get elapsedTotalSec => _playedMs ~/ 1000;

  bool get isPaused => _isPaused;

  bool get isFinished => _isFinished;

  List<String> get completedMoves => List.of(_completed);

  /// The cues passed since the last call, oldest first.
  List<Cue> drainCues() {
    final out = List.of(_pending);
    _pending.clear();
    return out;
  }

  /// The share of the routine held so far, as the Kotlin app's Float gives it.
  double get progressFraction {
    if (moves.isEmpty) return 1;
    final move = currentMove;
    final sp = _span;
    if (move == null || sp == null) return 1;
    final held = sp.stage == Stage.hold
        ? (_msIntoMove - sp.startMs) + sp.side * move.firstSideSec * 1000
        : sp.side == 1
        ? move.firstSideSec * 1000
        : 0;
    final part = toFloat(longToFloat(held) / longToFloat(move.holdSec * 1000));
    return toFloat(toFloat(_moveIndex + part) / moves.length);
  }

  /// Moves the clock on [ms], through as many moves as that takes,
  /// collecting the cues it passes.
  void advance(int ms) {
    if (_isPaused || _isFinished) return;
    _playedMs += ms;
    var left = ms;
    while (left > 0 && !_isFinished) {
      final s = _schedule;
      if (s == null) return;
      final step = min(left, s.totalMs - _msIntoMove);
      final from = _msIntoMove;
      _msIntoMove += step;
      left -= step;
      _pending.addAll(
        s.cues.where(
          (c) => c.atMs > from && c.atMs <= _msIntoMove && c.atMs < s.totalMs,
        ),
      );
      if (_msIntoMove >= s.totalMs) {
        _advanceMove();
      } else {
        _sync();
      }
    }
  }

  void tick() => advance(1000);

  void togglePause() => _isPaused = !_isPaused;

  void pause() => _isPaused = true;

  void resume() => _isPaused = false;

  void skipNext() {
    if (!_isFinished) _advanceMove();
  }

  void skipPrev() {
    if (moves.isEmpty) return;
    _begin(max(_moveIndex - 1, 0));
    _isFinished = false;
  }

  bool _held() => switch (_schedule) {
    null => false,
    final s =>
      _msIntoMove > s.spans.firstWhere((x) => x.stage == Stage.hold).startMs,
  };

  void _advanceMove() {
    if (_held()) {
      if (currentMove case final m?) _completed.add(m.id);
    }
    if (_moveIndex + 1 < moves.length) {
      _begin(_moveIndex + 1);
    } else {
      _msIntoMove = _schedule?.totalMs ?? 0;
      _secondsRemaining = 0;
      _readyRemaining = 0;
      _repPhase = null;
      _isFinished = true;
    }
  }

  void _begin(int i) {
    _moveIndex = i;
    final s = MoveSchedule(moves[i], _pacingOf(moves[i]));
    _schedule = s;
    _msIntoMove = 0;
    _pending.addAll(s.cues.where((c) => c.atMs == 0));
    _sync();
  }

  void _sync() {
    final s = _schedule;
    if (s == null) return;
    final sp = s.spanAt(_msIntoMove);
    _span = sp;
    int ceilSec(int ms) => (ms + 999) ~/ 1000;
    final hold = sp.stage == Stage.hold
        ? sp
        : s.spans.firstWhere((x) => x.stage == Stage.hold && x.side == sp.side);
    _readyRemaining = sp.stage == Stage.hold
        ? 0
        : ceilSec(sp.endMs - _msIntoMove);
    _secondsRemaining = ceilSec(hold.endMs - max(_msIntoMove, hold.startMs));
    _repPhase = switch (rep) {
      null => null,
      final r => (r.rep, r.phase),
    };
  }

  /// The `stretch` line's event: the moves held, the one under way included
  /// once it reached its hold, and at least a second of time.
  StretchLogged createLoggedEvent({String? id, required Stamp at}) {
    final current = currentMove;
    return StretchLogged(
      id: id ?? 'st${at.epochSecond}',
      at: at.format(),
      routine: routine.id,
      durationSec: max(elapsedTotalSec, 1),
      moves: {
        ..._completed,
        if (current != null && !_isFinished && _held()) current.id,
      }.toList(),
    );
  }
}
