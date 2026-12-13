import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../stretch/stretch_move.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'parts.dart';

/// One change to a custom routine, for the caller to write with the log's
/// stretch commands.
sealed class StretchEdit {
  const StretchEdit();
}

final class RenameRoutine extends StretchEdit {
  const RenameRoutine(this.name);
  final String name;
}

final class SetHold extends StretchEdit {
  const SetHold(this.index, this.sec);
  final int index;
  final int sec;
}

final class AddMove extends StretchEdit {
  const AddMove(this.move);
  final String move;
}

final class MoveMove extends StretchEdit {
  const MoveMove(this.from, this.to);
  final int from;
  final int to;
}

final class RemoveMove extends StretchEdit {
  const RemoveMove(this.index);
  final int index;
}

final class DeleteRoutine extends StretchEdit {
  const DeleteRoutine();
}

sealed class _Open {
  const _Open();
}

final class _Name extends _Open {
  const _Name(this.name);
  final String name;
}

final class _Hold extends _Open {
  const _Hold(this.index, this.sec);
  final int index;
  final int sec;
}

final class _Add extends _Open {
  const _Add();
}

final class _Delete extends _Open {
  const _Delete();
}

/// A routine's page: its moves, then Start. A custom routine is edited here:
/// a move's hold from its row, Add move, and in edit mode its name, order,
/// removals and deletion. A built-in routine offers Duplicate.
class StretchRoutineScreen extends StatefulWidget {
  const StretchRoutineScreen({
    super.key,
    required this.routine,
    required this.onBack,
    required this.onStart,
    required this.onDuplicate,
    required this.onEdit,
    this.editing = false,
  });

  final StretchRoutine routine;
  final VoidCallback onBack;
  final VoidCallback onStart;
  final VoidCallback onDuplicate;
  final ValueChanged<StretchEdit> onEdit;
  final bool editing;

  @override
  State<StretchRoutineScreen> createState() => _StretchRoutineScreenState();
}

class _StretchRoutineScreenState extends State<StretchRoutineScreen> {
  late bool _editing = widget.editing;
  StretchMove? _preview;
  _Open? _open;
  _Open? _shown;

  void _show(_Open? o) => setState(() {
    _open = o;
    if (o != null) _shown = o;
  });

