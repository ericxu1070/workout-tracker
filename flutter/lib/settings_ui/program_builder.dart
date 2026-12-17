import 'package:flutter/widgets.dart';

import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../exercises/exercises_screen.dart' show byMatch;
import '../exercises/library.dart';
import '../exercises/lift_math.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/builtins.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../onboarding/onboarding_screen.dart' show StepFrame;
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../workout/pickers.dart' show matches;
import 'rows.dart';
import 'settings_nav.dart';

/// The guided builder's screens, one decision each.
enum BuildStep {
  name('Name your program', 'You can change it later.'),
  days('Days a week', 'Pick the days you plan to train.'),
  exercises(
    'Exercises',
    'Add exercises to each workout. Drag the handle to reorder.',
  ),
  sets('Sets and reps', 'Grey numbers are suggestions. Type over any of them.'),
  progression('Progression', 'How each exercise gets harder over time.'),
  review('Review', '');

  const BuildStep(this.title, this.why);

  final String title;
  final String why;
}

/// The weekdays a program of [n] workouts a week starts on, Monday as 1.
List<int> weekdaysFor(int n) => switch (n) {
  <= 1 => const [1],
  2 => const [1, 4],
  3 => const [1, 3, 5],
  4 => const [1, 2, 4, 5],
  5 => const [1, 2, 3, 4, 5],
  6 => const [1, 2, 3, 4, 5, 6],
  _ => const [1, 2, 3, 4, 5, 6, 7],
};

const _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// A new program's draft: empty from scratch, or a copy of preset [from].
Program programDraft(AppState state, [String? from]) {
  if (from == null) {
    return Program('', 'My program', const [], null, weekdaysFor(3));
  }
  final preset = Programs.of(from);
  return Program(
    '',
    'My ${preset.name.isEmpty ? '' : preset.name[0].toLowerCase() + preset.name.substring(1)}',
    [
      for (final d in preset.days)
        ProgramDay(d.id, d.title, [
          for (final s in state.slots(preset, d))
            Slot(
              s.ex,
              Tier.custom,
              state.builtins.hold(s.ex) ? Wave.hold : Wave.defaultWave,
            ),
        ]),
    ],
    preset.id,
    weekdaysFor(preset.days.length),
  );
}

enum _Rule { weight, reps, wave, keep }

_Rule _ruleOf(Slot s) => switch (s.plan) {
  WeightPlan() => _Rule.weight,
  RepsPlan() => _Rule.reps,
  KeepPlan() => _Rule.keep,
  null => _Rule.wave,
};

/// Builds or edits a custom program one screen at a time and saves it on
/// the last; [onSaved] gets its id. A program saved new is put in use.
class ProgramBuilder extends StatefulWidget {
  const ProgramBuilder({
    super.key,
    required this.nav,
    required this.draft,
    this.start = BuildStep.name,
    this.onSaved,
  });

  final SettingsNav nav;
  final Program draft;
  final BuildStep start;
  final ValueChanged<String>? onSaved;

  @override
  State<ProgramBuilder> createState() => _ProgramBuilderState();
}

class _ProgramBuilderState extends State<ProgramBuilder> {
  late var _step = widget.start;
  var _forward = true;
  late var _name = widget.draft.name;
  late var _weekdays = [
    ...widget.draft.weekdays ?? weekdaysFor(widget.draft.days.length),
  ];
  late var _days = [...widget.draft.days];
  final _typed = <(String, String, int), String>{};

  AppState get _state => widget.nav.model.state;
  bool get _editing => _state.customPrograms.containsKey(widget.draft.id);

  Program get _program => Program(
    widget.draft.id,
    _name,
    [
      for (final d in _days)
        ProgramDay(d.id, d.title, [for (final s in d.slots) _slot(d.id, s)]),
    ],
    widget.draft.from,
    _weekdays,
  );

  int? _typedAt(String day, Slot s, int i) =>
      switch (_typed[(day, s.ex, i)]?.trim()) {
        null || '' => null,
        final t => toIntOrNull(t),
      };

  bool _fits(String day, Slot s, int i) {
    final t = _typed[(day, s.ex, i)]?.trim() ?? '';
    if (t.isEmpty) return true;
    final v = toIntOrNull(t);
    return v != null &&
        (i == 0
            ? v >= Wave.setsMin && v <= Wave.setsMax
            : v >= Wave.repsMin && v <= Wave.repsMax);
  }

