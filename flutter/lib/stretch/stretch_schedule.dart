import 'dart:math';

import '../log/kotlin.dart';
import 'stretch_move.dart';

/// A dynamic rep's parts: ease into the stretch, hold at the far end, ease
/// back out.
enum Phase {
  stretch('Stretch'),
  hold('Hold'),
  release('Release');

  const Phase(this.label);

  final String label;
}

extension PacingPhases on Pacing {
  /// The phases a rep runs through, in order, with their seconds; a phase of
  /// no time is left out.
  List<(Phase, double)> get phases => [
    for (final p in [
      (Phase.stretch, stretch),
      (Phase.hold, hold),
      (Phase.release, release),
    ])
      if (p.$2 > 0) p,
  ];
}

/// Each move's rep when played as reps, as the Kotlin app's motions time
/// them: the catalog's own pacing, else its motion's, else
/// [Pacing.dynamicPacing] for a still stretch. Proven against
/// `oracle/cases/stretch_pacing.json`.
Pacing motionPacing(StretchMove move) =>
    move.pacing ?? _motionPacing[move.id] ?? Pacing.dynamicPacing;

const _motionPacing = {
  'spine_sun_salutation_a': Pacing(60.0, 0.0, 0.0),
  'upper_back_foam_roll': Pacing(1.8, 0.2, 2.0),
  'shoulders_foam_roll_rear': Pacing(1.8, 0.2, 2.0),
  'shoulders_band_dislocates': Pacing(1.6, 0.3, 2.1),
  'hips_foam_roll_it_band': Pacing(1.8, 0.2, 2.0),
  'hips_foam_roll_adductors': Pacing(1.8, 0.2, 2.0),
  'hips_glute_ball': Pacing(1.8, 0.2, 2.0),
  'spine_iron_cross': Pacing(6.0, 0.0, 0.0),
  'hamstrings_rollover_v_sit': Pacing(1.8, 0.6, 2.2),
  'hips_rocking_frog': Pacing(2.0, 0.6, 2.4),
  'hips_fire_hydrant_circles': Pacing(2.5, 0.25, 2.75),
  'hips_mountain_climber': Pacing(6.0, 0.0, 0.0),
  'hips_cossack_squat': Pacing(6.0, 0.0, 0.0),
};

enum Stage { ready, hold, switchSides }

typedef Span = ({Stage stage, int side, int startMs, int lengthMs});

extension SpanEnd on Span {
  int get endMs => startMs + lengthMs;
}

typedef RepPosition = ({
  int rep,
  int reps,
  Phase phase,
  double phaseFraction,
  double repFraction,
});

/// A cue [atMs] into a move: words to speak when sound is on, or a tone when
/// null. Every cue taps a haptic.
typedef Cue = ({int atMs, String? words});

/// One move's timeline: get ready, hold (the first side of a one-sided move),
/// then switch and hold the second side. A dynamic move ([pacing] not null)
/// fills each hold with whole reps, so the last rep ends as the hold does.
final class MoveSchedule {
  MoveSchedule(this.move, this.pacing) : spans = _spans(move) {
    cues = _cues();
  }

  static const readyMs = 8000;
  static const switchMs = 3000;

  final StretchMove move;
  final Pacing? pacing;
  final List<Span> spans;
  late final List<Cue> cues;

  static List<Span> _spans(StretchMove move) {
    final out = <Span>[
      (stage: Stage.ready, side: 0, startMs: 0, lengthMs: readyMs),
      (
        stage: Stage.hold,
        side: 0,
        startMs: readyMs,
        lengthMs: move.firstSideSec * 1000,
      ),
    ];
    if (move.secondSideSec > 0) {
      out.add((
        stage: Stage.switchSides,
        side: 1,
        startMs: out.last.endMs,
        lengthMs: switchMs,
      ));
      out.add((
        stage: Stage.hold,
        side: 1,
        startMs: out.last.endMs,
        lengthMs: move.secondSideSec * 1000,
      ));
    }
    return out;
  }

  int get totalMs => spans.last.endMs;

  Span spanAt(int ms) =>
      spans.firstWhere((s) => ms < s.endMs, orElse: () => spans.last);

  /// How many reps a hold of [lengthMs] fits, at least one; 0 for a still
  /// hold.
  int reps(int lengthMs) => switch (pacing) {
    null => 0,
    final p => max(roundToInt(lengthMs / 1000.0 / p.period), 1),
  };

  RepPosition? repAt(int ms) {
    final p = pacing;
    if (p == null) return null;
    final span = spanAt(ms);
    if (span.stage != Stage.hold) return null;
    final reps = this.reps(span.lengthMs);
    final repMs = span.lengthMs / reps;
    final into = (ms - span.startMs).clamp(0, span.lengthMs - 1).toDouble();
    final rep = min((into / repMs).toInt(), reps - 1);
    var t = (into - rep * repMs) / repMs * p.period;
    final repFraction = toFloat(t / p.period);
    final phases = p.phases;
    for (final (phase, sec) in phases) {
      if (t < sec) {
        return (
          rep: rep,
          reps: reps,
          phase: phase,
          phaseFraction: toFloat(t / sec),
          repFraction: repFraction,
        );
      }
      t -= sec;
    }
    return (
      rep: rep,
      reps: reps,
      phase: phases.last.$1,
      phaseFraction: 1.0,
      repFraction: repFraction,
    );
  }

  List<Cue> _cues() {
    final out = <Cue>[(atMs: 0, words: move.name)];
    for (final span in spans) {
      switch (span.stage) {
        case Stage.ready:
          break;
        case Stage.switchSides:
          out.add((atMs: span.startMs, words: 'Switch'));
        case Stage.hold:
          out.add((atMs: span.startMs, words: 'Start'));
          final count = [
            for (final n in [3, 2, 1])
              if (span.endMs - n * 1000 >= span.startMs + 1000)
                (n, span.endMs - n * 1000),
          ];
          final quiet = count.isEmpty ? span.endMs : count.first.$2 - 500;
          if (pacing case final p?) {
            final reps = this.reps(span.lengthMs);
            final repMs = span.lengthMs / reps;
            for (var r = 0; r < reps; r++) {
              var at = 0.0;
              for (final (_, sec) in p.phases) {
                final ms = roundToInt(
                  span.startMs + r * repMs + at / p.period * repMs,
                );
                if (ms > span.startMs && ms < quiet) {
                  out.add((atMs: ms, words: null));
                }
                at += sec;
              }
            }
          }
          for (final (n, at) in count) {
            out.add((atMs: at, words: '$n'));
          }
      }
    }
    return sortedWith(out, (a, b) => a.atMs.compareTo(b.atMs));
  }
}