  void _edit(StretchEdit e) {
    _show(null);
    widget.onEdit(e);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final r = widget.routine;
    final moves = r.moves;
    final page = PageFrame(
      bottom: _editing
          ? null
          : BottomBar(
              children: [
                PillButton(
                  'Start routine',
                  widget.onStart,
                  primary: true,
                  enabled: moves.isNotEmpty,
                ),
              ],
            ),
      children: [
        NavRow(
          onBack: widget.onBack,
          trailing: r.custom
              ? Pressable(
                  onTap: () => setState(() => _editing = !_editing),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt(
                      _editing ? 'Done' : 'Edit',
                      _editing ? TextStyles.headline : TextStyles.body,
                      color: p.accent,
                    ),
                  ),
                )
              : null,
        ),
        Txt(r.name, TextStyles.largeTitle),
        const SizedBox(height: Space.xs),
        Txt(routineMeta(r), TextStyles.subhead, color: p.fg2),
        if (!r.custom) ...[const SizedBox(height: Space.lg), _About(r)],
        const SizedBox(height: Space.xxl),
        if (_editing) ...[
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: () => _show(_Name(r.name)),
                children: [
                  Txt('Name', TextStyles.body),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    child: Txt(
                      r.name,
                      TextStyles.body,
                      color: p.fg2,
                      align: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (moves.isNotEmpty) ...[
            const SizedBox(height: Space.xxl),
            Group(
              children: [
                EditRows(
                  moves,
                  onMove: (f, t) => widget.onEdit(MoveMove(f, t)),
                  onRemove: (i) => widget.onEdit(RemoveMove(i)),
                ),
              ],
            ),
          ],
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: () => _show(const _Delete()),
                children: [
                  Txt('Delete routine', TextStyles.body, color: p.red),
                ],
              ),
            ],
          ),
        ] else ...[
          Group(
            children: [
              for (final (i, m) in moves.indexed)
                MoveRow(
                  m,
                  m.targetArea.displayName,
                  first: i == 0,
                  onTap: () => r.custom
                      ? _show(_Hold(i, m.holdSec))
                      : setState(() => _preview = m),
                  trailing: Padding(
                    padding: const EdgeInsets.only(left: Space.sm),
                    child: Txt(
                      '${m.holdSec} sec',
                      TextStyles.tabularOf(TextStyles.body),
                      color: r.custom ? p.accent : p.fg2,
                    ),
                  ),
                ),
              if (r.custom)
                AddRow(
                  'Add move',
                  () => _show(const _Add()),
                  first: moves.isEmpty,
                ),
            ],
          ),
          if (!r.custom) ...[
            const SizedBox(height: Space.xxl),
            Group(
              children: [
                GroupRow(
                  first: true,
                  onTap: widget.onDuplicate,
                  children: [
                    Txt('Duplicate routine', TextStyles.body, color: p.accent),
                  ],
                ),
              ],
            ),
          ],
        ],
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: page),
        if (_preview case final m?)
          Positioned.fill(
            child: MovePreview(m, () => setState(() => _preview = null)),
          ),
        Positioned.fill(
          child: Sheet(
            visible: _open != null,
            onDismiss: () => _show(null),
            children: switch (_shown) {
              null => const [],
              _Name(:final name) => [
                const SheetTitle('Rename routine'),
                NameField(
                  name,
                  (v) => _show(_Name(v)),
                  placeholder: 'Name, e.g. Morning',
                ),
                PillButton(
                  'Save name',
                  () => _edit(RenameRoutine(name)),
                  primary: true,
                  enabled: name.trim().isNotEmpty,
                  writes: true,
                ),
              ],
              _Hold(:final index, :final sec) when index < moves.length => [
                SheetTitle(moves[index].name),
                FigureSlot(
                  moves[index],
                  height: 180,
                  fill: p.bg,
                  radius: Radii.md,
                  named: true,
                ),
                Stepper(
                  '$sec',
                  () => _show(
                    _Hold(
                      index,
                      (sec - StretchRoutines.holdStep).clamp(
                        StretchRoutines.holdSecMin,
                        StretchRoutines.holdSecMax,
                      ),
                    ),
                  ),
                  () => _show(
                    _Hold(
                      index,
                      (sec + StretchRoutines.holdStep).clamp(
                        StretchRoutines.holdSecMin,
                        StretchRoutines.holdSecMax,
                      ),
                    ),
                  ),
                  unit: 'sec',
                  repeat: true,
                  label: 'hold time',
                ),
                PillButton(
                  'Save hold',
                  () => _edit(SetHold(index, sec)),
                  primary: true,
                  writes: true,
                ),
              ],
              _Hold() => const [],
              _Add() => [
                const SheetTitle('Add move'),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 440),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    child: SingleChildScrollView(
                      child: Group(
                        children: [
                          for (final (i, m) in StretchMoves.all.indexed)
                            MoveRow(
                              m,
                              m.targetArea.displayName,
                              first: i == 0,
                              onTap: () => _edit(AddMove(m.id)),
                              trailing: Padding(
                                padding: const EdgeInsets.only(left: Space.sm),
                                child: Txt(
                                  '${m.holdSec} sec',
                                  TextStyles.tabularOf(TextStyles.body),
                                  color: p.fg2,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                PillButton('Cancel', () => _show(null), onSurface: true),
              ],
              _Delete() => [
                SheetTitle('Delete ${r.name}?'),
                CancelOr(
                  'Delete routine',
                  () => _show(null),
                  () => _edit(const DeleteRoutine()),
                  destructive: true,
                ),
              ],
            },
          ),
        ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About(this.routine);

  final StretchRoutine routine;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.sm,
      children: [
        Txt(routine.description, TextStyles.subhead),
        for (final (label, text) in [
          ('Goal', routine.goal),
          ('When', routine.pick),
        ])
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 56,
                child: Txt(
                  label,
                  TextStyles.weighted(TextStyles.subhead, 600),
                  color: p.fg2,
                ),
              ),
              Expanded(child: Txt(text, TextStyles.subhead)),
            ],
          ),
      ],
    );
  }
}

/// A routine's moves in edit mode: each row has a red remove button, the
/// move's name and hold, and a grip to drag it to a new place. Remove asks
/// once more with a red Delete in place of the grip; a screen reader moves a
/// row with the grip's Move up and Move down.
class EditRows extends StatefulWidget {
  const EditRows(
    this.moves, {
    super.key,
    required this.onMove,
    required this.onRemove,
  });

