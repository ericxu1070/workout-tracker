import 'package:flutter/widgets.dart';

import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/builtins.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'day_planner.dart';
import 'rows.dart';
import 'settings_nav.dart';

/// The guided builder's kinds of screen, one decision each, in order.
enum BuildStep {
  where,
  home,
  equipment,
  focus,
  week,
  muscles,
  exercises,
  review,
}

/// Where the user trains, the equipment that place starts with, and the
/// focus it suggests.
enum Place {
  gym('Gym', Glyph.dumbbell, Equipment.values, TrainWith.weights),
  bodyweight('Bodyweight only', Glyph.body, [
    Equipment.bodyweight,
  ], TrainWith.bodyweight),
  light('Light weights', Glyph.weight, [
    Equipment.dumbbell,
    Equipment.bodyweight,
    Equipment.other,
  ], TrainWith.mix),
  homeGym('Home gym', Glyph.dumbbell, [
    Equipment.barbell,
    Equipment.dumbbell,
    Equipment.bodyweight,
    Equipment.other,
  ], TrainWith.weights);

  const Place(this.label, this.glyph, this.gear, this.focus);

  final String label;
  final Glyph glyph;
  final List<Equipment> gear;
  final TrainWith focus;

  bool get home => this != gym;
}

/// A new program's draft: empty from scratch, or a copy of preset [from].
Program programDraft(AppState state, [String? from]) {
  if (from == null) return const Program('', '', []);
  final preset = Programs.of(from);
  return Program('', '', [
    for (final d in preset.days)
      ProgramDay(d.id, d.title, [
        for (final s in {
          for (final s in state.slots(preset, d)) s.ex: s,
        }.values)
          Slot(
            s.ex,
            Tier.custom,
            state.builtins.hold(s.ex) ? Wave.hold : Wave.defaultWave,
          ),
      ]),
  ], preset.id);
}

typedef BuildAt = ({BuildStep step, int day, BodyPart? part});

/// Builds or edits a custom program one screen at a time and saves it from
/// the review; [onSaved] gets its id. A program saved new is put in use.
/// Opened from the setup, it starts at [place] with [count] workouts and
/// hands the program to [onBuilt] in place of saving it.
class ProgramBuilder extends StatefulWidget {
  const ProgramBuilder({
    super.key,
    required this.nav,
    required this.draft,
    this.start = BuildStep.where,
    this.onSaved,
    this.place,
    this.count,
    this.onBuilt,
  });

  final SettingsNav nav;
  final Program draft;
  final BuildStep start;
  final ValueChanged<String>? onSaved;
  final Place? place;
  final int? count;
  final ValueChanged<Program>? onBuilt;

  @override
  State<ProgramBuilder> createState() => _ProgramBuilderState();
}

class _ProgramBuilderState extends State<ProgramBuilder> {
  var _forward = true;
  late var _place =
      widget.place ??
      (widget.start == BuildStep.home ? Place.bodyweight : Place.gym);
  Set<Equipment>? _ownGear;
  TrainWith? _ownFocus;
  late var _name = _editing ? widget.draft.name : '';
  late final _planner = DayPlanner(
    () => _state,
    widget.draft,
    gear: _gear,
    focus: _focus,
    home: _place.home,
  );
  late final BuildAt _start = _screens.firstWhere(
    (s) => s.step == widget.start,
    orElse: () => _screens.first,
  );
  late BuildAt _at = _start;
  BuildAt? _detour;
  var _touched = false;
  var _sheetOpen = false;
  ShowSheet? _show;

  AppState get _state => widget.nav.model.state;
  bool get _editing => _state.customPrograms.containsKey(widget.draft.id);
  Set<Equipment> get _gear => _ownGear ?? {..._place.gear};
  TrainWith get _focus => _ownFocus ?? _place.focus;

  List<BuildAt> get _screens => [
    (step: BuildStep.where, day: 0, part: null),
    if (_place.home) (step: BuildStep.home, day: 0, part: null),
    (step: BuildStep.equipment, day: 0, part: null),
    (step: BuildStep.focus, day: 0, part: null),
    (step: BuildStep.week, day: 0, part: null),
    for (final s in _planner.screens)
      (
        step: s.part == null ? BuildStep.muscles : BuildStep.exercises,
        day: s.day,
        part: s.part,
      ),
    (step: BuildStep.review, day: 0, part: null),
  ];

  Program get _program => Program(
    widget.draft.id,
    _name.trim(),
    _planner.days,
    widget.draft.from,
    _planner.count == widget.draft.days.length ? widget.draft.weekdays : null,
  );

