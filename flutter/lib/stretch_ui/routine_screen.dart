import 'package:flutter/widgets.dart';

import '../stretch/stretch_move.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import '../stretch/stretch_writes.dart';
import '../ui/components.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'parts.dart';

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
                  names: [for (final m in moves) m.name],
                  keys: [
                    for (final (i, m) in moves.indexed)
                      '${m.id}#${moves.take(i).where((x) => x.id == m.id).length}',
                  ],
                  trailing: (i) => '${moves[i].holdSec} sec',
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
                  Expanded(
                    child: Txt('Delete routine', TextStyles.body, color: p.red),
                  ),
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
                  hold: '${m.holdSec} sec',
                  holdColor: r.custom ? p.accent : p.fg2,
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
                    Expanded(
                      child: Txt(
                        'Duplicate routine',
                        TextStyles.body,
                        color: p.accent,
                      ),
                    ),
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
                              hold: '${m.holdSec} sec',
                              holdColor: p.fg2,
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
                width: MediaQuery.textScalerOf(context).scale(56),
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
