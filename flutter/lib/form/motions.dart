import 'dart:async';

import '../stretch/stretch_move.dart';
import '../stretch/stretch_schedule.dart';
import 'accessories.dart';
import 'bodyweight.dart';
import 'figure.dart';
import 'gym.dart';
import 'holds.dart';
import 'lifts.dart';
import 'motion.dart';
import 'one_sided.dart';
import 'rig.dart';
import 'stretches.dart';

typedef Make = Motion Function();

final Map<String, Make> _defs = {
  ...lifts,
  ...accessories,
  ...gym,
  ...bodyweight,
  ...holds,
  ...oneSided,
  ...stretches,
};

Motion _generic() =>
    Motion(const Tempo(1.4, 0.6, 1.4, 0.8), balance: true, (p, d) {
      p.pelvis(const V(0.0, stand, 0.0), pitch: 4.0);
      p.spine(waist: -8.0, chest: 5.0);
      for (final s in sides) {
        p.arm(s, raise: 10 + 70 * d, plane: 90.0, elbow: 10.0);
      }
      p.feet();
    });

String _fold(String id) => id
    .toLowerCase()
    .split(RegExp('[^a-z0-9]+'))
    .map((w) => w.endsWith('s') ? w.substring(0, w.length - 1) : w)
    .join();

abstract final class Motions {
  static final _made = <(String, String), Motion>{};
  static final _folded = {for (final id in _defs.keys) _fold(id): id};

  /// True when [id] has its own motion rather than the generic one.
  static bool known(String id) => _defs.containsKey(id);

  /// The id of [id]'s own motion, or of the known exercise a custom id
  /// spells differently; null when there is none.
  static String? resolve(String id) =>
      _defs.containsKey(id) ? id : _folded[_fold(id)];

  /// The motion for an exercise or stretch id, one per body; an unknown id
  /// gets a generic arm raise. It solves on first use.
  static Motion of(String id) =>
      _made.putIfAbsent((id, Figure.shape), () => (_defs[id] ?? _generic)());

  /// [id]'s motion on [Figure.shape]'s body once it is solved, else null.
  static Motion? ready(String id) => switch (_made[(id, Figure.shape)]) {
    final m? when m.solved => m,
    _ => null,
  };

  /// Whether a figure waits for [solved]; false has it solve its move on
  /// its own thread in its first frame, for tests that draw it there.
  static var apart = true;

  static final _asked = <(String, String), Completer<Motion>>{};
  static final _queue = <(String, String)>[];
  static var _busy = false;

  /// [id]'s motion on [Figure.shape]'s body, which must be loaded, solved
  /// in a background isolate: one at a time, the latest asked first. The
  /// queue runs in the root zone, since every caller of a motion shares it.
  static Future<Motion> solved(String id) {
    if (ready(id) case final m?) return Future.value(m);
    final key = (id, Figure.shape);
    _queue
      ..remove(key)
      ..add(key);
    final asked = _asked.putIfAbsent(key, () => Zone.root.run(Completer.new));
    Zone.root.run(_next);
    return asked.future;
  }

  static void _next() {
    if (_busy || _queue.isEmpty) return;
    _busy = true;
    final key = _queue.removeLast();
    final (id, body) = key;
    Future.sync(
          () => Figure.wearing(body, () => Figure.apart(() => of(id)..solve())),
        )
        .then((m) {
          _made[key] = m;
          _asked.remove(key)?.complete(m);
        })
        .catchError((Object e, StackTrace s) {
          _asked.remove(key)?.completeError(e, s);
        })
        .whenComplete(() {
          _busy = false;
          _next();
        });
  }

  /// A dynamic stretch's rep: the catalog's own pacing, else its motion's:
  /// easing out is the stretch, the pause the hold, and easing back with the
  /// rest the release. A flow is one phase; a still stretch takes
  /// [Pacing.dynamicPacing].
  static Pacing pacing(StretchMove move) {
    final own = move.pacing;
    if (own != null) return own;
    final t = of(move.id).tempo;
    if (identical(t, holdTempo)) return Pacing.dynamicPacing;
    if (t.flows) return Pacing(t.period, 0.0, 0.0);
    return Pacing(t.out, t.pause, t.back + t.rest);
  }

  /// Seconds into [move]'s motion at [at] in its reps, phase by phase.
  static double motionSec(StretchMove move, RepPosition at) {
    final t = of(move.id).tempo;
    final parts = t.flows
        ? [t.period, 0.0, 0.0]
        : [t.out, t.pause, t.back + t.rest];
    return at.rep * t.period +
        parts.take(at.phase.index).fold(0.0, (a, b) => a + b) +
        at.phaseFraction * parts[at.phase.index];
  }
}