  Slot _slot(String day, Slot base) {
    final w = base.wave!;
    final sets = _typedAt(day, base, 0) ?? w.sets;
    final reps = base.plan == null
        ? [for (final (i, r) in w.reps.indexed) _typedAt(day, base, i + 1) ?? r]
        : List.filled(3, _typedAt(day, base, 1) ?? w.reps.first);
    final plan = switch (base.plan) {
      RepsPlan(:final top, :final lb) when top < reps.first => RepsPlan(
        reps.first,
        lb,
      ),
      final p => p,
    };
    return Slot(base.ex, base.tier, Wave(sets, reps), plan);
  }

  void _bake() => setState(() {
    _days = _program.days;
    _typed.clear();
  });

  bool get _ready => switch (_step) {
    BuildStep.name => _name.trim().isNotEmpty,
    BuildStep.days => _weekdays.isNotEmpty,
    BuildStep.exercises => _days.any((d) => d.slots.isNotEmpty),
    BuildStep.sets => [
      for (final d in _days)
        for (final s in d.slots)
          for (var i = 0; i <= (s.plan == null ? 3 : 1); i++) _fits(d.id, s, i),
    ].every((ok) => ok),
    _ => true,
  };

  void _go(BuildStep to) {
    if (_step == BuildStep.sets) _bake();
    if (_step == BuildStep.days && to.index > _step.index) _fitDays();
    if (_step == BuildStep.exercises && to.index > _step.index) {
      _days = [
        for (final d in _days)
          if (d.slots.isNotEmpty) d,
      ];
    }
    setState(() {
      _forward = to.index > _step.index;
      _step = to;
    });
  }

  void _back() => _step == BuildStep.values.first || _step == widget.start
      ? Navigator.of(context).maybePop()
      : _go(BuildStep.values[_step.index - 1]);

  void _next() => _go(BuildStep.values[_step.index + 1]);

  String _newDayId(String title) =>
      Commands.slugId(title, 'day', (id) => _days.any((d) => d.id == id));

  void _fitDays() {
    final days = [..._days];
    while (days.length < _weekdays.length) {
      final title = 'Workout ${String.fromCharCode(65 + days.length % 26)}';
      days.add(ProgramDay(_newDayIdIn(days, title), title, const []));
    }
    while (days.length > _weekdays.length && days.last.slots.isEmpty) {
      days.removeLast();
    }
    _days = days;
  }

  String _newDayIdIn(List<ProgramDay> days, String title) =>
      Commands.slugId(title, 'day', (id) => days.any((d) => d.id == id));

  void _setDay(String id, ProgramDay Function(ProgramDay) edit) =>
      setState(() => _days = [for (final d in _days) d.id == id ? edit(d) : d]);

  void _setSlot(String day, String ex, Slot Function(Slot) edit) => _setDay(
    day,
    (d) => ProgramDay(d.id, d.title, [
      for (final s in d.slots) s.ex == ex ? edit(s) : s,
    ]),
  );

  Slot _withRule(Slot s, _Rule rule) {
    final w = s.wave!;
    final hold = _state.builtins.hold(s.ex);
    final bottom = s.plan == null ? w.reps.last : w.reps.first;
    final lb = switch (s.plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ => _state.increments.step(_state.moves[s.ex]?.lower ?? false),
    };
    final flat = Wave(w.sets, [bottom, bottom, bottom]);
    return switch (rule) {
      _Rule.weight => Slot(s.ex, s.tier, flat, switch (s.plan) {
        final WeightPlan p => p,
        _ => WeightPlan(0, lb),
      }),
      _Rule.reps => Slot(s.ex, s.tier, flat, switch (s.plan) {
        final RepsPlan p => p,
        _ => RepsPlan((bottom + (hold ? 15 : 2)).clamp(bottom, 50), lb),
      }),
      _Rule.keep => Slot(s.ex, s.tier, flat, const KeepPlan()),
      _Rule.wave => Slot(
        s.ex,
        s.tier,
        Wave(w.sets, (hold ? Wave.hold : Wave.defaultWave).reps),
      ),
    };
  }