  final List<StretchMove> moves;
  final void Function(int from, int to) onMove;
  final ValueChanged<int> onRemove;

  @override
  State<EditRows> createState() => _EditRowsState();
}

class _EditRowsState extends State<EditRows> {
  var _from = -1;
  var _dy = 0.0;
  var _rowPx = 1.0;
  String? _armed;

  int get _to => _from < 0
      ? -1
      : (_from + (_dy / _rowPx).round()).clamp(0, widget.moves.length - 1);

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final moves = widget.moves;
    final count = moves.length;
    final keys = [
      for (final (i, m) in moves.indexed)
        '${m.id}#${moves.take(i).where((x) => x.id == m.id).length}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, m) in moves.indexed)
          Builder(
            key: ValueKey(keys[i]),
            builder: (context) {
              final to = _to;
              final shift = _from < 0
                  ? 0.0
                  : i == _from
                  ? _dy
                  : i > _from && i <= to
                  ? -_rowPx
                  : i >= to && i < _from
                  ? _rowPx
                  : 0.0;
              final armed = _armed == keys[i];
              return Transform.translate(
                offset: Offset(0, shift),
                child: ColoredBox(
                  color: i == _from ? p.elevated : Shades.clear,
                  child: GroupRow(
                    first: i == 0,
                    children: [
                      Pressable(
                        onTap: () =>
                            setState(() => _armed = armed ? null : keys[i]),
                        shape: const CircleBorder(),
                        label: 'Remove ${m.name}',
                        scale: Motion.smallPressScale,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: p.red,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: GlyphIcon(
                              Glyph.minus,
                              color: p.onRed,
                              size: Sizes.chevron,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(child: Txt(m.name, TextStyles.body)),
                      Padding(
                        padding: const EdgeInsets.only(left: Space.sm),
                        child: Txt(
                          '${m.holdSec} sec',
                          TextStyles.tabularOf(TextStyles.body),
                          color: p.fg2,
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      if (armed)
                        Pressable(
                          onTap: () {
                            setState(() => _armed = null);
                            widget.onRemove(i);
                          },
                          shape: const StadiumBorder(),
                          fill: p.red,
                          label: 'Delete ${m.name}',
                          writes: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.lg,
                              vertical: Space.sm,
                            ),
                            child: Txt(
                              'Delete',
                              TextStyles.weighted(TextStyles.subhead, 600),
                              color: p.onRed,
                            ),
                          ),
                        )
                      else
                        Semantics(
                          label: 'Reorder ${m.name}',
                          customSemanticsActions: {
                            if (i > 0)
                              const CustomSemanticsAction(
                                label: 'Move up',
                              ): () =>
                                  widget.onMove(i, i - 1),
                            if (i < count - 1)
                              const CustomSemanticsAction(
                                label: 'Move down',
                              ): () =>
                                  widget.onMove(i, i + 1),
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => setState(() {
                              _rowPx = context.size?.height ?? 1;
                              _from = i;
                              _dy = 0;
                              _armed = null;
                            }),
                            onVerticalDragUpdate: (d) =>
                                setState(() => _dy += d.delta.dy),
                            onVerticalDragEnd: (_) {
                              final f = _from;
                              final t = _to;
                              setState(() {
                                _from = -1;
                                _dy = 0;
                              });
                              if (t != f) widget.onMove(f, t);
                            },
                            onVerticalDragCancel: () => setState(() {
                              _from = -1;
                              _dy = 0;
                            }),
                            child: SizedBox.square(
                              dimension: Sizes.tapTarget,
                              child: Center(
                                child: GlyphIcon(
                                  Glyph.grip,
                                  color: p.fg3,
                                  size: Sizes.buttonGlyph,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
