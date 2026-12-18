import 'dart:async';

import 'package:flutter/widgets.dart';

import '../account/account_model.dart';
import '../account/account_rows.dart';
import '../app/app_model.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../history/history_math.dart' show MuscleGroup;
import '../log/app_state.dart';
import '../log/commands.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';
import '../settings_ui/day_planner.dart';
import '../settings_ui/program_builder.dart' show programDraft;
import '../settings_ui/rows.dart';
import '../settings_ui/settings_nav.dart';
import '../settings_ui/setup_screen.dart';
import '../ui/components.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'onboarding.dart';
import 'pictures.dart';

/// The first-run setup, one question a screen, as `OnboardingScreen` in
/// `ui/Onboarding.kt`. Each step writes through the same code its Settings
/// control does the moment it is answered, so Back finds the answer kept
/// and leaving keeps every answer given. [onDone] runs once it is finished
/// or left, then [onStart] when the last step asked to start the first
/// workout.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.flow,
    required this.nav,
    required this.account,
    required this.onDone,
    this.onStart,
    this.loadPlayData,
  });

  final Onboarding flow;
  final SettingsNav nav;
  final AccountModel account;
  final VoidCallback onDone;
  final VoidCallback? onStart;
  final Future<bool> Function()? loadPlayData;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _fiveRms = <Lift, String>{};
  var _allPrograms = false;
  var _knowFiveRms = false;
  DayPlanner? _planner;
  String? _plannedFrom;

  Onboarding get flow => widget.flow;
  AppModel get model => widget.nav.model;

  @override
  void initState() {
    super.initState();
    widget.nav.refreshAllowed();
    flow.screens = (step) =>
        step == OnboardingStep.days ? _days(model.state).screens.length : 1;
  }

  @override
  void dispose() {
    flow.screens = (_) => 1;
    _planner?.dispose();
    super.dispose();
  }

  /// The workouts of the program in use as Your days edits them, started
  /// again whenever another program is put in use.
  DayPlanner _days(AppState state) {
    final id = state.programId;
    if (_planner case final planner? when _plannedFrom == id) return planner;
    _planner?.dispose();
    _plannedFrom = id;
    return _planner = DayPlanner(
      () => model.state,
      state.customPrograms[id] ?? programDraft(state, id),
      level: Level.of(model.prefs.level) == Level.hacker
          ? DayLevel.hacker
          : DayLevel.regular,
    );
  }

  /// Puts Your days' workouts in use when they differ from the program's:
  /// a preset becomes a program of the user's own, and one of their own is
  /// saved in place.
  Future<void> _keepDays() async {
    final planner = _planner;
    final st = model.state;
    if (planner == null || _plannedFrom != st.programId) return;
    final days = planner.days;
    List<List<String>> exercises(Iterable<ProgramDay> days) => [
      for (final d in days) [for (final s in d.slots) s.ex],
    ];
    final program = st.program;
    final shown = [
      for (final d in program.days)
        ProgramDay(d.id, d.title, st.slots(program, d)),
    ];
    if (exercises(days).toString() == exercises(shown).toString()) return;
    final own = st.customPrograms[program.id];
    final word = program.name.split(' ').first;
    final named = word == word.toUpperCase()
        ? program.name
        : '${program.name[0].toLowerCase()}${program.name.substring(1)}';
    final name = own?.name ?? 'My $named';
    final perWeek = st.workoutsAWeek;
    await model.apply(
      Commands.saveProgram(
        st,
        Program(own?.id ?? '', name, days, own?.from ?? program.id),
        use: true,
      ),
    );
    await model.apply(
      Commands.chooseProgram(
        model.state,
        model.state.programId,
        perWeek: perWeek,
      ),
    );
    if (model.state.started) {
      await model.apply(Commands.lightWeights(model.state));
    }
  }

  void _next(OnboardingStep from, {bool skipped = false}) {
    if (flow.step != from) return;
    flow.next(from, sub: flow.sub, skipped: skipped);
    if (flow.step == null) widget.onDone();
  }

  Future<void> _leave() async {
    if (flow.step == OnboardingStep.days) await _keepDays();
    flow.leave();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([flow, model, widget.account]),
    builder: (context, _) {
      final step = flow.step;
      if (step == null) return const SizedBox.expand();
      final p = RepsilonTheme.of(context);
      final sign = flow.forward ? 1.0 : -1.0;
      final at = PageStorageKey((step, flow.sub));
      final page = KeyedSubtree(key: at, child: _step(context, step));
      final first = step == Onboarding.steps.first && flow.sub == 0;
      return PopScope(
        canPop: first,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) flow.back();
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
                    SizedBox.square(
                      dimension: Sizes.touchTarget,
                      child: first
                          ? null
                          : IconButton(
                              Glyph.chevronLeft,
                              'Back',
                              flow.back,
                              hit: Sizes.touchTarget,
                            ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: StepMeter(step),
                      ),
                    ),
                    IconButton(
                      Glyph.x,
                      'Leave setup',
                      _leave,
                      hit: Sizes.touchTarget,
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
                            duration: _slide,
                            transitionBuilder: (child, animation) {
                              final shown = child.key == at;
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

  static const _slide = Duration(milliseconds: 300);

  Widget _step(BuildContext context, OnboardingStep step) {
    Widget go({bool enabled = true}) => PillButton(
      'Continue',
      () => _next(step),
      primary: true,
      enabled: enabled,
    );
    final prefs = model.prefs;
    return switch (step) {
      OnboardingStep.account => _AccountStep(
        model: model,
        account: widget.account,
        onNext: () => _next(step),
        onRestored: _leave,
        loadPlayData: widget.loadPlayData,
      ),
      OnboardingStep.level => StepFrame(
        title: 'Your level',
        actions: [go(enabled: Level.of(prefs.level) != null)],
        children: [
          _Tiles([
            for (final l in Level.values)
              VisualTile(
                label: '${l.label} · Lv ${l.lv}',
                detail: l.meaning,
                selected: l.name == prefs.level,
                beside: true,
                onTap: () => model.changeSettings((p) => p.level = l.name),
                picture: ChoicePicture.level(l, on: l.name == prefs.level),
              ),
          ]),
        ],
      ),
      OnboardingStep.goals => _goal(),
      OnboardingStep.time => _time(go),
      OnboardingStep.program => _program(context, go()),
      OnboardingStep.days => _daysStep(),
      OnboardingStep.startingWeights => _startingWeights(context),
      OnboardingStep.finish => _finish(context),
    };
  }

  Widget _daysStep() {
    final planner = _days(model.state);
    return ListenableBuilder(
      listenable: planner,
      builder: (context, _) {
        final screens = planner.screens;
        final at = screens[flow.sub.clamp(0, screens.length - 1)];
        return DayPage(
          planner,
          at,
          female: model.prefs.bodyFemale,
          bottom: BottomBar(
            children: [
              PillButton(
                'Continue',
                () async {
                  if (flow.sub >= screens.length - 1) await _keepDays();
                  _next(OnboardingStep.days);
                },
                primary: true,
                enabled: planner.ready(at),
                writes: true,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Puts the suggested program for the goal and time in use, once a time
  /// is chosen; after the start, with its first weights (ADR 78).
  void _choosePlan() {
    final time = WeekTime.of(model.prefs.weekTime);
    if (time == null) return;
    _use(planFor(Aim.of(model.prefs.bodyGoal), time).program, time);
  }

  /// Puts program [id] in use for [time]'s week: at the plan's workouts a
  /// week where it is the plan's program, else at those that fit [time]
  /// beside the plan's cardio ([daysFor]); the cardio goal becomes the
  /// plan's cardio minutes.
  Future<void> _use(String id, WeekTime time) async {
    final plan = planFor(Aim.of(model.prefs.bodyGoal), time);
    final program = model.state.programOf(id);
    final perWeek = id == plan.program
        ? plan.perWeek
        : daysFor(model.state, program, time, plan);
    await model.apply(Commands.chooseLight(model.state, id, perWeek: perWeek));
    model.changeSettings(
      (p) => p.cardioGoalMin = plan.cardioDays > 0
          ? cardioMinutes(plan)
          : Prefs.cardioGoalDefault,
    );
  }

  Widget _goal() {
    final goal = model.prefs.bodyGoal;
    final aim = Aim.of(goal);
    return StepFrame(
      title: 'Your goal',
      actions: [
        PillButton(
          'Continue',
          () => _next(OnboardingStep.goals, skipped: goal == Aim.none),
          primary: true,
          enabled: goal != null,
        ),
      ],
      children: [
        _Tiles([
          for (final a in Aim.values)
            VisualTile(
              label: a.label,
              selected: a == aim,
              beside: true,
              onTap: () {
                model.changeSettings((p) => p.bodyGoal = a.goal.name);
                _choosePlan();
              },
              picture: ChoicePicture.aim(a),
            ),
        ]),
        const SizedBox(height: Space.md),
        TextLink('No goal', () {
          model.changeSettings((p) => p.bodyGoal = Aim.none);
          _choosePlan();
        }, selected: goal == Aim.none),
      ],
    );
  }

  Widget _time(Widget Function({bool enabled}) go) {
    final prefs = model.prefs;
    final aim = Aim.of(prefs.bodyGoal);
    final time = WeekTime.of(prefs.weekTime);
    return StepFrame(
      title: 'Time a week',
      actions: [go(enabled: time != null)],
      children: [
        _Tiles([
          for (final t in WeekTime.values)
            VisualTile(
              label: t.label,
              detail: timeLine(model.state, aim, t),
              selected: t == time,
              beside: true,
              onTap: () {
                model.changeSettings((p) => p.weekTime = t.name);
                _choosePlan();
              },
              picture: ChoicePicture.time(t, on: t == time),
            ),
        ]),
      ],
    );
  }

  Widget _program(BuildContext context, Widget go) {
    final p = RepsilonTheme.of(context);
    final state = model.state;
    final aim = Aim.of(model.prefs.bodyGoal);
    final time = WeekTime.of(model.prefs.weekTime) ?? WeekTime.normal;
    final plan = planFor(aim, time);
    void choose(String id) => _use(id, time);
    final suggested = [plan.program, otherProgram(aim, plan)];
    final rows = [
      for (final s in state.customPrograms.values) s,
      for (final id in suggested) Programs.of(id),
    ];
    final shown = state.program;
    final perWeek = state.workoutsAWeek;
    return StepFrame(
      title: 'Your plan',
      actions: [go],
      children: [
        Txt(shown.name, TextStyles.title2),
        const SizedBox(height: Space.xs),
        Txt(
          [
            '$perWeek ${plan.cardioDays > 0 ? 'days of lifting' : 'days'} a '
                'week, about ${workoutMinutes(state, shown)} min each',
            if (plan.cardioDays > 0)
              '${plan.cardioDays} ${plan.cardioDays == 1 ? 'day' : 'days'} of '
                  '${plan.hard ? 'hard ' : ''}cardio, ${plan.cardioMin} min'
                  '${plan.cardioDays == 1 ? '' : ' each'}',
            timesAWeekLine(state, shown, perWeek),
          ].join('\n'),
          TextStyles.subhead,
          color: p.fg2,
        ),
        const SizedBox(height: Space.lg),
        WeekDays(state, shown),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            for (final (i, prog) in rows.indexed)
              CheckRow(
                prog.name,
                prog.id == state.programId,
                () => choose(prog.id),
                first: i == 0,
                picture: DayStrip(prog, builtins: state.builtins),
              ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: () => setState(() => _allPrograms = !_allPrograms),
              children: [
                Expanded(
                  child: Txt(
                    'See other programs',
                    TextStyles.body,
                    color: p.accent,
                  ),
                ),
                AnimatedRotation(
                  turns: _allPrograms ? 0.5 : 0,
                  duration: Motion.of(context, Motion.chevron),
                  curve: Motion.easeOutQuart,
                  child: GlyphIcon(Glyph.chevronDown, color: p.accent),
                ),
              ],
            ),
            AddRow('Build your own', () async {
              final id = await widget.nav.buildProgram(context);
              if (id == null) return;
              if (model.state.started) {
                await model.apply(Commands.lightWeights(model.state));
              }
              await _use(id, time);
            }, first: false),
          ],
        ),
        Disclosed(
          open: _allPrograms,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.xxl),
            child: ProgramPicker(state.programId, choose),
          ),
        ),
      ],
    );
  }

  Widget _startingWeights(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = model.state;
    void next() => _next(OnboardingStep.startingWeights);
    final level = Level.of(model.prefs.level) ?? Level.regular;
    final open = level.fiveRmsFirst || _knowFiveRms;
    final typed = typedFiveRms(_fiveRms, programLifts(state));
    final light = PillButton(
      open ? 'Skip' : 'Continue',
      () async {
        final st = model.state;
        await model.apply(st.started ? const [] : Commands.setupLight(st));
        next();
      },
      primary: !open,
      writes: true,
    );
    if (state.started) {
      return StepFrame(
        title: 'Starting weights',
        actions: [PillButton('Continue', next, primary: true)],
        children: [
          Group(
            children: [
              for (final (i, lift) in Lift.values.indexed)
                GroupRow(
                  first: i == 0,
                  children: [
                    Expanded(child: Txt(lift.label, TextStyles.body)),
                    Txt(
                      switch (state.fiveRm[lift.id]) {
                        final w? => '$w lb',
                        null => '',
                      },
                      TextStyles.tabularOf(TextStyles.body),
                      color: p.fg2,
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
    }
    return StepFrame(
      title: 'Starting weights',
      actions: open
          ? [
              light,
              PillButton(
                'Continue',
                () async {
                  final st = model.state;
                  await model.apply(
                    st.started ? const [] : Commands.startProgram(st, typed!),
                  );
                  next();
                },
                primary: true,
                enabled: typed?.isNotEmpty ?? false,
                writes: true,
              ),
            ]
          : [light],
      children: open
          ? [
              FiveRmRows(
                values: _fiveRms,
                state: state,
                onChanged: (lift, v) => setState(() => _fiveRms[lift] = v),
              ),
              if (typed == null) const GroupFooter(fiveRmRange),
            ]
          : [
              FirstWeights(state),
              const SizedBox(height: Space.xxl),
              Group(
                children: [
                  GroupRow(
                    first: true,
                    onTap: () => setState(() => _knowFiveRms = true),
                    children: [
                      Expanded(
                        child: Txt(
                          'I know my 5RMs',
                          TextStyles.body,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
    );
  }

  Widget _finish(BuildContext context) {
    void finish(bool start) {
      _next(OnboardingStep.finish);
      if (start && flow.step == null) widget.onStart?.call();
    }

    final state = model.state;
    final day = state.nextDay;
    return StepFrame(
      title: day.title,
      actions: [
        PillButton('Later', () => finish(false)),
        PillButton('Start first workout', () => finish(true), primary: true),
      ],
      children: [FirstWeights(state, day: day)],
    );
  }
}

/// A step's choices, one large tile a row with room between them.
class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);

  final List<VisualTile> tiles;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: tiles,
  );
}

/// One step's screen: its question as a heading, its controls, and its
/// [actions] in the bottom bar; [why], where a screen has one, under the
/// heading.
class StepFrame extends StatelessWidget {
  const StepFrame({
    super.key,
    required this.title,
    this.why,
    required this.actions,
    required this.children,
  });

  final String title;
  final String? why;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PageFrame(
    bottom: BottomBar(children: actions),
    children: [
      const SizedBox(height: Space.sm),
      Semantics(header: true, child: Txt(title, TextStyles.largeTitle)),
      if (why case final why?) ...[
        const SizedBox(height: Space.sm),
        Txt(why, TextStyles.body, color: RepsilonTheme.of(context).fg2),
      ],
      const SizedBox(height: Space.xxl),
      ...children,
    ],
  );
}

/// A short pill per step: those done and the current one in the accent,
/// the rest a track. It reads as one node, "Step N of 8".
class StepMeter extends StatelessWidget {
  const StepMeter(this.step, {super.key});

  final OnboardingStep step;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final steps = Onboarding.steps;
    final at = steps.indexOf(step);
    return Semantics(
      container: true,
      label: 'Step ${at + 1} of ${steps.length}',
      child: ExcludeSemantics(
        child: Row(
          spacing: Space.xs,
          children: [
            for (final (i, _) in steps.indexed)
              Expanded(
                child: Container(
                  height: 4,
                  decoration: ShapeDecoration(
                    color: i <= at ? p.accent : p.fill,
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

/// A plain accent link on its own line, at least a touch target tall. One
/// that is a choice has [selected], led by a check when true.
class TextLink extends StatelessWidget {
  const TextLink(this.text, this.onTap, {super.key, this.selected});

  final String text;
  final VoidCallback onTap;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final accent = RepsilonTheme.of(context).accent;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Pressable(
        onTap: () {
          if (selected == false) Haptics.selectionClick();
          onTap();
        },
        selected: selected,
        hit: Sizes.touchTarget,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.touchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: Space.xs,
              children: [
                if (selected == true) GlyphIcon(Glyph.check, color: accent),
                Txt(text, TextStyles.body, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [time]'s days and hours a week, the same for every goal: each plan of
/// [aim] at [time] fits them ([planFor]).
String timeLine(AppState state, Aim? aim, WeekTime time) => time.line;

/// The muscle groups [day] trains, in [MuscleGroup] order.
List<MuscleGroup> dayGroups(AppState state, Program program, ProgramDay day) {
  final groups = {
    for (final s in state.slots(program, day))
      for (final m in state.builtins.targets(s.ex)?.primary ?? const [])
        MuscleGroup.ofMuscle(m),
  };
  return [
    for (final g in MuscleGroup.values)
      if (groups.contains(g)) g,
  ];
}

/// [program]'s workouts in the order they run, each with its figure and
/// the muscles it trains.
class WeekDays extends StatelessWidget {
  const WeekDays(this.state, this.program, {super.key});

  final AppState state;
  final Program program;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        for (final (i, day) in program.days.indexed)
          GroupRow(
            first: i == 0,
            children: [
              ExcludeSemantics(
                child: Stack(
                  children: [
                    GlyphIcon(
                      Glyph.body,
                      color: p.muscle,
                      size: Sizes.tileGlyph,
                    ),
                    GlyphIcon(
                      DayFocus.of(day, state.builtins).glyph,
                      color: p.accent,
                      size: Sizes.tileGlyph,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Space.xs,
                  children: [
                    Txt(day.title, TextStyles.body),
                    Wrap(
                      spacing: Space.xs,
                      runSpacing: Space.xs,
                      children: [
                        for (final g in dayGroups(state, program, day))
                          Tag(g.label),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// A solid small-radius label that is not a control (DESIGN rule 8's shape).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.xs,
        ),
        child: Txt(text, TextStyles.footnote, color: p.fg2),
      ),
    );
  }
}

/// The weights [day] starts at with no 5RM typed (`Commands.firstWeight`):
/// each exercise and its first weight, or its kept weight once started.
class FirstWeights extends StatelessWidget {
  const FirstWeights(this.state, {super.key, this.day});

  final AppState state;
  final ProgramDay? day;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final program = state.program;
    final d = day ?? program.days.first;
    final slots = state.slots(program, d);
    return Group(
      children: [
        for (final (i, s) in slots.indexed)
          GroupRow(
            first: i == 0,
            children: [
              Expanded(child: Txt(state.name(s.ex), TextStyles.body)),
              Txt(
                switch (Commands.firstWeight(state.builtins, s.ex)) {
                  0 => 'Body weight',
                  final w => '$w lb',
                },
                TextStyles.tabularOf(TextStyles.body),
                color: p.fg2,
              ),
            ],
          ),
      ],
    );
  }
}

/// "Have a log already?": sign in to restore a backup, or restore the sync
/// folder's log; either restored log ends the setup.
class _AccountStep extends StatefulWidget {
  const _AccountStep({
    required this.model,
    required this.account,
    required this.onNext,
    required this.onRestored,
    this.loadPlayData,
  });

  final AppModel model;
  final AccountModel account;
  final VoidCallback onNext;
  final VoidCallback onRestored;
  final Future<bool> Function()? loadPlayData;

  @override
  State<_AccountStep> createState() => _AccountStepState();
}

class _AccountStepState extends State<_AccountStep> {
  var _asked = false;
  var _restoring = false;

  @override
  void initState() {
    super.initState();
    widget.model.addListener(_restored);
  }

  @override
  void dispose() {
    widget.model.removeListener(_restored);
    scheduleMicrotask(widget.account.clearNotice);
    super.dispose();
  }

  void _restored() {
    if (_restoring && widget.model.state.started) {
      _restoring = false;
      widget.onRestored();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final model = widget.model;
    final ui = widget.account.ui;
    final started = model.state.started;
    final reading = model.restoring;
    final said = _asked ? model.notice : null;
    Widget link(String text, VoidCallback onTap) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: Pressable(
        onTap: onTap,
        enabled: !reading,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs),
            child: Align(
              widthFactor: 1,
              child: Txt(text, TextStyles.body, color: p.accent),
            ),
          ),
        ),
      ),
    );
    return StepFrame(
      title: 'Have a log already?',
      actions: accountStepActions(
        ui: ui,
        started: started,
        onNext: widget.onNext,
        onSignIn: widget.account.signIn,
        onRestore: () {
          _restoring = true;
          widget.account.restore();
        },
        reading: reading,
      ),
      children: [
        AccountStepRows(ui: ui, started: started),
        if (!started && hasSyncFolder) ...[
          const SizedBox(height: Space.xxl),
          link('Restore from a sync folder', () {
            setState(() => _asked = _restoring = true);
            model.restore();
          }),
          if (reading && model.folderName != null)
            Txt(
              'Restoring from ${model.folderName}.',
              TextStyles.footnote,
              color: p.fg2,
            ),
          if (said != null && !reading)
            Txt(
              said,
              TextStyles.footnote,
              color: model.restoreFailed ? p.red : p.fg2,
            ),
        ],
        if (widget.loadPlayData case final load? when !started) ...[
          const SizedBox(height: Space.xxl),
          link('Load play data', () {
            _restoring = true;
            load();
          }),
        ],
      ],
    );
  }
}