  bool get _ready => switch (_at.step) {
    BuildStep.equipment => _gear.isNotEmpty,
    BuildStep.muscles => _planner.ready((day: _at.day, part: null)),
    BuildStep.review => _name.trim().isNotEmpty && _program.days.isNotEmpty,
    _ => true,
  };

  void _go(BuildAt to) {
    final screens = _screens;
    setState(() {
      _forward = screens.indexOf(to) > screens.indexOf(_at);
      _at = to;
      if (to.step == BuildStep.review) _detour = null;
    });
  }

  static const _review = (step: BuildStep.review, day: 0, part: null);

  /// Opens [to] from the review; Back from its first screen and Next from
  /// its last come back to the review.
  void _jump(BuildAt to) {
    _go(to);
    _detour = to;
  }

  Object _section(BuildAt a) => switch (a.step) {
    BuildStep.where || BuildStep.home => BuildStep.where,
    BuildStep.muscles || BuildStep.exercises => a.day,
    final s => s,
  };

  bool _leavesDetour(int by) {
    final screens = _screens;
    final to = screens.indexOf(_at) + by;
    return _detour != null &&
        (to < 0 ||
            to >= screens.length ||
            _section(screens[to]) != _section(_at));
  }

  bool get _leaves =>
      _detour == null && (_at == _start || _screens.indexOf(_at) <= 0);

  void _back() => _leaves
      ? _leave()
      : _leavesDetour(-1)
      ? _go(_review)
      : _go(_screens[_screens.indexOf(_at) - 1]);

  void _next() {
    _touched = true;
    if (_leavesDetour(1)) return _go(_review);
    final screens = _screens;
    _go(screens[screens.indexOf(_at) + 1]);
  }

  void _leave() => !_touched
      ? Navigator.of(context).pop()
      : _show?.call((_) => _discardSheet());

