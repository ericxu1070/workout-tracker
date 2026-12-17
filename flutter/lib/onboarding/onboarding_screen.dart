import 'dart:async';

import 'package:flutter/widgets.dart';

import '../account/account_model.dart';
import '../account/account_rows.dart';
import '../app/app_model.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../form_ui/form_view.dart' show FormView;
import '../log/body_weight.dart';
import '../log/commands.dart';
import '../platform/features.dart';
import '../settings_ui/body_goal.dart';
import '../settings_ui/rows.dart';
import '../settings_ui/settings_nav.dart';
import '../settings_ui/settings_screen.dart';
import '../settings_ui/setup_screen.dart';
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'onboarding.dart';

/// The first-run setup, one question a screen, as `OnboardingScreen` in
/// `ui/Onboarding.kt`. Each step writes through the same code its Settings
/// control does the moment it is answered, so Back finds the answer kept
/// and leaving keeps every answer given. [onDone] runs once it is finished
/// or left.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.flow,
    required this.nav,
    required this.account,
    required this.onDone,
    this.loadPlayData,
  });

  final Onboarding flow;
  final SettingsNav nav;
  final AccountModel account;
  final VoidCallback onDone;
  final Future<bool> Function()? loadPlayData;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _fiveRms = <Lift, String>{};
  var _allPrograms = false;

  Onboarding get flow => widget.flow;
  AppModel get model => widget.nav.model;

  @override
  void initState() {
    super.initState();
    widget.nav.refreshAllowed();
  }

  void _next(OnboardingStep from) {
    if (flow.step != from) return;
    flow.next(from);
    if (flow.step == null) widget.onDone();
  }

  void _leave() {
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
      final page = KeyedSubtree(
        key: ValueKey(step),
        child: _step(context, step),
      );
      return PopScope(
        canPop: step == Onboarding.steps.first,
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
                      dimension: Sizes.iconButton,
                      child: step != Onboarding.steps.first
                          ? IconButton(Glyph.chevronLeft, 'Back', flow.back)
                          : null,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: StepMeter(step),
                      ),
                    ),
                    IconButton(Glyph.x, 'Leave setup', _leave),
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
                              final shown = child.key == ValueKey(step);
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
    final p = RepsilonTheme.of(context);
    final prefs = model.prefs;
    final today = model.now().date;
    final nav = widget.nav;
    Widget go([String text = 'Continue']) =>
        PillButton(text, () => _next(step), primary: true);
    return switch (step) {
      OnboardingStep.account => _AccountStep(
        model: model,
        account: widget.account,
        onNext: () => _next(step),
        onRestored: _leave,
        loadPlayData: widget.loadPlayData,
      ),
      OnboardingStep.program => _program(context, go()),
      OnboardingStep.startingWeights => _startingWeights(p),
      OnboardingStep.body => StepFrame(
        title: 'Your body',
        why: 'Your exercise figure, and who you are compared with.',
        actions: [go()],
        children: [
          Container(
            height: 280,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.elevated,
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: FormView('squat', still: Motion.on(context) ? null : 0),
          ),
          const GroupHeader('Gender'),
          Segmented(
            const ['Male', 'Female'],
            prefs.bodyFemale ? 1 : 0,
            (i) => model.changeSettings((p) => p.bodyFemale = i == 1),
          ),
          const GroupHeader('Build'),
          Segmented(
            [for (final (_, name) in _builds) name],
            _builds.indexWhere((b) => b.$1 == prefs.bodyBuild).clamp(0, 2),
            (i) => model.changeSettings((p) => p.bodyBuild = _builds[i].$1),
          ),
          const SizedBox(height: Space.xxl),
          Group(
            children: birthYearRows(
              birthYear: prefs.birthYear,
              today: today,
              first: true,
              onBirthYear: (y) => model.changeSettings((p) => p.birthYear = y),
              accent: p.accent,
            ),
          ),
          const GroupFooter(
            'Optional: compares your lifts with lifters your age.',
          ),
        ],
      ),
      OnboardingStep.bodyWeight => _BodyWeightStep(
        model: model,
        onNext: () => _next(step),
      ),
      OnboardingStep.goals => StepFrame(
        title: 'Goals',
        why: 'What you train for.',
        actions: [go()],
        children: [
          BodyGoalTiles(prefs.bodyGoal, (g) {
            model.changeSettings((p) => p.bodyGoal = g);
            if (!model.state.started) {
              model.apply(
                Commands.chooseProgram(
                  model.state,
                  BodyGoal.suggested(g).first,
                ),
              );
            }
          }),
          const SizedBox(height: Space.xxl),
          GoalRows(
            cardioGoalMin: prefs.cardioGoalMin,
            onCardioGoal: (v) =>
                model.changeSettings((p) => p.cardioGoalMin = v),
            waterGoalMl: nav.waterGoalMl,
            onWaterGoal: nav.setWaterGoal,
          ),
          const GroupFooter(
            'The water goal follows your body weight and activity until you change it.',
          ),
        ],
      ),
      OnboardingStep.reminders => StepFrame(
        title: 'Reminders',
        why: 'A notification when it is time.',
        actions: [go('Finish setup')],
        children: [
          ValueListenableBuilder(
            valueListenable: nav.allowed,
            builder: (context, allowed, _) => ReminderRows(
              prefs: prefs,
              allowed: allowed,
              onReminder: nav.reminder,
              onTime: (set, minutes) => nav.time(context, set, minutes),
              onAllow: nav.allowNotifications,
            ),
          ),
          const GroupFooter('Turning one on asks to allow notifications.'),
        ],
      ),
    };
  }

  static const _builds = [
    ('athletic', 'Athletic'),
    ('bodybuilder', 'Bodybuilder'),
    ('normal', 'Normal'),
  ];

  Widget _program(BuildContext context, Widget go) {
    final p = RepsilonTheme.of(context);
    final state = model.state;
    final goal = BodyGoal.of(model.prefs.bodyGoal);
    void choose(String id) =>
        model.apply(Commands.chooseLight(model.state, id));
    final rows = [
      for (final s in state.customPrograms.values) (s, 'Your own program'),
      for (final id in BodyGoal.suggested(goal?.name))
        (Programs.of(id), programReasons[id]),
    ];
    return StepFrame(
      title: 'Program',
      why: goal == null
          ? 'Two good places to start.'
          : 'Suggested for your goal: ${goal.label.toLowerCase()}.',
      actions: [go],
      children: [
        Group(
          children: [
            for (final (i, (prog, why)) in rows.indexed)
              CheckRow(
                prog.name,
                prog.id == state.programId,
                () => choose(prog.id),
                first: i == 0,
                picture: DayStrip(prog, builtins: state.builtins),
                detail: why,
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
                    'Show all programs',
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
            AddRow('Build your own program', () async {
              final id = await widget.nav.buildProgram(context);
              if (id != null && model.state.started) {
                await model.apply(Commands.lightWeights(model.state));
              }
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

  Widget _startingWeights(Palette p) {
    final state = model.state;
    void next() => _next(OnboardingStep.startingWeights);
    final parsed = parseFiveRms(_fiveRms);
    final ready = parsed.values.every((v) => v != null);
    return StepFrame(
      title: 'Starting weights',
      why: 'A recent 5RM for each lift, if you know it.',
      actions: state.started
          ? [PillButton('Continue', next, primary: true)]
          : [
              PillButton('Skip', () async {
                final st = model.state;
                await model.apply(
                  st.started ? const [] : Commands.setupLight(st),
                );
                next();
              }, writes: true),
              PillButton(
                'Continue',
                () async {
                  final st = model.state;
                  await model.apply(
                    st.started
                        ? const []
                        : Commands.setup({
                            for (final MapEntry(:key, :value) in parsed.entries)
                              key: value!,
                          }, st.programId),
                  );
                  next();
                },
                primary: true,
                enabled: ready,
                writes: true,
              ),
            ],
      children: state.started
          ? [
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
              const GroupFooter("Change a lift's weight from the Workout tab."),
            ]
          : [
              FiveRmRows(
                values: _fiveRms,
                program: state.programId,
                onChanged: (lift, v) => setState(() => _fiveRms[lift] = v),
              ),
              GroupFooter(
                ready || _fiveRms.values.every((v) => v.isEmpty)
                    ? 'Skip to start light: the empty bar, 95 lb on the '
                          'deadlift. The program adds weight as you go.'
                    : 'Enter all four 5RMs to continue.',
              ),
            ],
    );
  }
}

/// One step's screen: its question as a heading, a line of why, its
/// controls, and its [actions] in the bottom bar.
class StepFrame extends StatelessWidget {
  const StepFrame({
    super.key,
    required this.title,
    required this.why,
    required this.actions,
    required this.children,
  });

  final String title;
  final String why;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => PageFrame(
    bottom: BottomBar(children: actions),
    children: [
      const SizedBox(height: Space.sm),
      Semantics(header: true, child: Txt(title, TextStyles.largeTitle)),
      const SizedBox(height: Space.sm),
      Txt(why, TextStyles.body, color: RepsilonTheme.of(context).fg2),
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
      why: 'Sign in to restore your backup, or skip to start fresh.',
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
          Txt(
            'A made-up year of use, for testing.',
            TextStyles.footnote,
            color: p.fg2,
          ),
        ],
      ],
    );
  }
}

/// A first weigh-in between Lighter and Heavier, on a step slider; it edits
/// today's weigh-in when there is one, read once as the step opens (ADR 29).
/// With none, Save waits for a move: 170 lb is a guess, not a weight (ADR 78).
class _BodyWeightStep extends StatefulWidget {
  const _BodyWeightStep({required this.model, required this.onNext});

  final AppModel model;
  final VoidCallback onNext;

  @override
  State<_BodyWeightStep> createState() => _BodyWeightStepState();
}

class _BodyWeightStepState extends State<_BodyWeightStep> {
  late final _last = todaysWeighIn(
    widget.model.state.weighIns(),
    widget.model.now().date,
  );
  late final _scale = weighInScale(_last, widget.model.now().date);
  late var _stop = _scale.start;
  late var _set = _scale.centered;

  void _to(int stop) => setState(() {
    _stop = stop;
    _set = true;
  });

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final model = widget.model;
    final lb = _scale.lb(_stop);
    final shown = lb.toStringAsFixed(1);
    return StepFrame(
      title: 'Body weight',
      why: 'For your strength percentiles and water goal.',
      actions: [
        PillButton('Skip', widget.onNext),
        PillButton(
          'Save $shown lb',
          () async {
            await model.apply(
              Commands.logBodyWeight(
                model.state,
                _last?.id,
                _last?.at ?? model.now(),
                lb,
              ),
            );
            widget.onNext();
          },
          primary: true,
          enabled: _set,
          writes: true,
        ),
      ],
      children: [
        const SizedBox(height: Space.x3),
        Row(
          children: [
            MiniStep(
              Glyph.minus,
              'Lighter',
              () => _to(_stop - 1),
              enabled: _stop > 0,
            ),
            Expanded(child: Center(child: FitTxt(shown, TextStyles.display))),
            MiniStep(
              Glyph.plus,
              'Heavier',
              () => _to(_stop + 1),
              enabled: _stop < _scale.count,
            ),
          ],
        ),
        Txt('lb', TextStyles.body, color: p.fg2, align: TextAlign.center),
        const SizedBox(height: Space.xxl),
        StepSlider(
          _stop,
          _scale.count,
          _to,
          description: 'Weight',
          say: (stop) => '${_scale.lb(stop).toStringAsFixed(1)} lb',
          from: _scale.centered ? _scale.start : null,
        ),
      ],
    );
  }
}