  Future<void> _save() async {
    final model = widget.nav.model;
    final events = Commands.saveProgram(model.state, _program, use: !_editing);
    await model.apply(events);
    final id =
        events.whereType<ProgramDefine>().firstOrNull?.program ??
        (_editing ? widget.draft.id : null);
    if (id != null) widget.onSaved?.call(id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.nav.model,
    builder: (context, _) {
      final p = RepsilonTheme.of(context);
      final sign = _forward ? 1.0 : -1.0;
      final page = KeyedSubtree(
        key: ValueKey(_step),
        child: SheetHost(builder: (context, show) => _page(context, show)),
      );
      return PopScope(
        canPop: _step == BuildStep.values.first || _step == widget.start,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _back();
        },
        child: ColoredBox(
          color: p.bg,
          child: Column(
            children: [
              SizedBox(height: MediaQuery.paddingOf(context).top),
              Container(
                height: Sizes.row,
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.xs,
                  Space.lg,
                  0,
                ),
                child: Row(
                  children: [
                    IconButton(Glyph.chevronLeft, 'Back', _back),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: _Meter(_step),
                      ),
                    ),
                    IconButton(
                      Glyph.x,
                      'Leave without saving',
                      () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: !Motion.on(context)
                        ? page
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            transitionBuilder: (child, animation) {
                              final shown = child.key == ValueKey(_step);
                              return SlideTransition(
                                position:
                                    Tween(
                                      begin: Offset(
                                        shown ? sign : -sign / 3,
                                        0,
                                      ),
                                      end: Offset.zero,
                                    ).animate(
                                      CurvedAnimation(
                                        parent: animation,
                                        curve: Motion.sheetEase,
                                        reverseCurve: Motion.sheetEase.flipped,
                                      ),
                                    ),
                                child: child,
                              );
                            },
                            child: page,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _page(BuildContext context, ShowSheet show) {
    final next = PillButton('Next', _next, primary: true, enabled: _ready);
    return switch (_step) {
      BuildStep.name => _frame(
        [next],
        [
          NameField(
            _name,
            (v) => setState(() => _name = v),
            placeholder: 'Name, e.g. My PPL',
            max: Commands.splitNameMax,
          ),
        ],
      ),
      BuildStep.days => _frame([next], _daysStep(context)),
      BuildStep.exercises => _frame([next], _exercisesStep(context, show)),
      BuildStep.sets => _frame([next], _setsStep(context)),
      BuildStep.progression => _frame([next], _progressionStep(context, show)),
      BuildStep.review => StepFrame(
        title: _name.trim(),
        why:
            '${plural(_weekdays.length, 'day')} a week, '
            '${plural(_days.length, 'workout')} in turn',
        actions: [
          PillButton(
            'Save program',
            _save,
            primary: true,
            enabled: _ready,
            writes: true,
          ),
        ],
        children: _reviewStep(context),
      ),
    };
  }

  Widget _frame(List<Widget> actions, List<Widget> children) => StepFrame(
    title: _step.title,
    why: _step.why,
    actions: actions,
    children: children,
  );

  List<Widget> _daysStep(BuildContext context) => [
    Segmented(
      [for (var n = 1; n <= 7; n++) '$n'],
      (_weekdays.length - 1).clamp(0, 6),
      (i) => setState(() => _weekdays = [...weekdaysFor(i + 1)]),
      said: [for (var n = 1; n <= 7; n++) '${plural(n, 'day')} a week'],
    ),
    const GroupHeader('Which days'),
    Group(
      children: [
        for (final (i, name) in _dayNames.indexed)
          CheckRow(
            name,
            _weekdays.contains(i + 1),
            () => setState(
              () => _weekdays = _weekdays.contains(i + 1)
                  ? [
                      for (final d in _weekdays)
                        if (d != i + 1) d,
                    ]
                  : ([..._weekdays, i + 1]..sort()),
            ),
            first: i == 0,
          ),
      ],
    ),
    const GroupFooter(
      'Workouts run in order, so a missed day moves to the next one.',
    ),
  ];

  List<Widget> _exercisesStep(BuildContext context, ShowSheet show) => [
    for (final day in _days) ...[
      _DayHeader(
        day.title,
        onRename: () => show((_) => _workoutSheet(day.id, show)),
      ),
      Group(
        children: [
          if (day.slots.isNotEmpty)
            EditRows(
              names: [for (final s in day.slots) _state.name(s.ex)],
              keys: [for (final s in day.slots) s.ex],
              onMove: (from, to) => _setDay(day.id, (d) {
                final slots = [...d.slots];
                slots.insert(to, slots.removeAt(from));
                return ProgramDay(d.id, d.title, slots);
              }),
              onRemove: (i) => _setDay(
                day.id,
                (d) => ProgramDay(d.id, d.title, [
                  for (final s in d.slots)
                    if (s.ex != d.slots[i].ex) s,
                ]),
              ),
            ),
          AddRow(
            'Add exercise',
            () => widget.nav.push(
              context,
              (_) => ExercisePickPage(
                state: _state,
                title: 'Add to ${day.title}',
                exclude: {for (final s in day.slots) s.ex},
                onPick: (ids) => _setDay(
                  day.id,
                  (d) => ProgramDay(d.id, d.title, [
                    ...d.slots,
                    for (final id in ids) Commands.suggestedSlot(_state, id),
                  ]),
                ),
              ),
            ),
            first: day.slots.isEmpty,
          ),
        ],
      ),
    ],
    const SizedBox(height: Space.xxl),
    Group(
      children: [
        AddRow('Add workout', () {
          final title =
              'Workout ${String.fromCharCode(65 + _days.length % 26)}';
          setState(
            () => _days = [
              ..._days,
              ProgramDay(_newDayId(title), title, const []),
            ],
          );
        }, first: true),
      ],
    ),
  ];

  Widget _workoutSheet(String id, ShowSheet show) {
    final day = _days.firstWhere((d) => d.id == id);
    return _WorkoutSheet(
      title: day.title,
      removable: _days.length > 1,
      onSave: (title) {
        show(null);
        _setDay(id, (d) => ProgramDay(d.id, title.trim(), d.slots));
      },
      onRemove: () {
        show(null);
        setState(
          () => _days = [
            for (final d in _days)
              if (d.id != id) d,
          ],
        );
      },
    );
  }

  List<Widget> _setsStep(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return [
      for (final day in _days)
        if (day.slots.isNotEmpty) ...[
          GroupHeader(day.title),
          Group(
            children: [
              for (final (i, s) in day.slots.indexed)
                () {
                  final name = _state.name(s.ex);
                  final unit = _state.builtins.hold(s.ex) ? 'Seconds' : 'Reps';
                  final w = s.wave!;
                  Widget field(int at, String mark, int value) => NumberField(
                    _typed[(day.id, s.ex, at)] ?? '',
                    (v) => setState(() => _typed[(day.id, s.ex, at)] = v),
                    label: '$name $mark',
                    placeholder: '$value',
                    mark: mark,
                    width: 120,
                    color: _fits(day.id, s, at) ? null : p.red,
                  );
                  return GroupRow(
                    first: i == 0,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: Space.sm,
                          children: [
                            Txt(name, TextStyles.headline),
                            Wrap(
                              spacing: Space.sm,
                              runSpacing: Space.sm,
                              children: [
                                field(0, 'Sets', w.sets),
                                if (s.plan == null)
                                  for (final (k, r) in w.reps.indexed)
                                    field(k + 1, 'Week ${k + 1}', r)
                                else
                                  field(1, unit, w.reps.first),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }(),
            ],
          ),
        ],
    ];
  }

  List<Widget> _progressionStep(BuildContext context, ShowSheet show) {
    final slots = [for (final d in _days) ...d.slots];
    final rules = {for (final s in slots) _ruleOf(s)};
    final every = rules.length == 1 ? rules.single : null;
    final weeks = {
      for (final s in slots)
        if (s.plan case WeightPlan(:final weeks)) weeks,
    };
    void all(_Rule rule) => setState(
      () => _days = [
        for (final d in _days)
          ProgramDay(d.id, d.title, [
            for (final s in d.slots) _withRule(s, rule),
          ]),
      ],
    );
    void allWeeks(int n) => setState(
      () => _days = [
        for (final d in _days)
          ProgramDay(d.id, d.title, [
            for (final s in d.slots)
              switch (s.plan) {
                WeightPlan(:final lb) => Slot(
                  s.ex,
                  s.tier,
                  s.wave,
                  WeightPlan(n, lb),
                ),
                _ => s,
              },
          ]),
      ],
    );
    return [
      const GroupHeader('Every exercise'),
      _RuleRows(every, all),
      if (every == _Rule.weight) ...[
        const SizedBox(height: Space.md),
        _HowOften(weeks.length == 1 ? weeks.single : null, allWeeks),
      ],
      if (every == null)
        const GroupFooter(
          'Your exercises use different rules. Tap one to use it for all.',
        ),
      for (final day in _days)
        if (day.slots.isNotEmpty) ...[
          GroupHeader(day.title),
          Group(
            children: [
              for (final (i, s) in day.slots.indexed)
                PageRow(
                  _state.name(s.ex),
                  () => show((_) => _ruleSheet(day.id, s.ex, show)),
                  first: i == 0,
                  value: _ruleText(s),
                ),
            ],
          ),
        ],
    ];
  }

  String _ruleText(Slot s) => switch (s.plan) {
    final plan? => planText(plan, hold: _state.builtins.hold(s.ex)),
    null => '3-week wave',
  };

  Widget _ruleSheet(String day, String ex, ShowSheet show) {
    final s = _days
        .firstWhere((d) => d.id == day)
        .slots
        .firstWhere((s) => s.ex == ex);
    final hold = _state.builtins.hold(ex);
    final rule = _ruleOf(s);
    final plan = s.plan;
    final lb = switch (plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ => null,
    };
    Plan withLb(int v) => switch (plan) {
      WeightPlan(:final weeks) => WeightPlan(weeks, v),
      RepsPlan(:final top) => RepsPlan(top, v),
      final p => p!,
    };
    void set(Slot Function(Slot) edit) => _setSlot(day, ex, edit);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(_state.name(ex)),
        _RuleRows(rule, (r) => set((s) => _withRule(s, r))),
        if (plan case WeightPlan(:final weeks))
          _HowOften(
            weeks,
            (n) => set((s) => Slot(s.ex, s.tier, s.wave, WeightPlan(n, lb!))),
          ),
        if (plan case RepsPlan(:final top))
          Group(
            children: [
              StepRow(
                'Up to',
                '$top ${hold ? 's' : 'reps'}',
                first: true,
                valueWidth: 96,
                less: 'Fewer at the top',
                more: 'More at the top',
                onLess: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    RepsPlan(
                      (top - 1).clamp(s.wave!.reps.first, Wave.repsMax),
                      lb!,
                    ),
                  ),
                ),
                onMore: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    RepsPlan((top + 1).clamp(1, Wave.repsMax), lb!),
                  ),
                ),
              ),
            ],
          ),
        if (lb != null)
          Group(
            children: [
              StepRow(
                'Add',
                '+$lb lb',
                first: true,
                valueWidth: 96,
                less: 'Add less weight',
                more: 'Add more weight',
                onLess: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    withLb((lb - 5).clamp(0, Plans.lbMax)),
                  ),
                ),
                onMore: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    withLb((lb + 5).clamp(0, Plans.lbMax)),
                  ),
                ),
              ),
            ],
          ),
        PillButton('Done', () => show(null), primary: true),
      ],
    );
  }

  List<Widget> _reviewStep(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final program = _program;
    final builtins = _state.builtins;
    return [
      _Week(_weekdays, program.days, builtins),
      for (final (n, day) in program.days.indexed) ...[
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                _Figure(day, builtins),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(day.title, TextStyles.headline),
                      if (n < _weekdays.length)
                        Txt(
                          _dayNames[_weekdays[n] - 1],
                          TextStyles.footnote,
                          color: p.fg2,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (day.slots.isEmpty)
              GroupRow(
                first: false,
                children: [
                  Expanded(
                    child: Txt('No exercises', TextStyles.body, color: p.fg2),
                  ),
                ],
              ),
            for (final s in day.slots)
              GroupRow(
                first: false,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(_state.name(s.ex), TextStyles.body),
                        Txt(
                          '${s.wave!.schemeText(s.plan)} · ${_ruleText(s)}',
                          TextStyles.footnote,
                          color: p.fg2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
      const GroupHeader('Change'),
      Group(
        children: [
          for (final (i, step) in BuildStep.values.indexed)
            if (step != BuildStep.review)
              PageRow(step.title, () => _go(step), first: i == 0),
        ],
      ),
    ];
  }
}

extension on Wave {
  String schemeText(Plan? plan) => switch (plan) {
    RepsPlan(:final top) => '$sets × ${reps.first}–$top',
    _? => '$sets × ${reps.first}',
    null => display,
  };
}

/// A short pill per step, those done and the current one in the accent;
/// it reads as "Step N of 6".
class _Meter extends StatelessWidget {
  const _Meter(this.step);

  final BuildStep step;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    const steps = BuildStep.values;
    return Semantics(
      container: true,
      label: 'Step ${step.index + 1} of ${steps.length}',
      child: ExcludeSemantics(
        child: Row(
          spacing: Space.xs,
          children: [
            for (final s in steps)
              Expanded(
                child: Container(
                  height: 4,
                  decoration: ShapeDecoration(
                    color: s.index <= step.index ? p.accent : p.fill,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(this.title, {required this.onRename});

  final String title;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.sm),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Txt(title, TextStyles.title3, maxLines: 2),
          ),
        ),
        SmallPill('Rename', onRename),
      ],
    ),
  );
}

/// The four ways an exercise can progress, the one in use checked.
class _RuleRows extends StatelessWidget {
  const _RuleRows(this.rule, this.onPick);

  final _Rule? rule;
  final ValueChanged<_Rule> onPick;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      for (final (i, (r, text, detail)) in const [
        (
          _Rule.weight,
          'Add weight',
          'After a workout where every set reaches its reps',
        ),
        (
          _Rule.reps,
          'Add reps, then weight',
          'A rep more each workout, then weight at the top of the range',
        ),
        (_Rule.wave, '3-week wave', '12, 10, then 8 reps as the weight rises'),
        (_Rule.keep, 'Keep the weight', 'You change it yourself'),
      ].indexed)
        CheckRow(
          text,
          rule == r,
          () => onPick(r),
          first: i == 0,
          detail: detail,
        ),
    ],
  );
}

/// How often weight is added: every workout, or every 1 to 4 weeks.
class _HowOften extends StatelessWidget {
  const _HowOften(this.weeks, this.onPick);

  final int? weeks;
  final ValueChanged<int> onPick;

  static String said(int n) => switch (n) {
    0 => 'Every workout',
    1 => 'Every week',
    _ => 'Every $n weeks',
  };

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Dropdown<int>(
      label: 'How often',
      text: weeks == null ? 'How often' : said(weeks!),
      options: [for (var n = 0; n <= Plans.weeksMax; n++) (n, said(n))],
      selected: weeks ?? -1,
      onPick: onPick,
      active: true,
    ),
  );
}

class _WorkoutSheet extends StatefulWidget {
  const _WorkoutSheet({
    required this.title,
    required this.removable,
    required this.onSave,
    required this.onRemove,
  });

  final String title;
  final bool removable;
  final ValueChanged<String> onSave;
  final VoidCallback onRemove;

  @override
  State<_WorkoutSheet> createState() => _WorkoutSheetState();
}

class _WorkoutSheetState extends State<_WorkoutSheet> {
  late var _title = widget.title;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      const SheetTitle('Rename workout'),
      NameField(
        _title,
        (v) => setState(() => _title = v),
        placeholder: 'Name, e.g. Push A',
        max: Commands.splitNameMax,
      ),
      PillButton(
        'Save name',
        () => widget.onSave(_title),
        primary: true,
        enabled: _title.trim().isNotEmpty,
      ),
      if (widget.removable)
        PillButton('Remove workout', widget.onRemove, danger: true),
    ],
  );
}

/// A day's figure: the body, the half it trains in the accent.
class _Figure extends StatelessWidget {
  const _Figure(this.day, this.builtins);

