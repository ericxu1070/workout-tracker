import 'dart:math';

import 'package:flutter/widgets.dart';

import '../log/commands.dart';
import '../platform/screen.dart';
import '../stretch/stretch_coach.dart';
import '../stretch/stretch_move.dart';
import '../stretch/stretch_player.dart';
import '../stretch/stretch_routine.dart';
import '../stretch/stretch_schedule.dart';
import '../stretch_ui/player_screen.dart' show CountdownRing;
import '../ui/components.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// Seconds one tap of the timer's minus or plus moves a hold.
const holdStep = 5;

/// Train at home's timer for a hold (ADR 54): [seconds] on a stepper, a
/// side for a [oneSided] hold, until Start; then the stretch player's
/// get-ready, hold, switch and second hold over one move, with its ring and
/// its cues through [coach]. The end hands [onHeld] the whole seconds held
/// on the left (or only) side and the right; Stop hands what was held so far,
/// and on a one-sided hold's first side ends that side instead. Cancel, or
/// [running] going false, stops it with nothing handed on. The screen stays
/// on from Start until the timer stops or leaves.
class HoldTimer extends StatefulWidget {
  const HoldTimer({
    super.key,
    required this.name,
    required this.seconds,
    required this.oneSided,
    required this.coach,
    required this.running,
    required this.onCancel,
    required this.onHeld,
  });

  final String name;
  final int seconds;
  final bool oneSided;
  final StretchCoach Function() coach;
  final bool running;
  final VoidCallback onCancel;
  final void Function(int left, int? right) onHeld;

  @override
  State<HoldTimer> createState() => _HoldTimerState();
}

class _HoldTimerState extends State<HoldTimer>
    with SingleTickerProviderStateMixin {
  late var _seconds = widget.seconds.clamp(
    Commands.quickSeconds.first,
    Commands.quickSeconds.last,
  );
  StretchPlayerState? _player;
  StretchCoach? _coach;
  late final _ticker = createTicker(_frame);
  Duration? _last;
  var _carryUs = 0;
  int? _firstSideMs;
  var _handed = false;
  final _keep = KeepOn();

  @override
  void didUpdateWidget(HoldTimer old) {
    super.didUpdateWidget(old);
    if (old.running && !widget.running) _halt();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _coach?.close();
    _keep(false);
    super.dispose();
  }

  void _start() {
    _coach = widget.coach();
    setState(
      () => _player = StretchPlayerState(
        StretchRoutine('hold', widget.name, '', '', [
          StretchMove(
            id: 'hold',
            name: widget.name,
            targetArea: BodyArea.spine,
            holdSec: widget.oneSided ? 2 * _seconds : _seconds,
            cue: '',
            isUnilateral: widget.oneSided,
          ),
        ]),
      ),
    );
    _ticker.start();
    _keep(true);
  }

  void _frame(Duration at) {
    final player = _player;
    if (player == null) return;
    final last = _last;
    _last = at;
    if (last == null) return;
    _carryUs += (at - last).inMicroseconds;
    final ms = _carryUs ~/ 1000;
    _carryUs -= ms * 1000;
    player.advance(min(ms, 250));
    player.drainCues().forEach(_coach!.play);
    if (player.isFinished) {
      _hand();
    } else {
      setState(() {});
    }
  }

  void _halt() {
    _ticker.stop();
    _coach?.hush();
    _keep(false);
  }

  Span _holdOf(int side) => _player!.schedule!.spans.firstWhere(
    (s) => s.stage == Stage.hold && s.side == side,
  );

  int _held(int side) {
    final span = _holdOf(side);
    final ms = side == 0 && _firstSideMs != null
        ? _firstSideMs!
        : (_player!.msIntoMove - span.startMs).clamp(0, span.lengthMs);
    return (ms + 500) ~/ 1000;
  }

  void _hand() {
    if (_handed) return;
    _handed = true;
    _halt();
    final left = _held(0);
    final right = widget.oneSided ? _held(1) : null;
    if (left < 1 || (right != null && right < 1)) {
      widget.onCancel();
    } else {
      widget.onHeld(left, right);
    }
  }

  void _stop() {
    final player = _player!;
    if (_handed) return;
    if (!widget.oneSided || player.isSecondSide) {
      _hand();
      return;
    }
    _firstSideMs = player.msIntoMove - _holdOf(0).startMs;
    _coach!.hush();
    final switching = _holdOf(0).endMs;
    player.advance(switching - player.msIntoMove);
    player.drainCues().where((c) => c.atMs == switching).forEach(_coach!.play);
    setState(() {});
  }

  void _cancel() {
    if (_handed) return;
    _handed = true;
    _halt();
    widget.onCancel();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final side = !widget.oneSided
        ? null
        : player?.isSecondSide ?? false
        ? 'Right side'
        : 'Left side';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(
          widget.name,
          body: switch ((player, side)) {
            (null, null) => 'Hold, and the seconds held log as one set.',
            (null, _) => 'Hold each side, and the seconds held log as one set.',
            (_, final s) => s,
          },
        ),
        const SizedBox(height: Space.xxl),
        if (player == null)
          Stepper(
            '$_seconds',
            () => setState(() => _seconds = max(_seconds - holdStep, holdStep)),
            () => setState(
              () => _seconds = min(
                _seconds + holdStep,
                Commands.quickSeconds.last,
              ),
            ),
            unit: 's',
            label: 'hold',
            repeat: true,
            canMinus: _seconds > holdStep,
            canPlus: _seconds < Commands.quickSeconds.last,
          )
        else
          Center(child: CountdownRing(player)),
        const SizedBox(height: Space.xxl),
        if (player == null)
          PillPair('Cancel', _cancel, 'Start', _start)
        else
          PillPair(
            'Cancel',
            _cancel,
            widget.oneSided && !player.isSecondSide ? 'Next side' : 'Stop',
            _stop,
            enabled: switch (player.span) {
              final s? =>
                s.stage == Stage.hold &&
                    player.msIntoMove - s.startMs >= 500 &&
                    !_handed,
              null => false,
            },
          ),
      ],
    );
  }
}
