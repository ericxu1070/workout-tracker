import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../ui/components.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import '../workout/pickers.dart' show quickLogged;

/// What a delete asks before it runs: its question and its button.
(String, String) deleteQuestion(AppState state, Deletion target) =>
    switch (target) {
      WorkoutDeletion() => ('Delete this workout?', 'Delete workout'),
      ExerciseDeletion(:final exercise) => (
        'Delete ${state.name(exercise)} from this workout?',
        'Delete exercise',
      ),
      CardioDeletion() => ('Delete this session?', 'Delete session'),
      WeighInDeletion() => ('Delete this weigh-in?', 'Delete weigh-in'),
    };

/// A screen's deletes: the question sheet, the write, and for a cardio
/// session or a weigh-in the 8 s "Deleted ..." bar whose Undo puts it back.
mixin Deletes<T extends StatefulWidget> on PendingUndo<T> {
  AppState get deleteState;
  Apply get deleteApply;

  Deletion? deleting;
  Deletion? _lastDeleting;
  bool _undoable = true;
  bool _afterCircle = false;

  /// Asks to delete [target]; [afterCircle] is [CancelOr]'s, for a question
  /// that opens under the round button just tapped.
  void askDelete(
    Deletion target, {
    bool undoable = true,
    bool afterCircle = false,
  }) => setState(() {
    deleting = target;
    _lastDeleting = target;
    _undoable = undoable;
    _afterCircle = afterCircle;
  });

  /// Called after a delete is written, before its sheet closes.
  void deleted(Deletion target) {}

  void _confirm() {
    final t = deleting;
    if (t == null) return;
    final s = deleteState;
    final undo = !_undoable
        ? null
        : switch (t) {
            CardioDeletion(:final id) => switch (s.cardio[id]) {
              null => null,
              final run => (
                'Deleted session',
                (AppState now) => Commands.restoreCardio(now, run),
              ),
            },
            WeighInDeletion(:final id) => switch (s.bodyWeights[id]) {
              null => null,
              final before => (
                'Deleted weigh-in',
                (AppState now) => Commands.undoBodyWeight(now, id, before),
              ),
            },
            _ => null,
          };
    deleteApply(Commands.delete(s, t));
    deleted(t);
    setState(() => deleting = null);
    if (undo != null) showUndo(undo);
  }

  void showUndo(
    (String, List<Event> Function(AppState)) undo, {
    VoidCallback? again,
  }) =>
      offerUndo(undo.$1, () => deleteApply(undo.$2(deleteState)), again: again);

  /// Writes [log]'s quick log and says it with Undo, which clears that one,
  /// and Again, which writes another like it.
  Future<void> quickLog(
    List<Event> Function(AppState) log, {
    bool again = false,
  }) async {
    final before = deleteState;
    final written = await deleteApply(log(before));
    if (!mounted) return;
    if (quickLogged(before, written) case (final said, final undo)?) {
      showUndo((
        again ? said.replaceFirst('Saved ', 'Saved again: ') : said,
        undo,
      ), again: () => quickLog(log, again: true));
    }
  }

  /// The question sheet and, unless the screen lays [undoBar] itself, the
  /// undo bar, to lay over the screen; the bar stands above the screen's
  /// bottom inset.
  List<Widget> deleteLayers(BuildContext context, {bool undo = true}) {
    final shown = deleting ?? _lastDeleting;
    final q = shown == null ? null : deleteQuestion(deleteState, shown);
    return [
      if (undo)
        Positioned(
          left: 0,
          right: 0,
          bottom: Space.sm + MediaQuery.paddingOf(context).bottom,
          child: undoBar(),
        ),
      Positioned.fill(
        child: Sheet(
          visible: deleting != null,
          onDismiss: () => setState(() => deleting = null),
          children: [
            if (q != null) ...[
              SheetTitle(q.$1),
              CancelOr(
                q.$2,
                () => setState(() => deleting = null),
                _confirm,
                destructive: true,
                afterCircle: _afterCircle,
              ),
            ],
          ],
        ),
      ),
    ];
  }
}
