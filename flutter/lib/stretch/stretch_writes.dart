import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import 'stretch_routine.dart';

/// One change to custom routine `routine`, written by the log's stretch
/// commands: no lines when the routine is unknown or unchanged.
sealed class StretchEdit {
  const StretchEdit();

  List<Event> events(AppState state, String routine);
}

final class RenameRoutine extends StretchEdit {
  const RenameRoutine(this.name);
  final String name;

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.renameStretchRoutine(state, routine, name);
}

final class SetHold extends StretchEdit {
  const SetHold(this.index, this.sec);
  final int index;
  final int sec;

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.setStretchHold(state, routine, index, sec);
}

final class AddMove extends StretchEdit {
  const AddMove(this.move);
  final String move;

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.addStretchMove(state, routine, move);
}

final class MoveMove extends StretchEdit {
  const MoveMove(this.from, this.to);
  final int from;
  final int to;

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.moveStretchMove(state, routine, from, to);
}

final class RemoveMove extends StretchEdit {
  const RemoveMove(this.index);
  final int index;

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.removeStretchMove(state, routine, index);
}

final class DeleteRoutine extends StretchEdit {
  const DeleteRoutine();

  @override
  List<Event> events(AppState state, String routine) =>
      Commands.deleteStretchRoutine(state, routine);
}

/// Duplicate routine on a built-in: a custom copy named "My NAME".
List<Event> duplicateStretchRoutine(AppState state, StretchRoutine routine) =>
    Commands.newStretchRoutine(state, 'My ${routine.name}', routine.moves);