  Widget _discardSheet() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      SheetTitle(_editing ? 'Discard your changes?' : 'Discard this program?'),
      PillButton('Discard', () {
        _show?.call(null);
        Navigator.of(context).pop();
      }, danger: true),
      PillButton('Keep editing', () => _show?.call(null), onSurface: true),
    ],
  );

  void _edit(VoidCallback change) => setState(() {
    _touched = true;
    change();
    _planner
      ..gear = _gear
      ..focus = _focus
      ..home = _place.home;
  });

  void _planned() => setState(() => _touched = true);

  @override
  void initState() {
    super.initState();
    if (widget.count case final n?) _planner.count = n;
    _planner.addListener(_planned);
  }

  @override
  void dispose() {
    _planner.dispose();
    super.dispose();
  }

  void _setPlace(Place p) => _edit(() {
    _place = p;
    _ownGear = null;
    _ownFocus = null;
  });

  Future<void> _save() async {
    if (widget.onBuilt case final built?) {
      built(_program);
      return Navigator.of(context).pop();
    }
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
      final screens = _screens;
      final page = KeyedSubtree(
        key: ValueKey(_at),
        child: SheetHost(
          onOpen: (open) => setState(() => _sheetOpen = open),
          builder: (context, show) {
            _show = show;
            return _page(context, show);
          },
        ),
      );
      return PopScope(
        canPop: _leaves && !_touched && !_sheetOpen,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          _sheetOpen ? _show?.call(null) : _back();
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
                        child: _Meter(screens.indexOf(_at), screens.length),
                      ),
                    ),
                    IconButton(Glyph.x, 'Leave without saving', _leave),
                  ],
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: !Motion.on(context)
                          ? page
                          : AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              transitionBuilder: (child, animation) {
                                final shown = child.key == ValueKey(_at);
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
                                          reverseCurve:
                                              Motion.sheetEase.flipped,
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
              ),
              SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
            ],
          ),
        ),
      );
    },
  );

  Widget _bar([Widget? action]) => BottomBar(
    children: [
      action ??
          PillButton(
            _leavesDetour(1) ? 'Done' : 'Next',
            _next,
            primary: true,
            enabled: _ready,
          ),
    ],
  );

  Widget _frame(String title, List<Widget> children, {Widget? action}) =>
      GuideFrame(title, children, bottom: _bar(action));

  Widget _page(BuildContext context, ShowSheet show) => switch (_at.step) {
    BuildStep.where => _frame('Where do you train?', [
      TileRow([
        _tile('Gym', Glyph.dumbbell, !_place.home, () => _setPlace(Place.gym)),
        _tile('Home', Glyph.house, _place.home, () {
          if (!_place.home) _setPlace(Place.bodyweight);
        }),
      ]),
    ]),
    BuildStep.home => _frame('What do you have at home?', [
      _tiles([
        for (final pl in Place.values)
          if (pl.home)
            _tile(pl.label, pl.glyph, _place == pl, () => _setPlace(pl)),
      ]),
    ]),
    BuildStep.equipment => _frame('What equipment can you use?', [
      Group(
        children: [
          for (final (i, e) in Equipment.values.indexed)
            CheckRow(
              e.label,
              _gear.contains(e),
              () => _edit(() {
                final now = _gear;
                _ownGear = now.contains(e) ? (now..remove(e)) : (now..add(e));
              }),
              first: i == 0,
            ),
        ],
      ),
    ]),
    BuildStep.focus => _frame('What do you want to train with?', [
      _tiles([
        for (final f in TrainWith.values)
          _tile(
            f.label,
            f.glyph,
            _focus == f,
            () => _edit(() => _ownFocus = f),
          ),
      ]),
    ]),
    BuildStep.week => _frame('How many workouts a week?', [
      Segmented(
        [for (var n = 1; n <= 7; n++) '$n'],
        (_planner.count - 1).clamp(0, 6),
        (i) => _planner.count = i + 1,
        said: [for (var n = 1; n <= 7; n++) '${plural(n, 'workout')} a week'],
      ),
    ]),
    BuildStep.muscles || BuildStep.exercises => DayPage(
      _planner,
      (day: _at.day, part: _at.part),
      bottom: _bar(),
      female: widget.nav.model.prefs.bodyFemale,
    ),
    BuildStep.review => _reviewStep(context, show),
  };

  VisualTile _tile(String label, Glyph glyph, bool on, VoidCallback onTap) =>
      VisualTile(
        label: label,
        selected: on,
        onTap: onTap,
        picture: Center(
          child: GlyphIcon(
            glyph,
            color: on
                ? RepsilonTheme.of(context).accent
                : RepsilonTheme.of(context).fg2,
            size: Sizes.tapTarget,
          ),
        ),
      );

  Widget _tiles(List<VisualTile> tiles) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: tiles,
  );

  String _ruleText(Slot s) => switch (s.plan) {
    final plan? => planText(plan, hold: _state.builtins.hold(s.ex)),
    null => '3-week wave',
  };

  Widget _reviewStep(BuildContext context, ShowSheet show) {
    final p = RepsilonTheme.of(context);
    final builtins = _state.builtins;
    final days = _planner.allDays;
    BuildAt at(BuildStep step, [int day = 0]) =>
        (step: step, day: day, part: null);
    return _frame(
      'Your program',
      action: PillButton(
        'Save program',
        _save,
        primary: true,
        enabled: _ready,
        writes: true,
      ),
      [
        NameField(
          _name,
          (v) => _edit(() => _name = v),
          placeholder: 'My program',
          max: Commands.splitNameMax,
          selectAll: true,
        ),
        GroupHeader('${plural(days.length, 'workout')} a week'),
        for (final (i, day) in days.indexed) ...[
          if (i > 0) const SizedBox(height: Space.lg),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: () => _jump(at(BuildStep.muscles, i)),
                children: [
                  _Figure(day, builtins),
                  const SizedBox(width: Space.md),
                  Expanded(child: Txt(day.title, TextStyles.headline)),
                  GlyphIcon(Glyph.chevronRight, color: p.fg3),
                ],
              ),
              if (day.slots.isEmpty)
                GroupRow(
                  first: false,
                  children: [
                    Expanded(
                      child: Txt(
                        'No exercises, so not saved',
                        TextStyles.body,
                        color: p.red,
                      ),
                    ),
                  ],
                ),
              for (final s in day.slots)
                GroupRow(
                  first: false,
                  onTap: () =>
                      show((_) => _exerciseSheet(i, day.id, s.ex, show)),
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
                    GlyphIcon(Glyph.chevronRight, color: p.fg3),
                  ],
                ),
            ],
          ),
        ],
        const GroupHeader('Change'),
        Group(
          children: [
            PageRow(
              'Where you train',
              () => _jump(at(BuildStep.where)),
              first: true,
              value: _place.home ? _place.label : 'Gym',
            ),
            PageRow(
              'Equipment',
              () => _jump(at(BuildStep.equipment)),
              first: false,
            ),
            PageRow(
              'Focus',
              () => _jump(at(BuildStep.focus)),
              first: false,
              value: _focus.label,
            ),
            PageRow(
              'Workouts a week',
              () => _jump(at(BuildStep.week)),
              first: false,
              value: '${_planner.count}',
            ),
          ],
        ),
      ],
    );
  }

  Widget _exerciseSheet(int i, String day, String ex, ShowSheet show) {
    final s = _planner.slotOf(day, ex);
    final w = s.wave!;
    final hold = _state.builtins.hold(ex);
    String count(int n) => hold ? '$n s' : plural(n, 'rep');
    final plan = s.plan;
    final lb = switch (plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ => null,
    };
    void set(Slot Function(Slot) edit) => _planner.setSlot(day, ex, edit);
    Plan? withTop(Plan? p, int reps) => switch (p) {
      RepsPlan(:final top, :final lb) when top < reps => RepsPlan(reps, lb),
      final p => p,
    };
    Widget stepper(
      String label,
      int value,
      String text,
      int min,
      int max,
      Slot Function(Slot, int) to, {
      required String what,
      bool first = false,
    }) => StepRow(
      label,
      text,
      first: first,
      valueWidth: 96,
      less: 'Fewer $what',
      more: 'More $what',
      onLess: () => set((s) => to(s, (value - 1).clamp(min, max))),
      onMore: () => set((s) => to(s, (value + 1).clamp(min, max))),
    );
    Plan withLb(int v) => switch (plan) {
      WeightPlan(:final weeks) => WeightPlan(weeks, v),
      RepsPlan(:final top) => RepsPlan(top, v),
      final p => p!,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(_state.name(ex)),
        Group(
          children: [
            stepper(
              'Sets',
              w.sets,
              '${w.sets}',
              Wave.setsMin,
              Wave.setsMax,
              (s, v) => Slot(s.ex, s.tier, Wave(v, s.wave!.reps), s.plan),
              what: 'sets',
              first: true,
            ),
            if (plan == null)
              for (final (k, r) in w.reps.indexed)
                stepper(
                  'Week ${k + 1}',
                  r,
                  count(r),
                  Wave.repsMin,
                  Wave.repsMax,
                  (s, v) => Slot(
                    s.ex,
                    s.tier,
                    Wave(s.wave!.sets, [
                      for (final (j, x) in s.wave!.reps.indexed) j == k ? v : x,
                    ]),
                  ),
                  what: '${hold ? 'seconds' : 'reps'} in week ${k + 1}',
                )
            else
              stepper(
                hold ? 'Seconds' : 'Reps',
                w.reps.first,
                count(w.reps.first),
                Wave.repsMin,
                Wave.repsMax,
                (s, v) => Slot(
                  s.ex,
                  s.tier,
                  Wave(s.wave!.sets, [v, v, v]),
                  withTop(s.plan, v),
                ),
                what: hold ? 'seconds' : 'reps',
              ),
          ],
        ),
        _RuleRows(_ruleOf(s), (r) => set((s) => _withRule(s, r))),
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
                count(top),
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
        PillButton('Remove from workout', () {
          show(null);
          _planner.remove(i, ex);
        }, danger: true),
      ],
    );
  }

  Slot _withRule(Slot s, _Rule rule) {
    final w = s.wave!;
    final hold = _state.builtins.hold(s.ex);
    final bottom = s.plan == null ? w.reps.last : w.reps.first;
    final lb = switch (s.plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ when hold => 0,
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
}

enum _Rule { weight, reps, wave, keep }

_Rule _ruleOf(Slot s) => switch (s.plan) {
  WeightPlan() || LinearPlan() => _Rule.weight,
  RepsPlan() => _Rule.reps,
  MaxPlan() => _Rule.wave,
  KeepPlan() => _Rule.keep,
  null => _Rule.wave,
};

extension on Wave {
  String schemeText(Plan? plan) => switch (plan) {
    RepsPlan(:final top) => '$sets × ${reps.first}–$top',
    _? => '$sets × ${reps.first}',
    null => display,
  };
}

/// How far through the screens the builder is, a track filled in the
/// accent; it reads as "Step N of M".
class _Meter extends StatelessWidget {
  const _Meter(this.at, this.of);

  final int at;
  final int of;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Semantics(
      container: true,
      label: 'Step ${at + 1} of $of',
      child: ExcludeSemantics(
        child: Container(
          height: 4,
          alignment: AlignmentDirectional.centerStart,
          decoration: ShapeDecoration(
            color: p.fill,
            shape: const StadiumBorder(),
          ),
          child: FractionallySizedBox(
            widthFactor: (at + 1) / of,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: p.accent,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The four ways an exercise can progress, the one in use checked.
class _RuleRows extends StatelessWidget {
  const _RuleRows(this.rule, this.onPick);

  final _Rule rule;
  final ValueChanged<_Rule> onPick;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      for (final (i, (r, text, detail)) in const [
        (_Rule.weight, 'Add weight', null),
        (_Rule.reps, 'Add reps, then weight', null),
        (_Rule.wave, '3-week wave', '12, 10, then 8 reps as the weight rises'),
        (_Rule.keep, 'Keep the weight', null),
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

  final int weeks;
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
      text: said(weeks),
      options: [for (var n = 0; n <= Plans.weeksMax; n++) (n, said(n))],
      selected: weeks,
      onPick: onPick,
      active: true,
    ),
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
