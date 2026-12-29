import 'package:flutter/widgets.dart';

import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/plan_file.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../workout/format.dart';
import '../workout/pickers.dart';
import '../workout/upcoming.dart' show WorkoutLength;
import 'rows.dart';
import 'settings_nav.dart';

/// A preset's exercises per day. Edit shows the red remove and Delete, as
/// in a split's edit mode; presets keep their order.
class DaysScreen extends StatefulWidget {
  const DaysScreen({super.key, required this.nav, this.editing = false});

  final SettingsNav nav;
  final bool editing;

  @override
  State<DaysScreen> createState() => _DaysScreenState();
}

class _DaysScreenState extends State<DaysScreen> {
  late bool _editing = widget.editing;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final model = widget.nav.model;
    final state = model.state;
    final program = state.program;
    return SheetHost(
      builder: (context, show) => PageFrame(
        children: [
          NavRow(
            onBack: () => Navigator.of(context).maybePop(),
            trailing: EditButton(
              _editing,
              () => setState(() => _editing = !_editing),
            ),
          ),
          PageTitle(program.name, header: true),
          for (final day in program.days)
            ...() {
              final fixed = {
                for (final s in state.slots(program, day))
                  if (s.fixed) s.ex: s,
              }.values;
              final ids = Commands.dayList(state, program, day);
              final exercises = [
                for (final id in ids)
                  state.exercise(
                    Slot(id, program.gzclp ? Tier.t3 : Tier.cycle),
                  ),
              ];
              return [
                GroupHeader(
                  day.title +
                      fixed
                          .map(
                            (s) =>
                                ', ${state.name(s.ex)}'
                                '${s.plan == null ? ' ${s.tier.label}' : ''}',
                          )
                          .join(),
                ),
                if (_editing)
                  if (ids.isEmpty)
                    const SizedBox.shrink()
                  else
                    Group(
                      children: [
                        EditRows(
                          names: [for (final e in exercises) e.name],
                          keys: ids,
                          trailing: (i) => switch (exercises[i].weight) {
                            final w? => targetText(w),
                            null => null,
                          },
                          onRemove: (i) => model.apply(
                            Commands.removeExercise(
                              model.state,
                              model.state.program,
                              day,
                              ids[i],
                            ),
                          ),
                        ),
                      ],
                    )
                else
                  Group(
                    children: [
                      for (final (i, ex) in exercises.indexed)
                        GroupRow(
                          first: i == 0,
                          children: [
                            Expanded(
                              child: BesideOrUnder(
                                lead: Txt(ex.name, TextStyles.body),
                                trail: Txt(
                                  ex.weight == null
                                      ? 'No weight yet'
                                      : targetText(ex.weight!),
                                  TextStyles.tabularOf(TextStyles.body),
                                  color: p.fg2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      AddRow(
                        'Add exercise',
                        () => show(
                          (_) => _AddSheet(
                            title: 'Add to ${day.title}',
                            nav: widget.nav,
                            exclude: ids.toSet(),
                            close: () => show(null),
                            events: (state, name) => Commands.addExercise(
                              state,
                              state.program,
                              day,
                              name,
                            ),
                          ),
                        ),
                        first: ids.isEmpty,
                      ),
                    ],
                  ),
                if (!_editing)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: Space.lg,
                      top: Space.sm,
                    ),
                    child: WorkoutLength(state, program, day),
                  ),
              ];
            }(),
        ],
      ),
    );
  }
}

/// A split's page: its name, Set all, and its days, each opening its own
/// page.
class SplitScreen extends StatefulWidget {
  const SplitScreen({
    super.key,
    required this.nav,
    required this.split,
    this.editing = false,
  });

  final SettingsNav nav;
  final Program split;
  final bool editing;

  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  late bool _editing = widget.editing;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final nav = widget.nav;
    final model = nav.model;
    final split = widget.split;
    final state = model.state;
    return SheetHost(
      builder: (context, show) => PageFrame(
        children: [
          NavRow(
            onBack: () => Navigator.of(context).maybePop(),
            trailing: EditButton(
              _editing,
              () => setState(() => _editing = !_editing),
            ),
          ),
          PageTitle(split.name, header: true),
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              PageRow(
                'Edit with the guide',
                () => nav.editProgram(context, split.id),
                first: true,
                glyph: Glyph.sliders,
              ),
            ],
          ),
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: () => show(
                  (_) => _NameSheet(
                    nav: nav,
                    title: 'Rename program',
                    action: 'Save name',
                    placeholder: 'Name, e.g. My PPL',
                    initial: split.name,
                    close: () => show(null),
                    events: (s, name) =>
                        Commands.renameSplit(s, split.id, name),
                  ),
                ),
                children: [
                  Expanded(
                    child: BesideOrUnder(
                      lead: Txt('Name', TextStyles.body),
                      trail: Txt(
                        split.name,
                        TextStyles.body,
                        color: p.fg2,
                        align: TextAlign.end,
                      ),
                    ),
                  ),
                ],
              ),
              GroupRow(
                first: false,
                onTap: () => show(
                  (_) => _WaveSheet(
                    nav: nav,
                    title: 'Every exercise',
                    initial:
                        split.days.expand((d) => d.slots).firstOrNull?.wave ??
                        Wave.defaultWave,
                    hold: false,
                    all: true,
                    close: () => show(null),
                    events: (s, wave) => Commands.setAll(s, split.id, wave),
                  ),
                ),
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => BesideOrUnder(
                        lead: Txt(
                          'Every exercise',
                          fitWords(
                            context,
                            'Every exercise',
                            TextStyles.body,
                            box.maxWidth,
                          ),
                        ),
                        trail: Txt('Set all', TextStyles.body, color: p.accent),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const GroupHeader('Days'),
          Group(
            children: [
              if (_editing)
                EditRows(
                  names: [for (final d in split.days) d.title],
                  keys: [for (final d in split.days) d.id],
                  removable: split.days.length > 1,
                  onMove: (f, t) => _move(
                    nav,
                    show,
                    (s) => Commands.moveDay(s, split.id, f, t),
                  ),
                  onRemove: (i) => model.apply(
                    Commands.removeDay(model.state, split.id, split.days[i].id),
                  ),
                )
              else ...[
                for (final (i, d) in split.days.indexed)
                  GroupRow(
                    first: i == 0,
                    onTap: () => nav.splitDay(context, split.id, d.id),
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(d.title, TextStyles.body),
                            Txt(
                              d.slots.isEmpty
                                  ? 'No exercises'
                                  : d.slots
                                        .map((s) => state.name(s.ex))
                                        .join(', '),
                              TextStyles.footnote,
                              color: p.fg2,
                            ),
                          ],
                        ),
                      ),
                      GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ],
                  ),
                AddRow(
                  'Add day',
                  () => show(
                    (_) => _NameSheet(
                      nav: nav,
                      title: 'Add day',
                      action: 'Add day',
                      placeholder: 'Name, e.g. Push A',
                      initial: '',
                      close: () => show(null),
                      events: (s, name) => Commands.addDay(s, split.id, name),
                    ),
                  ),
                  first: false,
                ),
              ],
            ],
          ),
          if (_editing) ...[
            const SizedBox(height: Space.xxl),
            Group(
              children: [
                ActionRow(
                  'Delete program',
                  () => show(
                    (_) => _DeleteSheet(
                      nav: nav,
                      title: 'Delete ${split.name}?',
                      body: state.programId == split.id && split.from != null
                          ? '${Programs.of(split.from!).name} takes over.'
                          : null,
                      action: 'Delete program',
                      close: () => show(null),
                      events: (s) => Commands.deleteSplit(s, split.id),
                    ),
                  ),
                  first: true,
                  danger: true,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One day of a split: its exercises with their sets × week reps, each
/// opening the sets and reps sheet.
class SplitDayScreen extends StatefulWidget {
  const SplitDayScreen({
    super.key,
    required this.nav,
    required this.split,
    required this.day,
    this.editing = false,
  });

  final SettingsNav nav;
  final Program split;
  final ProgramDay day;
  final bool editing;

  @override
  State<SplitDayScreen> createState() => _SplitDayScreenState();
}

class _SplitDayScreenState extends State<SplitDayScreen> {
  late bool _editing = widget.editing;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final nav = widget.nav;
    final model = nav.model;
    final state = model.state;
    final plates = model.prefs.plates;
    final SplitDayScreen(:split, :day) = widget;
    return SheetHost(
      builder: (context, show) => PageFrame(
        children: [
          NavRow(
            onBack: () => Navigator.of(context).maybePop(),
            trailing: EditButton(
              _editing,
              () => setState(() => _editing = !_editing),
            ),
          ),
          PageTitle(day.title, header: true),
          const SizedBox(height: Space.xs),
          WorkoutLength(state, split, day),
          const SizedBox(height: Space.xxl),
          if (_editing) ...[
            if (day.slots.isNotEmpty) ...[
              Group(
                children: [
                  EditRows(
                    names: [for (final s in day.slots) state.name(s.ex)],
                    keys: [for (final s in day.slots) s.ex],
                    trailing: (i) => day.slots[i].wave?.display,
                    onMove: (f, t) => _move(
                      nav,
                      show,
                      (s) =>
                          Commands.moveSplitExercise(s, split.id, day.id, f, t),
                    ),
                    onRemove: (i) => model.apply(
                      Commands.removeSplitExercise(
                        model.state,
                        split.id,
                        day.id,
                        day.slots[i].ex,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xxl),
            ],
            Group(
              children: [
                ActionRow(
                  'Rename day',
                  () => show(
                    (_) => _NameSheet(
                      nav: nav,
                      title: 'Rename day',
                      action: 'Save name',
                      placeholder: 'Name, e.g. Push A',
                      initial: day.title,
                      close: () => show(null),
                      events: (s, name) =>
                          Commands.renameDay(s, split.id, day.id, name),
                    ),
                  ),
                  first: true,
                ),
                if (split.days.length > 1)
                  ActionRow(
                    'Delete day',
                    () => show(
                      (_) => _DeleteSheet(
                        nav: nav,
                        title: 'Delete ${day.title}?',
                        action: 'Delete day',
                        close: () => show(null),
                        events: (s) => Commands.removeDay(s, split.id, day.id),
                      ),
                    ),
                    first: false,
                    danger: true,
                  ),
              ],
            ),
          ] else
            Group(
              children: [
                for (final (i, slot) in day.slots.indexed)
                  () {
                    final ex = state.exercise(slot);
                    final wave = slot.wave ?? Wave.defaultWave;
                    final hold = state.builtins.hold(slot.ex);
                    final weight = plates.prescribe(ex).weight;
                    return GroupRow(
                      first: i == 0,
                      onTap: () => show(
                        (_) => _WaveSheet(
                          nav: nav,
                          title: ex.name,
                          initial: wave,
                          hold: hold,
                          all: false,
                          close: () => show(null),
                          events: (s, w) =>
                              Commands.setWave(s, split.id, day.id, slot.ex, w),
                        ),
                      ),
                      children: [
                        Expanded(
                          child: BesideOrUnder(
                            lead: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Txt(ex.name, TextStyles.body),
                                Txt(
                                  weight == null
                                      ? 'No weight yet'
                                      : targetText(weight),
                                  TextStyles.tabularOf(TextStyles.footnote),
                                  color: p.fg2,
                                ),
                              ],
                            ),
                            trail: Txt(
                              wave.display + (hold ? '${nb}s' : ''),
                              TextStyles.tabularOf(TextStyles.body),
                              color: p.accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.xs),
                        GlyphIcon(Glyph.chevronRight, color: p.fg3),
                      ],
                    );
                  }(),
                AddRow(
                  'Add exercise',
                  () => show(
                    (_) => _AddSheet(
                      title: 'Add to ${day.title}',
                      nav: nav,
                      exclude: {for (final s in day.slots) s.ex},
                      close: () => show(null),
                      events: (s, name) =>
                          Commands.addSplitExercise(s, split.id, day.id, name),
                    ),
                  ),
                  first: day.slots.isEmpty,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "New program": Start from scratch first and biggest, then a plan from a
/// file, then each of [presets] but GZCLP, which a new program copies. A
/// [PlanProblem] from [onImport] shows under its row.
class NewSplitSheet extends StatefulWidget {
  const NewSplitSheet({
    super.key,
    required this.presets,
    required this.onPick,
    required this.onCancel,
    this.onScratch,
    this.onImport,
  });

  final List<Program> presets;
  final ValueChanged<String> onPick;
  final VoidCallback onCancel;
  final VoidCallback? onScratch;
  final Future<void> Function()? onImport;

  @override
  State<NewSplitSheet> createState() => _NewSplitSheetState();
}

class _NewSplitSheetState extends State<NewSplitSheet> {
  var _picking = false;
  String? _problem;

  Future<void> _import(Future<void> Function() import) async {
    if (_picking) return;
    _picking = true;
    setState(() => _problem = null);
    try {
      await import();
    } on PlanProblem catch (e) {
      if (mounted) setState(() => _problem = e.text);
    } finally {
      _picking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final presets = [
      for (final prog in widget.presets)
        if (!prog.gzclp) prog,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        const SheetTitle('New program'),
        if (widget.onScratch case final scratch?)
          _BigRow(Glyph.plus, 'Start from scratch', scratch),
        if (widget.onImport case final import?)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BigRow(Glyph.download, 'Import a plan', () => _import(import)),
              Semantics(
                liveRegion: true,
                child: _problem == null
                    ? null
                    : GroupFooter(_problem!, color: p.red),
              ),
            ],
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onScratch != null) const GroupHeader('Or copy a preset'),
            Group(
              children: [
                for (final (i, prog) in presets.indexed)
                  GroupRow(
                    first: i == 0,
                    onTap: () => widget.onPick(prog.id),
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(prog.name, TextStyles.body),
                            Padding(
                              padding: const EdgeInsets.only(top: Space.xs),
                              child: DayStrip(prog),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Txt(
                        '${prog.workoutsAWeek}${nb}a week',
                        TextStyles.body,
                        color: p.fg2,
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
        PillButton('Cancel', widget.onCancel, onSurface: true),
      ],
    );
  }
}

class _BigRow extends StatelessWidget {
  const _BigRow(this.glyph, this.label, this.onTap);

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      fill: p.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          spacing: Space.md,
          children: [
            Container(
              width: Sizes.tapTarget,
              height: Sizes.tapTarget,
              decoration: ShapeDecoration(
                color: p.accent,
                shape: const CircleBorder(),
              ),
              child: Center(child: GlyphIcon(glyph, color: p.onAccent)),
            ),
            Expanded(child: Txt(label, TextStyles.title3)),
          ],
        ),
      ),
    );
  }
}

/// Writes [events] built from the newest state, then closes the sheet.
void _write(
  SettingsNav nav,
  VoidCallback close,
  List<Event> Function(AppState s) events,
) {
  final all = events(nav.model.state);
  close();
  nav.model.apply(all);
}

/// Writes a move's [events], or says why the program cannot be saved.
void _move(
  SettingsNav nav,
  ShowSheet show,
  List<Event> Function(AppState s) events,
) {
  try {
    nav.model.apply(events(nav.model.state));
  } on PlanProblem catch (e) {
    show((_) => TooLongSheet(e.text, () => show(null)));
  }
}

typedef _Write = void Function(List<Event> Function(AppState s) events);

/// A sheet's [form], given what writes its events and closes the sheet. A
/// program too long to save is not written: the sheet says why, and goes back
/// to the form as it was left.
class _Form extends StatefulWidget {
  const _Form(this.nav, this.close, this.form);

  final SettingsNav nav;
  final VoidCallback close;
  final Widget Function(_Write write) form;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  String? _why;

  void _save(List<Event> Function(AppState s) events) {
    try {
      _write(widget.nav, widget.close, events);
    } on PlanProblem catch (e) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _why = e.text);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Offstage(offstage: _why != null, child: widget.form(_save)),
      if (_why case final why?)
        TooLongSheet(why, () => setState(() => _why = null)),
    ],
  );
}

class _NameSheet extends StatefulWidget {
  const _NameSheet({
    required this.nav,
    required this.title,
    required this.action,
    required this.placeholder,
    required this.initial,
    required this.close,
    required this.events,
  });

  final SettingsNav nav;
  final String title;
  final String action;
  final String placeholder;
  final String initial;
  final VoidCallback close;
  final List<Event> Function(AppState s, String name) events;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late var _name = widget.initial;

  @override
  Widget build(BuildContext context) => _Form(
    widget.nav,
    widget.close,
    (write) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(widget.title),
        NameField(
          _name,
          (v) => setState(() => _name = v),
          placeholder: widget.placeholder,
          max: Commands.splitNameMax,
          selectAll: true,
        ),
        PillButton(
          widget.action,
          () => write((s) => widget.events(s, _name)),
          primary: true,
          enabled: _name.trim().isNotEmpty,
          writes: true,
        ),
      ],
    ),
  );
}

class _WaveSheet extends StatefulWidget {
  const _WaveSheet({
    required this.nav,
    required this.title,
    required this.initial,
    required this.hold,
    required this.all,
    required this.close,
    required this.events,
  });

  final SettingsNav nav;
  final String title;
  final Wave initial;
  final bool hold;
  final bool all;
  final VoidCallback close;
  final List<Event> Function(AppState s, Wave wave) events;

  @override
  State<_WaveSheet> createState() => _WaveSheetState();
}

class _WaveSheetState extends State<_WaveSheet> {
  late var _wave = widget.initial;

  Widget _row(
    String label,
    int value,
    String fewer,
    String more,
    int min,
    int max,
    ValueChanged<int> set, {
    required bool first,
  }) => GroupRow(
    first: first,
    children: [
      Expanded(child: Txt(label, TextStyles.body)),
      MiniStep(Glyph.minus, fewer, () => set(value - 1), enabled: value > min),
      SizedBox(
        width: 56,
        child: Txt(
          '$value',
          TextStyles.tabularOf(TextStyles.body),
          align: TextAlign.center,
          maxLines: 1,
        ),
      ),
      MiniStep(Glyph.plus, more, () => set(value + 1), enabled: value < max),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final w = _wave;
    final unit = widget.hold ? 'seconds' : 'reps';
    return _Form(
      widget.nav,
      widget.close,
      (write) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.lg,
        children: [
          SheetTitle(widget.title),
          Group(
            children: [
              _row(
                'Sets',
                w.sets,
                'Fewer sets',
                'More sets',
                Wave.setsMin,
                Wave.setsMax,
                (v) => setState(() => _wave = Wave(v, w.reps)),
                first: true,
              ),
              for (final (i, r) in w.reps.indexed)
                _row(
                  'Week ${i + 1}',
                  r,
                  'Fewer week ${i + 1} $unit',
                  'More week ${i + 1} $unit',
                  Wave.repsMin,
                  Wave.repsMax,
                  (v) => setState(
                    () => _wave = Wave(w.sets, [
                      for (final (j, x) in w.reps.indexed)
                        j == i ? v.clamp(Wave.repsMin, Wave.repsMax) : x,
                    ]),
                  ),
                  first: false,
                ),
            ],
          ),
          PillButton(
            widget.all ? 'Apply to all exercises' : 'Save $unit',
            () => write((s) => widget.events(s, _wave)),
            primary: true,
            writes: true,
          ),
        ],
      ),
    );
  }
}

class _DeleteSheet extends StatelessWidget {
  const _DeleteSheet({
    required this.nav,
    required this.title,
    required this.action,
    required this.close,
    required this.events,
    this.body,
  });

  final SettingsNav nav;
  final String title;
  final String? body;
  final String action;
  final VoidCallback close;
  final List<Event> Function(AppState s) events;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      SheetTitle(title, body: body),
      CancelOr(
        action,
        close,
        () => _write(nav, close, events),
        destructive: true,
      ),
    ],
  );
}

/// The exercise picker, adding a pick, or a typed new name, to a day.
class _AddSheet extends StatelessWidget {
  const _AddSheet({
    required this.nav,
    required this.title,
    required this.exclude,
    required this.close,
    required this.events,
  });

  final SettingsNav nav;
  final String title;
  final Set<String> exclude;
  final VoidCallback close;
  final List<Event> Function(AppState s, String name) events;

  @override
  Widget build(BuildContext context) => _Form(nav, close, (write) {
    void add(String name) => write((s) => events(s, name));
    return AddExerciseSheet(
      state: nav.model.state,
      title: title,
      exclude: exclude,
      onSelect: (id) => add(nav.model.state.name(id)),
      onCreate: add,
      onDismiss: close,
    );
  });
}
