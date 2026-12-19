import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../account/account_model.dart';
import '../account/account_rows.dart';
import '../app/app_model.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../platform/features.dart';
import '../settings/prefs.dart';
import '../settings_ui/day_planner.dart';
import '../settings_ui/program_builder.dart';
import '../settings_ui/rows.dart';
import '../settings_ui/settings_nav.dart';
import '../settings_ui/setup_screen.dart';
import '../ui/components.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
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
  late final _draft = SetupDraft(model.prefs);
  var _sheetOpen = false;
  ShowSheet? _show;
  var _finishing = false;

  Onboarding get flow => widget.flow;
  AppModel get model => widget.nav.model;
  Place get _place => placeOf(model.prefs.place);

  /// The log as the setup would leave it: the setup's own lines after it.
  AppState get _base => _draft.over(model.state);

  @override
  void initState() {
    super.initState();
    widget.nav.refreshAllowed();
    flow.screens = (step) =>
        step == OnboardingStep.place && placeOf(model.prefs.place).home ? 2 : 1;
  }

  @override
  void dispose() {
    flow.screens = (_) => 1;
    _draft.dispose();
    super.dispose();
  }

  void _next(OnboardingStep from, {bool skipped = false, String? answer}) {
    if (flow.step != from) return;
    flow.next(from, sub: flow.sub, skipped: skipped, answer: answer);
    if (flow.step == null) widget.onDone();
  }

  void _leave() => _show?.call((_) => _leaveSheet());

  Widget _leaveSheet() {
    final prefs = model.prefs;
    final kept = [
      ?Level.of(prefs.level)?.label,
      ?switch (prefs.bodyGoal) {
        Aim.none => 'No goal',
        final g => Aim.of(g)?.label,
      },
      ?WeekTime.of(prefs.weekTime)?.label,
      ?switch (prefs.place) {
        null => null,
        _ => _place.label,
      },
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(
          'Leave setup?',
          body: kept.isEmpty ? null : 'Kept: ${kept.join(', ')}',
        ),
        CancelOr('Leave', () => _show?.call(null), () {
          _show?.call(null);
          flow.leave();
          widget.onDone();
        }),
      ],
    );
  }

  void _restored() {
    _draft.clear();
    flow.end('restored');
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([flow, model, widget.account, _draft]),
    builder: (context, _) {
      final step = flow.step;
      if (step == null) return const SizedBox.expand();
      final p = RepsilonTheme.of(context);
      final sign = flow.forward ? 1.0 : -1.0;
      final at = PageStorageKey((step, flow.sub));
      final page = KeyedSubtree(key: at, child: _step(context, step));
      final first = step == Onboarding.steps.first && flow.sub == 0;
      return PopScope(
        canPop: first && !_sheetOpen,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          _sheetOpen ? _show?.call(null) : flow.back();
        },
        child: SheetHost(
          onOpen: (open) => setState(() => _sheetOpen = open),
          builder: (context, show) {
            _show = show;
            return ColoredBox(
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
                ],
              ),
            );
          },
        ),
      );
    },
  );

  static const _slide = Duration(milliseconds: 300);

  Widget _step(BuildContext context, OnboardingStep step) {
    final prefs = model.prefs;
    Widget go({bool enabled = true, String? answer}) => PillButton(
      'Continue',
      () => _next(step, answer: answer),
      primary: true,
      enabled: enabled,
    );
    return switch (step) {
      OnboardingStep.account => _AccountStep(
        model: model,
        account: widget.account,
        onNext: (skipped, answer) =>
            _next(step, skipped: skipped, answer: answer),
        onRestored: _restored,
        loadPlayData: widget.loadPlayData,
      ),
      OnboardingStep.level => StepFrame(
        title: 'Your level',
        actions: [
          go(enabled: Level.of(prefs.level) != null, answer: prefs.level),
        ],
        children: [
          _Tiles([
            for (final l in Level.values)
              VisualTile(
                label: '${l.label} · Lv ${l.lv}',
                detail: l.meaning,
                selected: l.name == prefs.level,
                beside: true,
                onTap: () {
                  model.changeSettings((p) => p.level = l.name);
                  _choosePlan();
                },
                picture: ChoicePicture.level(l, on: l.name == prefs.level),
              ),
          ]),
        ],
      ),
      OnboardingStep.goals => _goal(go),
      OnboardingStep.time => _time(go),
      OnboardingStep.place => _placeStep(go),
      OnboardingStep.program => _program(context),
    };
  }

  /// Puts the suggested program for the goal and time in use in the
  /// setup's own log, once a time is chosen.
  void _choosePlan() {
    final time = WeekTime.of(model.prefs.weekTime);
    if (time == null) return;
    _use(_plan(time).program, time);
  }

  /// The plan suggested for the level, goal and place answered, at [time].
  WeekPlan _plan(WeekTime time) => planFor(
    Level.of(model.prefs.level),
    Aim.of(model.prefs.bodyGoal),
    time,
    _place,
  );

  /// Puts program [id] in the setup's own log for [time]'s week: at the
  /// plan's workouts a week where it is the plan's program, else at those
  /// that fit [time] beside the plan's cardio ([daysFor]); the cardio goal
  /// becomes the plan's cardio minutes.
  void _use(String id, WeekTime time) {
    final st = _base;
    final plan = _plan(time);
    _draft.apply(Commands.chooseLight(st, id, perWeek: _perWeek(id, time)));
    model.changeSettings(
      (p) => p.cardioGoalMin = plan.cardioDays > 0
          ? cardioMinutes(plan)
          : Prefs.cardioGoalDefault,
    );
  }

  /// The workouts a week program [id] runs at in [time]'s week: the plan's
  /// where it is the plan's program, else those that fit beside the plan's
  /// cardio ([daysFor]).
  int _perWeek(String id, WeekTime time) {
    final plan = _plan(time);
    return id == plan.program
        ? plan.perWeek
        : daysFor(_base, _base.programOf(id), time, plan);
  }

  Widget _goal(Widget Function({bool enabled, String? answer}) go) {
    final goal = model.prefs.bodyGoal;
    final aim = Aim.of(goal);
    return StepFrame(
      title: 'Your goal',
      actions: [go(enabled: goal != null, answer: goal)],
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

  Widget _time(Widget Function({bool enabled, String? answer}) go) {
    final prefs = model.prefs;
    final aim = Aim.of(prefs.bodyGoal);
    final time = WeekTime.of(prefs.weekTime);
    return StepFrame(
      title: 'Time a week',
      actions: [go(enabled: time != null, answer: prefs.weekTime)],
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

  /// Where do you train: Gym or Home, then at home what is there, as the
  /// program builder asks (ADR 82).
  Widget _placeStep(Widget Function({bool enabled, String? answer}) go) {
    final saved = model.prefs.place;
    final place = _place;
    void set(Place p) {
      model.changeSettings((s) => s.place = p.name);
      _choosePlan();
    }

    VisualTile tile(String label, Glyph glyph, bool on, VoidCallback onTap) =>
        VisualTile(
          label: label,
          selected: on,
          beside: true,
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
    if (flow.sub == 1) {
      return StepFrame(
        title: 'What do you have at home?',
        actions: [go(answer: place.name)],
        children: [
          _Tiles([
            for (final pl in Place.values)
              if (pl.home) tile(pl.label, pl.glyph, place == pl, () => set(pl)),
          ]),
        ],
      );
    }
    return StepFrame(
      title: 'Where do you train?',
      actions: [go(enabled: saved != null, answer: place.name)],
      children: [
        _Tiles([
          tile(
            'Gym',
            Glyph.dumbbell,
            saved != null && !place.home,
            () => set(Place.gym),
          ),
          tile('Home', Glyph.house, place.home, () {
            if (!place.home) set(Place.bodyweight);
          }),
        ]),
      ],
    );
  }

  Widget _program(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final base = _base;
    final place = _place;
    final fit = fitPlace(base, place);
    final state = fold(base, fit.events);
    final aim = Aim.of(model.prefs.bodyGoal);
    final time = WeekTime.of(model.prefs.weekTime) ?? WeekTime.normal;
    final plan = _plan(time);
    final suggested = [plan.program, otherProgram(aim, plan, place)];
    final rows = <Program>[
      ...base.customPrograms.values,
      for (final id in suggested) Programs.of(id),
      if (!base.program.custom && !suggested.contains(base.programId))
        base.program,
    ];
    final shown = state.program;
    final perWeek = state.workoutsAWeek;
    return StepFrame(
      title: 'Your plan',
      actions: [
        PillButton('Later', () => _finish(false), writes: true),
        PillButton(
          'Start first workout',
          () => _finish(true),
          primary: true,
          writes: true,
        ),
      ],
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
        PlanWeek(
          state,
          weightOf: (s) => _draft.weightOf(state, s),
          swapped: fit.swapped,
          female: model.prefs.bodyFemale,
          onWeight: () => _weights(context),
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            PageRow(
              'Change workouts',
              () => _days(context),
              first: true,
              glyph: Glyph.calendar,
            ),
            PageRow(
              'Starting weights',
              () => _weights(context),
              first: false,
              glyph: Glyph.weight,
            ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            for (final (i, prog) in rows.indexed)
              CheckRow(
                prog.name,
                prog.id == base.programId,
                () => _use(prog.id, time),
                first: i == 0,
                picture: DayStrip(
                  prog,
                  perWeek: prog.id == base.programId
                      ? state.workoutsAWeek
                      : _perWeek(prog.id, time),
                  builtins: state.builtins,
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            PageRow(
              'See other programs',
              () => _show?.call((_) => _allPrograms()),
              first: true,
            ),
            AddRow('Build your own', () => _build(context), first: false),
          ],
        ),
      ],
    );
  }

  /// Every program once, the user's own first; a pick puts it in use and
  /// closes the sheet.
  Widget _allPrograms() {
    final base = _base;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        const SheetTitle('Programs'),
        Group(
          children: [
            for (final (i, prog) in [
              ...base.customPrograms.values,
              ...Programs.all,
            ].indexed)
              CheckRow(
                prog.name,
                prog.id == base.programId,
                () {
                  _use(
                    prog.id,
                    WeekTime.of(model.prefs.weekTime) ?? WeekTime.normal,
                  );
                  _show?.call(null);
                },
                first: i == 0,
                picture: DayStrip(
                  prog,
                  perWeek: prog.id == base.programId
                      ? base.workoutsAWeek
                      : _perWeek(
                          prog.id,
                          WeekTime.of(model.prefs.weekTime) ?? WeekTime.normal,
                        ),
                  builtins: base.builtins,
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _screen(String screen, StepMark mark, {int? sub}) => flow.log.add(
    OnboardingStep.program,
    mark,
    model.prefs,
    screen: screen,
    sub: sub,
  );

  /// Change workouts: Your plan's workouts on the program builder's
  /// screens; a change keeps the workouts as a program of the user's own.
  Future<void> _days(BuildContext context) {
    final base = _base;
    final fit = fitPlace(base, _place);
    final state = fold(base, fit.events);
    final program = state.program;
    final planner = DayPlanner(
      () => state,
      state.customPrograms[program.id] ?? programDraft(state, program.id),
      gear: {..._place.gear},
      focus: _place.focus,
      home: _place.home,
      level: Level.of(model.prefs.level) == Level.hacker
          ? DayLevel.hacker
          : DayLevel.regular,
    );
    return widget.nav.push(
      context,
      (_) => WorkoutsPage(
        planner: planner,
        female: model.prefs.bodyFemale,
        onShown: (i) => _screen('Days', StepMark.shown, sub: i),
        onDone: (days) {
          final kept = _keepDays(state, days);
          _draft.apply(kept.isEmpty ? const [] : [...fit.events, ...kept]);
          _screen('Days', kept.isEmpty ? StepMark.back : StepMark.finished);
        },
      ),
    );
  }

  /// The lines that put [days] in use when they differ from [state]'s
  /// program's: a preset becomes a program of the user's own, and one of
  /// their own is saved in place.
  List<Event> _keepDays(AppState state, List<ProgramDay> days) {
    List<List<String>> exercises(Iterable<ProgramDay> days) => [
      for (final d in days) [for (final s in d.slots) s.ex],
    ];
    final program = state.program;
    final shown = [
      for (final d in program.days)
        ProgramDay(d.id, d.title, state.slots(program, d)),
    ];
    if (exercises(days).toString() == exercises(shown).toString()) {
      return const [];
    }
    final own = state.customPrograms[program.id];
    return keepingWeek(
      state,
      Commands.saveProgram(
        state,
        Program(
          own?.id ?? '',
          own?.name ?? myName(program),
          days,
          own?.from ?? program.id,
        ),
        use: true,
      ),
    );
  }

  /// The starting weights editor over the plan as it stands.
  Future<void> _weights(BuildContext context) {
    _screen('StartingWeights', StepMark.shown);
    return widget.nav.push(
      context,
      (_) => ListenableBuilder(
        listenable: Listenable.merge([model, _draft]),
        builder: (context, _) {
          final base = _base;
          return StartingWeightsPage(
            state: fold(base, fitPlace(base, _place).events),
            draft: _draft,
            step: plateStep(model.prefs.plates),
            fiveRmsFirst:
                (Level.of(model.prefs.level) ?? Level.regular).fiveRmsFirst,
            onDone: () => _screen('StartingWeights', StepMark.finished),
          );
        },
      ),
    );
  }

  /// Build your own: the builder at its review, filled from the setup's
  /// answers; a program built is put in use in the setup's own log.
  Future<void> _build(BuildContext context) async {
    final time = WeekTime.of(model.prefs.weekTime) ?? WeekTime.normal;
    var built = false;
    _screen('Build', StepMark.shown);
    await widget.nav.push(
      context,
      (_) => ProgramBuilder(
        nav: widget.nav,
        draft: const Program('', '', []),
        start: BuildStep.review,
        place: _place,
        count: _plan(time).perWeek,
        onBuilt: (program) {
          built = true;
          _draft.apply(Commands.saveProgram(_base, program, use: true));
          _use(_base.programId, time);
        },
      ),
    );
    _screen('Build', built ? StepMark.finished : StepMark.discarded);
  }

  /// Your plan's Start first workout and Later: the setup's own lines, the
  /// program fitted to the place and started at the weights shown, written
  /// to the log at once; then the setup is over.
  Future<void> _finish(bool start) async {
    if (flow.step != OnboardingStep.program || _finishing) return;
    _finishing = true;
    final base = _base;
    await model.apply([..._draft.events, ..._draft.finish(base, _place)]);
    _draft.clear();
    model.prefs.firstMonth = model.now().date.toString();
    _finishing = false;
    _next(OnboardingStep.program, answer: start ? 'start' : 'later');
    if (start && flow.step == null) widget.onStart?.call();
  }
}

/// The weight a plate stepper moves by: two of the smallest plate on hand.
int plateStep(Plates plates) => max(
  5,
  (2 *
          (Plates.sizes.reversed
                  .where((s) => (plates.pairs[s] ?? 0) > 0)
                  .firstOrNull ??
              2.5))
      .round(),
);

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

/// [state]'s program's workouts in the order they run: each with a small
/// body map of the muscles it trains, front or rear as more of them show,
/// its muscle chips, and each exercise with the weight it starts at
/// ([weightOf]), a tap on which runs [onWeight]. An exercise swapped in for
/// the place's equipment ([swapped]) says which one it replaced.
class PlanWeek extends StatelessWidget {
  const PlanWeek(
    this.state, {
    super.key,
    required this.weightOf,
    required this.onWeight,
    this.swapped = const {},
    this.female = false,
  });

  final AppState state;
  final int Function(Slot slot) weightOf;
  final VoidCallback onWeight;
  final Map<(String, String), String> swapped;
  final bool female;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final program = state.program;
    final g = female ? 'f' : 'm';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupHeader(
              program.days.length == program.workoutsAWeek
                  ? 'Each week'
                  : 'All ${program.days.length} workouts',
            ),
            MuscleCounts(
              muscleCounts(state.builtins, [
                for (final day in program.days)
                  for (final s in state.slots(program, day)) s.ex,
              ]),
            ),
          ],
        ),
        for (final day in program.days)
          Group(
            children: [
              () {
                final slots = state.slots(program, day);
                final lit = {
                  for (final s in slots)
                    ...?state.builtins.targets(s.ex)?.primary,
                };
                int shows(String view) => bodyViews[view]!.parts
                    .where((part) => lit.contains(part.$1))
                    .map((part) => part.$1)
                    .toSet()
                    .length;
                return GroupRow(
                  first: true,
                  children: [
                    SizedBox(
                      width: _mapWidth,
                      child: MuscleMap(
                        levels: {for (final m in lit) m: 1.0},
                        female: female,
                        label: 'Body map',
                        height: _mapWidth * 2,
                        only: shows('${g}f') >= shows('${g}b'),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Space.xs,
                        children: [
                          Txt(day.title, TextStyles.headline),
                          MuscleCounts(
                            muscleCounts(state.builtins, [
                              for (final s in slots) s.ex,
                            ]),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }(),
              for (final s in state.slots(program, day))
                GroupRow(
                  first: false,
                  onTap: onWeight,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(state.name(s.ex), TextStyles.body),
                          if (swapped[(day.id, s.ex)] case final from?)
                            Txt(
                              'In place of ${state.name(from)}',
                              TextStyles.footnote,
                              color: p.fg2,
                            ),
                          if (state
                                  .slots(program, day)
                                  .where((o) => o.ex == s.ex)
                                  .length >
                              1)
                            Txt(
                              state.exercise(s).scheme.display,
                              TextStyles.footnote,
                              color: p.fg2,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Txt(
                      switch (weightOf(s)) {
                        0 => 'Body weight',
                        final w => '$w lb',
                      },
                      TextStyles.tabularOf(TextStyles.body),
                      color: p.accent,
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  static const _mapWidth = 40.0;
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
  final void Function(bool skipped, String? answer) onNext;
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
        onNext: () => widget.onNext(false, 'signedIn'),
        onSkip: () => widget.onNext(true, null),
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

/// Change workouts: [planner]'s screens one at a time, each shown once to
/// [onShown]; Back from the first and Done on the last hand the workouts to
/// [onDone] and close.
class WorkoutsPage extends StatefulWidget {
  const WorkoutsPage({
    super.key,
    required this.planner,
    required this.onShown,
    required this.onDone,
    this.female = false,
  });

  final DayPlanner planner;
  final ValueChanged<int> onShown;
  final ValueChanged<List<ProgramDay>> onDone;
  final bool female;

  @override
  State<WorkoutsPage> createState() => _WorkoutsPageState();
}

class _WorkoutsPageState extends State<WorkoutsPage> {
  var _at = 0;
  var _closed = false;

  @override
  void initState() {
    super.initState();
    widget.onShown(0);
  }

  @override
  void dispose() {
    widget.planner.dispose();
    super.dispose();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    widget.onDone(widget.planner.days);
    Navigator.of(context).pop();
  }

  void _move(int by) {
    final to = _at + by;
    if (to < 0 || to >= widget.planner.screens.length) return _close();
    setState(() => _at = to);
    widget.onShown(to);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.planner,
    builder: (context, _) {
      final p = RepsilonTheme.of(context);
      final screens = widget.planner.screens;
      final at = screens[_at.clamp(0, screens.length - 1)];
      final last = _at >= screens.length - 1;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _move(-1);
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
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  Glyph.chevronLeft,
                  'Back',
                  () => _move(-1),
                  hit: Sizes.touchTarget,
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: KeyedSubtree(
                    key: PageStorageKey(at),
                    child: DayPage(
                      widget.planner,
                      at,
                      female: widget.female,
                      bottom: BottomBar(
                        children: [
                          PillButton(
                            last ? 'Done' : 'Continue',
                            () => _move(1),
                            primary: true,
                            enabled: widget.planner.ready(at),
                          ),
                        ],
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
  );
}

/// The starting weights editor: every exercise of [state]'s program once,
/// at the weight it starts at, a stepper moving it by [step]; "I know my
/// 5RMs" opens the 5RM rows, which fill the lifts' exercises. Nothing in it
/// is needed to start. Every change is kept in [draft] at once.
class StartingWeightsPage extends StatefulWidget {
  const StartingWeightsPage({
    super.key,
    required this.state,
    required this.draft,
    required this.step,
    required this.onDone,
    this.fiveRmsFirst = false,
  });

  final AppState state;
  final SetupDraft draft;
  final int step;
  final VoidCallback onDone;
  final bool fiveRmsFirst;

  @override
  State<StartingWeightsPage> createState() => _StartingWeightsPageState();
}

class _StartingWeightsPageState extends State<StartingWeightsPage> {
  late var _fiveRms = widget.fiveRmsFirst || widget.draft.fiveRms.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final draft = widget.draft;
    final program = state.program;
    final slots = <String, Slot>{};
    for (final d in program.days) {
      for (final s in state.slots(program, d)) {
        if (s.plan case MaxPlan(top: false)) continue;
        slots.putIfAbsent(
          Commands.weightKey(s.ex, state.exercise(s).tier),
          () => s,
        );
      }
    }
    final twice = {
      for (final s in slots.values)
        if (slots.values.where((o) => o.ex == s.ex).length > 1) s.ex,
    };
    final typed = typedFiveRms(draft.fiveRms, programLifts(state));
    final rows = Group(
      children: [
        for (final (i, MapEntry(key: key, value: s)) in slots.entries.indexed)
          () {
            final w = draft.weightOf(state, s);
            final name = twice.contains(s.ex)
                ? '${state.name(s.ex)} '
                      '${state.exercise(s).tier.label}'
                : state.name(s.ex);
            return StepRow(
              name,
              w == 0 ? 'Body weight' : '$w lb',
              first: i == 0,
              valueWidth: 96,
              less: 'Lighter $name',
              more: 'Heavier $name',
              onLess: () => draft.setWeight(key, max(0, w - widget.step)),
              onMore: () => draft.setWeight(key, w + widget.step),
            );
          }(),
      ],
    );
    final fiveRm = [
      if (!_fiveRms)
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: () => setState(() => _fiveRms = true),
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
        )
      else ...[
        FiveRmRows(
          values: draft.fiveRms,
          state: state,
          onChanged: (lift, v) {
            for (final key in slots.keys) {
              if (slots[key]!.ex == lift.id) {
                draft.weights.remove(key);
              }
            }
            draft.setFiveRm(lift, v);
          },
        ),
        if (typed == null) const GroupFooter(fiveRmRange),
      ],
    ];
    return ColoredBox(
      color: p.bg,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          Container(
            height: Sizes.row,
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
            alignment: AlignmentDirectional.centerStart,
            child: IconButton(
              Glyph.chevronLeft,
              'Back',
              () => Navigator.of(context).maybePop(),
              hit: Sizes.touchTarget,
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: StepFrame(
                title: 'Starting weights',
                actions: [
                  PillButton('Done', () {
                    widget.onDone();
                    Navigator.of(context).pop();
                  }, primary: true),
                ],
                children: widget.fiveRmsFirst
                    ? [...fiveRm, const SizedBox(height: Space.xxl), rows]
                    : [rows, const SizedBox(height: Space.xxl), ...fiveRm],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Home's "Finish setup" card for a setup left part way: a row that opens
/// it on the step it was left on ([onOpen]), and Not now ([onClose]).
class FinishSetupCard extends StatelessWidget {
  const FinishSetupCard({
    super.key,
    required this.onOpen,
    required this.onClose,
  });

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Setup'),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: onOpen,
              children: [
                Expanded(child: Txt('Finish setup', TextStyles.body)),
                GlyphIcon(Glyph.chevronRight, color: p.fg3),
              ],
            ),
            GroupRow(
              first: false,
              onTap: onClose,
              children: [
                Expanded(
                  child: Txt('Not now', TextStyles.body, color: p.accent),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
