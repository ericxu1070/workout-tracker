import '../log/app_state.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import 'stretch_move.dart';
import 'stretch_moves.dart';
import 'stretch_routine.dart';

/// One change to custom routine `routine`, written as the lines Kotlin's
/// stretch commands write: none when the routine is unknown or unchanged.
sealed class StretchEdit {
  const StretchEdit();

  List<Event> events(AppState state, String routine);
}

final class RenameRoutine extends StretchEdit {
  const RenameRoutine(this.name);
  final String name;

  @override
  List<Event> events(AppState state, String routine) =>
      _edit(state, routine, (r) => _with(r, name: _label(name)));
}

final class SetHold extends StretchEdit {
  const SetHold(this.index, this.sec);
  final int index;
  final int sec;

  @override
  List<Event> events(AppState state, String routine) =>
      !StretchRoutines.holdInRange(sec)
      ? const []
      : _edit(
          state,
          routine,
          (r) => _with(
            r,
            moves: [
              for (final (i, m) in r.moves.indexed)
                i == index ? m.copyWith(holdSec: sec) : m,
            ],
          ),
        );
}

final class AddMove extends StretchEdit {
  const AddMove(this.move);
  final String move;

  @override
  List<Event> events(AppState state, String routine) {
    final m = StretchMoves.of(move);
    if (m == null) return const [];
    return _edit(state, routine, (r) => _with(r, moves: [...r.moves, m]));
  }
}

final class MoveMove extends StretchEdit {
  const MoveMove(this.from, this.to);
  final int from;
  final int to;

  @override
  List<Event> events(AppState state, String routine) =>
      _edit(state, routine, (r) => _with(r, moves: _moved(r.moves, from, to)));
}

final class RemoveMove extends StretchEdit {
  const RemoveMove(this.index);
  final int index;

  @override
  List<Event> events(AppState state, String routine) => _edit(
    state,
    routine,
    (r) => _with(
      r,
      moves: [
        for (final (i, m) in r.moves.indexed)
          if (i != index) m,
      ],
    ),
  );
}

final class DeleteRoutine extends StretchEdit {
  const DeleteRoutine();

  @override
  List<Event> events(AppState state, String routine) =>
      state.customStretches.containsKey(routine)
      ? [StretchRoutineRemove(routine: routine)]
      : const [];
}

/// A new custom routine named [name] with [moves], a built-in routine's when
/// duplicating one. Its id never reuses a built-in, custom or logged id.
List<Event> newStretchRoutine(
  AppState state,
  String name, [
  List<StretchMove> moves = const [],
]) {
  final n = _label(name);
  if (n.isEmpty) return const [];
  final taken = {
    ...StretchRoutines.ids,
    ...state.customStretches.keys,
    for (final s in state.stretches.values) s.routine,
  };
  return [
    StretchRoutine(_newId(n, taken.contains), n, '', '', [
      for (final m in moves)
        m.copyWith(
          holdSec: m.holdSec.clamp(
            StretchRoutines.holdSecMin,
            StretchRoutines.holdSecMax,
          ),
        ),
    ], custom: true).toDefine(),
  ];
}

/// Duplicate routine on a built-in: a custom copy named "My NAME".
List<Event> duplicateStretchRoutine(AppState state, StretchRoutine routine) =>
    newStretchRoutine(state, 'My ${routine.name}', routine.moves);

const _nameMax = 40;

String _label(String name) {
  final clean = trim(name).replaceAll(RegExp(r'[ \t\n\x0B\f\r]+'), ' ');
  return trim(clean.length <= _nameMax ? clean : clean.substring(0, _nameMax));
}

String _newId(String name, bool Function(String) taken) {
  final slug = lowercase(name)
      .replaceAll(RegExp('[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final base = slug.isEmpty ? 'routine' : slug;
  var n = 1;
  while (taken(n == 1 ? base : '${base}_$n')) {
    n++;
  }
  return n == 1 ? base : '${base}_$n';
}

List<T> _moved<T>(List<T> xs, int from, int to) {
  if (from < 0 || from >= xs.length || to < 0 || to >= xs.length) return xs;
  final out = [...xs];
  out.insert(to, out.removeAt(from));
  return out;
}

List<Event> _edit(
  AppState state,
  String id,
  StretchRoutine Function(StretchRoutine) edit,
) {
  final r = state.customStretches[id];
  if (r == null) return const [];
  final to = edit(r);
  return _same(to, r) || to.name.isEmpty ? const [] : [to.toDefine()];
}

StretchRoutine _with(
  StretchRoutine r, {
  String? name,
  List<StretchMove>? moves,
}) => StretchRoutine(
  r.id,
  name ?? r.name,
  r.description,
  r.frequency,
  moves ?? r.moves,
  note: r.note,
  custom: r.custom,
  goal: r.goal,
  pick: r.pick,
);

bool _same(StretchRoutine a, StretchRoutine b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.description == b.description &&
    a.frequency == b.frequency &&
    a.note == b.note &&
    a.custom == b.custom &&
    a.goal == b.goal &&
    a.pick == b.pick &&
    a.moves.length == b.moves.length &&
    [for (final (i, m) in a.moves.indexed) _sameMove(m, b.moves[i])]
        .every((x) => x);

bool _sameMove(StretchMove a, StretchMove b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.targetArea == b.targetArea &&
    a.holdSec == b.holdSec &&
    a.cue == b.cue &&
    a.isUnilateral == b.isUnilateral &&
    a.isDynamic == b.isDynamic &&
    _samePacing(a.pacing, b.pacing);

bool _samePacing(Pacing? a, Pacing? b) => a == null || b == null
    ? identical(a, b)
    : a.stretch.compareTo(b.stretch) == 0 &&
          a.hold.compareTo(b.hold) == 0 &&
          a.release.compareTo(b.release) == 0;