  final ProgramDay day;
  final Builtins builtins;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final f = DayFocus.known(day, builtins);
    return ExcludeSemantics(
      child: Stack(
        children: [
          GlyphIcon(Glyph.body, color: p.muscle, size: Sizes.tabIcon),
          if (f != null)
            GlyphIcon(f.glyph, color: p.accent, size: Sizes.tabIcon),
        ],
      ),
    );
  }
}

/// The first week: each weekday, and the workout's figure on a training
/// day in the order the workouts run.
class _Week extends StatelessWidget {
  const _Week(this.weekdays, this.days, this.builtins);

  final List<int> weekdays;
  final List<ProgramDay> days;
  final Builtins builtins;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.xs,
      children: [
        for (var d = 1; d <= 7; d++)
          Expanded(
            child: () {
              final at = weekdays.indexOf(d);
              final day = at < 0 || days.isEmpty
                  ? null
                  : days[at % days.length];
              return Semantics(
                label: '${_dayNames[d - 1]}: ${day?.title ?? 'rest'}',
                child: ExcludeSemantics(
                  child: Column(
                    spacing: Space.xs,
                    children: [
                      Txt(
                        _dayNames[d - 1][0],
                        TextStyles.footnote,
                        color: day == null ? p.fg3 : p.fg,
                        maxLines: 1,
                      ),
                      Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: day == null ? null : p.fill,
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: day == null ? null : _Figure(day, builtins),
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ),
      ],
    );
  }
}

/// The exercise library with figures, a search and its filters; a tap
/// checks an exercise, and Add puts the checked ones on the day.
class ExercisePickPage extends StatefulWidget {
  const ExercisePickPage({
    super.key,
    required this.state,
    required this.title,
    required this.exclude,
    required this.onPick,
  });

  final AppState state;
  final String title;
  final Set<String> exclude;
  final ValueChanged<List<String>> onPick;

  @override
  State<ExercisePickPage> createState() => _ExercisePickPageState();
}

class _ExercisePickPageState extends State<ExercisePickPage> {
  var _query = '';
  var _filter = const LibraryFilter();
  FilterFacet? _picking;
  final _picked = <String>[];

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final all = [
      for (final m in libraryMoves(state, const {}))
        if (!widget.exclude.contains(m.id)) m,
    ];
    final shown = byMatch(_query, [
      for (final m in all)
        if (_filter.keeps(m.id) && matches(_query, m.name, m.id)) m,
    ], (m) => m.name);
    final choices = filterChoices([for (final m in all) m.id]);
    void setFilter(LibraryFilter f) => setState(() {
      _filter = f;
      _picking = null;
    });
    final n = _picked.length;
    const pad = EdgeInsets.symmetric(horizontal: Space.lg);
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: RepsilonTheme.of(context).bg,
            child: OverBottom(
              bottom: BottomBar(
                children: [
                  PillButton(
                    n == 0 ? 'Add exercises' : 'Add ${plural(n, 'exercise')}',
                    () {
                      widget.onPick([..._picked]);
                      Navigator.of(context).maybePop();
                    },
                    primary: true,
                    enabled: n > 0,
                  ),
                ],
              ),
              body: (room) => ListView(
                padding: EdgeInsets.fromLTRB(
                  0,
                  MediaQuery.paddingOf(context).top,
                  0,
                  Space.x3 + room,
                ),
                children: [
                  Padding(
                    padding: pad,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        NavRow(onBack: () => Navigator.of(context).maybePop()),
                        Semantics(
                          header: true,
                          child: Txt(widget.title, TextStyles.largeTitle),
                        ),
                        const SizedBox(height: Space.md),
                        SearchField(_query, (q) => setState(() => _query = q)),
                        const SizedBox(height: Space.sm),
                      ],
                    ),
                  ),
                  FilterRow(
                    filter: _filter,
                    onPick: (f) => setState(() => _picking = f),
                    onClear: () => setFilter(const LibraryFilter()),
                  ),
                  const SizedBox(height: Space.lg),
                  Padding(
                    padding: pad,
                    child: shown.isEmpty
                        ? Txt(
                            'No exercises match',
                            TextStyles.headline,
                            align: TextAlign.center,
                          )
                        : Group(
                            children: [
                              for (final (i, m) in shown.indexed)
                                Semantics(
                                  key: ValueKey(m.id),
                                  selected: _picked.contains(m.id),
                                  child: FigureRow(
                                    id: m.id,
                                    name: m.name,
                                    detail: primaryMuscles(m.id),
                                    first: i == 0,
                                    picked: _picked.contains(m.id),
                                    onTap: () => setState(
                                      () => _picked.contains(m.id)
                                          ? _picked.remove(m.id)
                                          : _picked.add(m.id),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _picking != null,
            onDismiss: () => setState(() => _picking = null),
            children: switch (_picking) {
              FilterFacet.muscle => filterSheet<Muscle>(
                context,
                title: 'Muscle',
                all: 'All muscles',
                choices: [for (final m in choices.$1) (m, m.label)],
                set: _filter.muscle,
                onPick: (m) => setFilter(_filter.withMuscle(m)),
              ),
              FilterFacet.equipment => filterSheet<Equipment>(
                context,
                title: 'Equipment',
                all: 'All equipment',
                choices: [for (final e in choices.$2) (e, e.label)],
                set: _filter.equipment,
                onPick: (e) => setFilter(_filter.withEquipment(e)),
              ),
              FilterFacet.type => filterSheet<MoveType>(
                context,
                title: 'Type',
                all: 'All types',
                choices: [for (final t in MoveType.values) (t, t.label)],
                set: _filter.type,
                onPick: (t) => setFilter(_filter.withType(t)),
              ),
              null => const [],
            },
          ),
        ),
      ],
    );
  }
}
