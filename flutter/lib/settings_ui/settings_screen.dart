import 'package:flutter/widgets.dart';

import '../app/mirror.dart';
import '../app/reminders.dart' show UsualTimes, fixedMealMinutes, usualTimes;
import '../engine/cycle.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../food/food_log.dart' show MealGroup;
import '../food/usual.dart';
import '../log/rhythm.dart';
import '../log/water.dart';
import '../log/commands.dart';
import '../log/picks.dart';
import '../log/time.dart';
import '../platform/app_icon.dart';
import '../platform/features.dart';
import '../remind/habit.dart';
import '../settings/prefs.dart' hide Mode, Tint, Theme;
import '../stretch/coach_lines.dart';
import '../stretch/stretch_routine.dart';
import '../stretch_ui/parts.dart' show RoutineFigure;
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'appearance.dart';
import 'body_goal.dart';
import 'program_screens.dart';
import 'rows.dart';
import 'science_rows.dart';
import 'settings_nav.dart';

/// A page under Settings' short root list, as in iOS Settings.
enum SettingsPage {
  account('Account'),
  program('Program'),
  lifting('Lifting'),
  goals('Goals'),
  stretching('Stretching'),
  reminders('Reminders'),
  appearance('Appearance'),
  science('The science behind Repsilon'),
  advanced('Advanced');

  const SettingsPage(this.title);
  final String title;
}

const _flexibility = 'Flexibility';

/// Settings' root, or one of its [page]s: every row reads the model of
/// [nav] and writes through it.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.nav, this.page});

  final SettingsNav nav;
  final SettingsPage? page;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _moreShown = _more.any(
    (r) =>
        r.$1 ==
        defaultRoutine(
          widget.nav.model.prefs.stretchRoutineChosen,
          widget.nav.model.state,
        ),
  );

  SettingsNav get nav => widget.nav;
  Prefs get prefs => nav.model.prefs;

  void _set(void Function(Prefs) change) => nav.model.changeSettings(change);

  static List<(String, String)> get _top => [
    (StretchRoutines.idAfterWorkout, 'After workout'),
    for (final r in StretchRoutines.popular) (r.id, r.name),
  ];

  static List<(String, String)> get _more {
    final seen = <String>{};
    return [
      for (final r in StretchRoutines.more)
        if (seen.add(r.id))
          (r.id, r.id == StretchRoutines.idFlexibility ? _flexibility : r.name),
    ];
  }

  List<(String, String)> get _custom => [
    for (final r in nav.model.state.customStretches.values) (r.id, r.name),
  ];

  List<(String, String)> get _routines => [..._top, ..._more, ..._custom];

  ShowSheet _show = (_) {};

  @override
  Widget build(BuildContext context) => SheetHost(
    builder: (context, show) {
      _show = show;
      return _page(context);
    },
  );

  Widget _page(BuildContext context) {
    final page = widget.page;
    return PageFrame(
      children: [
        NavRow(onBack: () => Navigator.of(context).maybePop()),
        PageTitle(page?.title ?? 'Settings', header: true),
        ...switch (page) {
          null => _root(context),
          SettingsPage.account => [
            const SizedBox(height: Space.xxl),
            ...?nav.account?.rows(context, _show),
          ],
          SettingsPage.program => _program(context),
          SettingsPage.lifting => _lifting(),
          SettingsPage.goals => [
            const SizedBox(height: Space.xxl),
            BodyGoalTiles(prefs.bodyGoal, (g) => _set((p) => p.bodyGoal = g)),
            const SizedBox(height: Space.xxl),
            GoalRows(
              cardioGoalMin: prefs.cardioGoalMin,
              onCardioGoal: (v) => _set((p) => p.cardioGoalMin = v),
              waterGoalMl: nav.waterGoalMl,
              onWaterGoal: nav.setWaterGoal,
            ),
            const SizedBox(height: Space.xxl),
            Group(children: [_cupRow()]),
          ],
          SettingsPage.stretching => _stretching(context),
          SettingsPage.reminders => [
            const SizedBox(height: Space.xxl),
            ValueListenableBuilder(
              valueListenable: nav.allowed,
              builder: (context, allowed, _) => ReminderRows(
                prefs: prefs,
                usual: usualTimes(nav.model.state, nav.model.offsetOf),
                allowed: allowed,
                onReminder: nav.reminder,
                onTime: (set, minutes) => nav.time(context, set, minutes),
                onAllow: nav.allowNotifications,
                mealTimes: _mealTimes(),
                waterTimes: _waterTimes(),
              ),
            ),
            if (hasQuickLog) ...[
              const SizedBox(height: Space.xxl),
              Group(
                children: [
                  ToggleRow(
                    'Quick log in notifications',
                    prefs.quickLog,
                    nav.quickLog,
                    first: true,
                  ),
                ],
              ),
            ],
          ],
          SettingsPage.appearance => _appearance(),
          SettingsPage.science => scienceRows(context),
          SettingsPage.advanced => _advanced(),
        },
      ],
    );
  }

  List<Widget> _root(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final model = nav.model;
    final state = model.state;
    final account = nav.account;
    final accountValue =
        account?.value() ?? (hasGoogleSignIn ? 'Signed out' : null);
    final problem = account?.problem() ?? false;
    final reminders = [
      prefs.workoutReminder,
      prefs.weighInReminder,
      prefs.mealReminder,
      prefs.stretchReminder,
      prefs.waterReminder,
    ].where((on) => on).length;
    final failed = prefs.folderUri != null && prefs.lastSyncError != null;
    void open(SettingsPage to) => nav.page(context, to);
    return [
      const GroupHeader('Training'),
      Group(
        children: [
          PageRow(
            'Program',
            () => open(SettingsPage.program),
            glyph: Glyph.calendar,
            first: true,
            value: state.program.name,
          ),
          PageRow(
            'Lifting',
            () => open(SettingsPage.lifting),
            glyph: Glyph.dumbbell,
            first: false,
          ),
          PageRow(
            'Stretching',
            () => open(SettingsPage.stretching),
            glyph: Glyph.stretch,
            first: false,
            value: _routines
                .firstWhere(
                  (r) =>
                      r.$1 ==
                      defaultRoutine(
                        prefs.stretchRoutineChosen,
                        nav.model.state,
                      ),
                  orElse: () => _routines.first,
                )
                .$2,
          ),
          PageRow(
            'Goals',
            () => open(SettingsPage.goals),
            glyph: Glyph.target,
            first: false,
          ),
        ],
      ),
      const GroupHeader('App'),
      Group(
        children: [
          PageRow(
            'Reminders',
            () => open(SettingsPage.reminders),
            glyph: Glyph.bell,
            first: true,
            value: reminders == 0 ? 'Off' : '$reminders on',
          ),
          PageRow(
            'Appearance',
            () => open(SettingsPage.appearance),
            glyph: Glyph.contrast,
            first: false,
            value: appearanceOf(prefs).label,
          ),
          ToggleRow(
            'Haptics',
            prefs.haptics,
            (on) => _set((p) => p.haptics = on),
            first: false,
            glyph: Glyph.vibrate,
          ),
        ],
      ),
      ValueListenableBuilder(
        valueListenable: nav.allowed,
        builder: (context, allowed, _) => allowed
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: Space.xxl),
                child: Group(
                  children: [
                    ActionRow(
                      'Allow notifications',
                      nav.allowNotifications,
                      first: true,
                    ),
                  ],
                ),
              ),
      ),
      if (accountValue != null || hasSyncFolder) ...[
        const GroupHeader('Backup and sync'),
        Group(
          children: [
            if (accountValue != null)
              PageRow(
                'Account',
                () => open(SettingsPage.account),
                glyph: Glyph.user,
                first: true,
                value: accountValue,
                valueColor: problem ? p.red : null,
              ),
            if (hasSyncFolder)
              PageRow(
                'Advanced',
                () => open(SettingsPage.advanced),
                glyph: Glyph.sliders,
                first: accountValue == null,
                value: failed ? 'Sync failed' : null,
                valueColor: failed ? p.red : null,
              ),
          ],
        ),
      ],
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          PageRow(
            SettingsPage.science.title,
            () => open(SettingsPage.science),
            glyph: Glyph.book,
            first: true,
          ),
        ],
      ),
    ];
  }

  List<Widget> _program(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final model = nav.model;
    final state = model.state;
    final splits = state.customPrograms.values.toList();
    final inc = state.increments;
    void choose(String id) =>
        model.apply(Commands.chooseProgram(model.state, id));
    void step(Increments to) =>
        model.apply(Commands.setIncrements(model.state, to));
    final steps = [
      (
        'Upper body',
        inc.upperStep,
        (int v) => Increments(v, inc.lowerStep, inc.cycleBump),
      ),
      (
        'Lower body',
        inc.lowerStep,
        (int v) => Increments(inc.upperStep, v, inc.cycleBump),
      ),
      (
        'Next cycle',
        inc.cycleBump,
        (int v) => Increments(inc.upperStep, inc.lowerStep, v),
      ),
    ];
    return [
      const GroupHeader('Your programs'),
      Group(
        children: [
          for (final (i, s) in splits.indexed)
            CheckRow(
              s.name,
              s.id == state.programId,
              () => choose(s.id),
              first: i == 0,
              picture: DayStrip(
                s,
                perWeek: state.perWeek[s.id],
                builtins: state.builtins,
              ),
              trailing: [
                const SizedBox(width: Space.md),
                Pressable(
                  onTap: () => nav.split(context, s.id),
                  shape: const CircleBorder(),
                  label: 'Edit ${s.name}',
                  scale: Motion.smallPressScale,
                  child: SizedBox(
                    width: Sizes.icon,
                    height: 36,
                    child: Center(
                      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ),
                  ),
                ),
              ],
            ),
          AddRow(
            'New program',
            () => _showNewSplit(context),
            first: splits.isEmpty,
          ),
        ],
      ),
      const GroupHeader('Presets'),
      ProgramPicker(state.programId, choose),
      const SizedBox(height: Space.lg),
      Group(
        children: [
          PageRow(
            'Exercises per workout',
            () => nav.days(context),
            first: true,
          ),
        ],
      ),
      const GroupHeader('Cycle steps'),
      Group(
        children: [
          for (final (i, (label, v, make)) in steps.indexed)
            StepRow(
              label,
              '+$v lb',
              first: i == 0,
              valueWidth: 72,
              less: 'Smaller step for $label',
              more: 'Larger step for $label',
              onLess: () => step(make((v - 5).clamp(0, 50))),
              onMore: () => step(make((v + 5).clamp(0, 50))),
            ),
        ],
      ),
    ];
  }

  void _showNewSplit(BuildContext context) => _show(
    (_) => NewSplitSheet(
      onScratch: () {
        _show(null);
        nav.buildProgram(context);
      },
      onPick: (from) {
        _show(null);
        nav.copyProgram(context, from);
      },
      onCancel: () => _show(null),
    ),
  );

  List<Widget> _lifting() {
    final plates = prefs.plates;
    void setPlates(Plates v) => _set((p) => p.plates = v);
    final state = nav.model.state;
    final learned = LearnedRests.of(state);
    final rests = Rests(learned, prefs.restByHand);
    final custom = state.program.days.any(
      (d) => state.slots(state.program, d).any((s) => s.tier == Tier.custom),
    );
    final rows = [
      for (final t in [Tier.t1, Tier.t2, Tier.t3, Tier.cycle])
        (t.id, t.label, rests.tier(t), learned.tiers[t]),
      if (custom)
        for (final (band, label) in [
          (180, '1 to 5 reps'),
          (120, '6 to 10 reps'),
          (90, '11+ reps'),
        ])
          (Rests.bandKey(band), label, rests.band(band), learned.bands[band]),
    ];
    return [
      const GroupHeader('Rest timer'),
      Group(
        children: [
          for (final (i, (key, label, v, usual)) in rows.indexed)
            StepRow(
              label,
              Fmt.clock(v),
              first: i == 0,
              valueWidth: 96,
              less: 'Shorter $label rest',
              more: 'Longer $label rest',
              tag: usual == null ? null : 'Usually ${Fmt.clock(usual)}',
              onLess: () =>
                  _set((p) => p.setRest(key, (v - 15).clamp(15, 600))),
              onMore: () =>
                  _set((p) => p.setRest(key, (v + 15).clamp(15, 600))),
            ),
          ToggleRow(
            'Rest alerts',
            prefs.restAlerts,
            (on) => nav.reminder((p, v) => p.restAlerts = v, on),
            first: false,
          ),
        ],
      ),
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          ToggleRow(
            'Keep screen on during sets',
            prefs.keepScreenOn,
            (on) => _set((p) => p.keepScreenOn = on),
            first: true,
          ),
          ToggleRow(
            'Warm-up sets',
            prefs.warmups,
            (on) => _set((p) => p.warmups = on),
            first: false,
          ),
          ToggleRow(
            'Auto-adapt weights',
            prefs.autoAdaptWeights,
            (on) => _set((p) => p.autoAdaptWeights = on),
            first: false,
          ),
        ],
      ),
      const GroupHeader('Bar and plates'),
      Group(
        children: [
          ToggleRow(
            'Show plates',
            prefs.showPlates,
            (on) => _set((p) => p.showPlates = on),
            first: true,
          ),
          StepRow(
            'Bar',
            '${plates.bar} lb',
            first: false,
            valueWidth: 96,
            less: 'Lighter bar',
            more: 'Heavier bar',
            onLess: () => setPlates(
              Plates(bar: (plates.bar - 5).clamp(5, 100), pairs: plates.pairs),
            ),
            onMore: () => setPlates(
              Plates(bar: (plates.bar + 5).clamp(5, 100), pairs: plates.pairs),
            ),
          ),
          for (final size in Plates.sizes)
            () {
              final n = plates.pairs[size] ?? 0;
              final name = '${Plates.label(size)} lb';
              Plates withPairs(int m) => Plates(
                bar: plates.bar,
                pairs: {...plates.pairs, size: m.clamp(0, 20)},
              );
              return StepRow(
                '$name plates',
                n == 1 ? '1 pair' : '$n pairs',
                first: false,
                valueWidth: 96,
                less: 'One less pair of $name plates',
                more: 'One more pair of $name plates',
                onLess: () => setPlates(withPairs(n - 1)),
                onMore: () => setPlates(withPairs(n + 1)),
              );
            }(),
        ],
      ),
    ];
  }

  List<Widget> _stretching(BuildContext context) {
    final current = _routines
        .firstWhere(
          (r) =>
              r.$1 ==
              defaultRoutine(prefs.stretchRoutineChosen, nav.model.state),
          orElse: () => _routines.first,
        )
        .$1;
    final lead = RoutineFigure.lead(
      context,
      _routines.map((r) => r.$2),
      Sizes.icon,
    );
    final today = nav.model.now().date;
    Widget row((String, String) r, bool first) => CheckRow(
      r.$2,
      r.$1 == current,
      () => _set((p) => p.stretchRoutine = r.$1),
      first: first,
      inset: Space.lg + lead,
      lead: lead > 0
          ? RoutineFigure(StretchRoutines.of(r.$1, nav.model.state, today))
          : null,
    );
    return [
      const GroupHeader('Guidance'),
      Group(
        children: [
          ToggleRow(
            'Sound',
            prefs.stretchSound,
            (on) => _set((p) => p.stretchSound = on),
            first: true,
            spoken: 'Stretch sound',
          ),
          ToggleRow(
            'Haptics',
            prefs.stretchHaptics,
            (on) => _set((p) => p.stretchHaptics = on),
            first: false,
            spoken: 'Stretch haptics',
          ),
        ],
      ),
      const GroupHeader('Coach voice'),
      Group(
        children: [
          for (final (i, v) in CoachVoice.values.indexed)
            CheckRow(
              v.label,
              v == prefs.coachVoice,
              () => _set((p) => p.coachVoice = v),
              first: i == 0,
            ),
        ],
      ),
      const GroupFooter('Voice by ElevenLabs.'),
      const GroupHeader('Default routine'),
      Group(
        children: [
          for (final (i, r) in _top.indexed) row(r, i == 0),
          ShowMoreRow(
            _moreShown,
            () => setState(() => _moreShown = !_moreShown),
            lead: lead,
          ),
          Disclosed(
            open: _moreShown,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final r in _more) row(r, false)],
            ),
          ),
          for (final r in _custom) row(r, false),
        ],
      ),
    ];
  }

  List<Widget> _appearance() {
    final theme = appearanceOf(prefs);
    return [
      const GroupHeader('Theme'),
      ThemeControls(
        theme: theme,
        onMode: (mode) =>
            _set((p) => saveAppearance(p, Appearance(mode, theme.tint))),
        onTint: (tint) {
          _set((p) => saveAppearance(p, Appearance(theme.mode, tint)));
          showAppIcon(tint);
        },
      ),
      const GroupHeader('Gender'),
      Group(
        children: [
          for (final (female, name) in [(false, 'Male'), (true, 'Female')])
            CheckRow(
              name,
              female == prefs.bodyFemale,
              () => _set((p) => p.bodyFemale = female),
              first: !female,
            ),
        ],
      ),
      const GroupHeader('Build'),
      Group(
        children: [
          for (final (i, (build, name)) in [
            ('athletic', 'Athletic'),
            ('bodybuilder', 'Bodybuilder'),
            ('normal', 'Normal'),
          ].indexed)
            CheckRow(
              name,
              build == prefs.bodyBuild,
              () => _set((p) => p.bodyBuild = build),
              first: i == 0,
            ),
        ],
      ),
    ];
  }

  List<Widget> _advanced() {
    final p = RepsilonTheme.of(context);
    final model = nav.model;
    final folder = prefs.folderUri == null
        ? null
        : model.folderName ?? 'Chosen folder';
    final error = prefs.lastSyncError;
    final refused = error == notHere;
    final synced = prefs.lastSyncMillis;
    final status = switch (folder) {
      null => null,
      _ when refused => error,
      _ when error != null => 'Last sync failed: $error',
      _ when synced > 0 => 'Last synced ${_when(synced)}',
      _ => 'Not synced yet',
    };
    return [
      const GroupHeader('Sync folder'),
      Group(
        children: [
          GroupRow(
            first: true,
            onTap: model.chooseFolder,
            children: [
              if (folder == null)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => BesideOrUnder(
                      lead: Txt(
                        'Folder',
                        fitWords(
                          context,
                          'Folder',
                          TextStyles.body,
                          box.maxWidth,
                        ),
                      ),
                      trail: Txt('Choose', TextStyles.body, color: p.accent),
                    ),
                  ),
                )
              else ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FitTxt('Folder', TextStyles.body),
                      if (status case final s?)
                        Txt(
                          s,
                          TextStyles.footnote,
                          color: error != null ? p.red : p.fg2,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.lg),
                Flexible(
                  child: Txt(
                    folder,
                    TextStyles.body,
                    color: p.fg2,
                    maxLines: 1,
                  ),
                ),
              ],
            ],
          ),
          if (!model.state.started || refused)
            ActionRow(
              refused ? 'Restore from this folder' : 'Restore from folder',
              model.restore,
              first: false,
              under: [
                if (refused)
                  Txt(
                    'Replaces everything logged on this phone.',
                    TextStyles.footnote,
                    color: p.fg2,
                  ),
                if (model.notice case final n?)
                  Txt(n, TextStyles.footnote, color: p.fg2),
              ],
            ),
          if (refused)
            ActionRow(
              'Choose another folder',
              model.chooseFolder,
              first: false,
            ),
        ],
      ),
    ];
  }

  Day get _today => nav.model.now().date;

  /// Each meal's time: set by hand, else the user's usual one, else the
  /// reminders' fixed one; none until the photos are read.
  List<LearnedTime> _mealTimes() {
    final photos = nav.model.meals;
    if (photos == null) return const [];
    final meals = mealTimes(nav.model.state.foodEstimates.values, photos);
    return [
      for (final g in MealGroup.values)
        if ((prefs.mealMinutes(g.name), usualMealMinutes(meals, g, _today))
            case (final hand, final usual))
          (
            label: g.label,
            minutes: hand ?? usual ?? fixedMealMinutes[g]!,
            usual: hand == null && usual != null,
            set: (p, v) => p.setMealMinutes(g.name, v),
          ),
    ];
  }

  /// When water counts toward the pace: set by hand, else learned, else
  /// from the weigh-in time.
  List<LearnedTime> _waterTimes() {
    final state = nav.model.state;
    final wake = rebuildHabits(
      state,
      const [],
      nav.model.offsetOf,
    ).predictedWakeTime(_today);
    final pace = WaterLog.paceHours(
      state,
      _today,
      wakeSec: wake.hour * 3600 + wake.minute * 60,
      fromMin: prefs.waterFromMinutes,
      untilMin: prefs.waterUntilMinutes,
    );
    final learned = WaterLog.usualHours(state, _today) != null;
    return [
      (
        label: 'Water from',
        minutes: pace.wakeSec ~/ 60,
        usual: learned && prefs.waterFromMinutes == null,
        set: (p, v) => p.waterFromMinutes = v,
      ),
      (
        label: 'Water until',
        minutes: (pace.wakeSec ~/ 60 + pace.hours * 60) % (24 * 60),
        usual: learned && prefs.waterUntilMinutes == null,
        set: (p, v) => p.waterUntilMinutes = v,
      ),
    ];
  }

  /// The cup one tap logs: set by hand, else the amount the user logs most.
  Widget _cupRow() {
    const steps = Prefs.waterCupSteps;
    final usual = WaterLog.usualCupMl(nav.model.state, _today);
    final ml = prefs.waterCupSetMl ?? usual ?? WaterLog.defaultCupMl;
    final shown = WaterLog.formatVolume(ml);
    void step(int by) =>
        _set((p) => p.waterCupMl = (ml + by).clamp(steps.min, steps.max));
    return StepRow(
      'Cup',
      shown,
      tag: prefs.waterCupSetMl == null && usual != null
          ? 'Usually $shown'
          : null,
      alike: const ['Cardio each week', 'Water each day'],
      glyph: Glyph.droplet,
      first: true,
      valueWidth: 120,
      less: 'Smaller cup',
      more: 'Larger cup',
      onLess: () => step(-steps.step),
      onMore: () => step(steps.step),
    );
  }

  String _when(int millis) {
    final sec = millis ~/ 1000;
    final t = Stamp.ofEpochSecond(sec, nav.model.offsetOf(sec));
    return '${Fmt.date(t.date, nav.model.now().date)}, ${Fmt.time(t)}';
  }
}

/// The weekly cardio and daily water goals; the first-run setup's Goals
/// step shows these same rows.
class GoalRows extends StatelessWidget {
  const GoalRows({
    super.key,
    required this.cardioGoalMin,
    required this.onCardioGoal,
    required this.waterGoalMl,
    required this.onWaterGoal,
  });

  final int cardioGoalMin;
  final ValueChanged<int> onCardioGoal;
  final int waterGoalMl;
  final ValueChanged<int> onWaterGoal;

  @override
  Widget build(BuildContext context) {
    const cardio = Prefs.cardioGoalSteps;
    const water = Prefs.waterGoalSteps;
    return Group(
      children: [
        StepRow(
          'Cardio each week',
          alike: const ['Water each day'],
          glyph: Glyph.cardio,
          Fmt.minutes(cardioGoalMin * 60),
          first: true,
          valueWidth: 120,
          less: 'Smaller weekly cardio goal',
          more: 'Larger weekly cardio goal',
          onLess: () => onCardioGoal(
            (cardioGoalMin - cardio.step).clamp(cardio.min, cardio.max),
          ),
          onMore: () => onCardioGoal(
            (cardioGoalMin + cardio.step).clamp(cardio.min, cardio.max),
          ),
        ),
        StepRow(
          'Water each day',
          alike: const ['Cardio each week'],
          glyph: Glyph.droplet,
          WaterLog.formatVolume(waterGoalMl),
          first: false,
          valueWidth: 120,
          less: 'Less water',
          more: 'More water',
          onLess: () => onWaterGoal(
            (waterGoalMl - water.step).clamp(water.min, water.max),
          ),
          onMore: () => onWaterGoal(
            (waterGoalMl + water.step).clamp(water.min, water.max),
          ),
        ),
      ],
    );
  }
}

/// A time the app learns, which [set] sets by hand; [usual] while it is the
/// learned one.
typedef LearnedTime = ({
  String label,
  int minutes,
  bool usual,
  void Function(Prefs, int) set,
});

/// A switch for each reminder, its time under it while on, and Allow
/// notifications while one is on and they are off. The setup's Reminders
/// step shows these same rows.
class ReminderRows extends StatelessWidget {
  const ReminderRows({
    super.key,
    required this.prefs,
    this.usual = (workout: null, weighIn: null, stretch: null),
    required this.allowed,
    required this.onReminder,
    required this.onTime,
    required this.onAllow,
    this.mealTimes = const [],
    this.waterTimes = const [],
  });

  final Prefs prefs;
  final UsualTimes usual;
  final bool allowed;
  final void Function(void Function(Prefs, bool) set, bool on) onReminder;
  final void Function(void Function(Prefs, int) set, int minutes) onTime;
  final VoidCallback onAllow;

  /// Each meal's time, under Meals while it is on.
  final List<LearnedTime> mealTimes;

  /// When water counts toward the pace, under Water pace while it is on.
  final List<LearnedTime> waterTimes;

  List<Widget> _times(List<LearnedTime> times) => [
    for (final t in times)
      TimeRow(
        t.label,
        t.minutes,
        () => onTime(t.set, t.minutes),
        tag: t.usual
            ? 'Usually ${Fmt.clockTime(t.minutes ~/ 60, t.minutes % 60)}'
            : null,
      ),
  ];

  /// A reminder's time: set by hand, else the [usual] one, else its default.
  TimeRow _time(
    String label,
    int minutes,
    LocalTime? usual,
    void Function(Prefs, int) set, {
    required bool byHand,
  }) {
    final shown = byHand || usual == null
        ? minutes
        : usual.hour * 60 + usual.minute;
    return TimeRow(
      label,
      shown,
      () => onTime(set, shown),
      tag: usual == null
          ? null
          : 'Usually ${Fmt.clockTime(usual.hour, usual.minute)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    final any =
        p.workoutReminder ||
        p.weighInReminder ||
        p.mealReminder ||
        p.stretchReminder ||
        p.waterReminder ||
        p.quickLog;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Group(
          children: [
            ToggleRow(
              'Workout',
              p.workoutReminder,
              (on) => onReminder((p, v) => p.workoutReminder = v, on),
              first: true,
              spoken: 'Workout reminder',
            ),
            if (p.workoutReminder)
              _time(
                'Workout time',
                p.workoutReminderMinutes,
                usual.workout,
                (p, v) => p.workoutReminderMinutes = v,
                byHand: p.workoutReminderSetByHand,
              ),
            ToggleRow(
              'Weigh-in',
              p.weighInReminder,
              (on) => onReminder((p, v) => p.weighInReminder = v, on),
              first: false,
              spoken: 'Weigh-in reminder',
            ),
            if (p.weighInReminder)
              _time(
                'Weigh-in time',
                p.weighInMinutes,
                usual.weighIn,
                (p, v) => p.weighInMinutes = v,
                byHand: p.weighInSetByHand,
              ),
            ToggleRow(
              'Meals',
              p.mealReminder,
              (on) => onReminder((p, v) => p.mealReminder = v, on),
              first: false,
              spoken: 'Meal reminder',
            ),
            if (p.mealReminder) ..._times(mealTimes),
            ToggleRow(
              'Stretching',
              p.stretchReminder,
              (on) => onReminder((p, v) => p.stretchReminder = v, on),
              first: false,
              spoken: 'Stretch reminder',
            ),
            if (p.stretchReminder)
              _time(
                'Stretch time',
                p.stretchReminderMinutes,
                usual.stretch,
                (p, v) => p.stretchReminderMinutes = v,
                byHand: p.stretchReminderSetByHand,
              ),
            ToggleRow(
              'Water pace',
              p.waterReminder,
              (on) => onReminder((p, v) => p.waterReminder = v, on),
              first: false,
              spoken: 'Water pace reminder',
            ),
            if (p.waterReminder) ..._times(waterTimes),
          ],
        ),
        if (any && !allowed) ...[
          const SizedBox(height: Space.xxl),
          Group(
            children: [ActionRow('Allow notifications', onAllow, first: true)],
          ),
        ],
      ],
    );
  }
}

/// Light, Dark or System, and under it a named swatch for each tint, the
/// current one ringed.
class ThemeControls extends StatelessWidget {
  const ThemeControls({
    super.key,
    required this.theme,
    required this.onMode,
    required this.onTint,
  });

  final Appearance theme;
  final ValueChanged<Mode> onMode;
  final ValueChanged<Tint> onTint;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final systemDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented(
          [for (final m in Mode.values) m.label],
          theme.mode.index,
          (i) => onMode(Mode.values[i]),
          glyphs: [
            for (final m in Mode.values)
              switch (m) {
                Mode.light => Glyph.sun,
                Mode.dark => Glyph.moon,
                Mode.system => Glyph.contrast,
              },
          ],
        ),
        const SizedBox(height: Space.md),
        Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final tint in Tint.values)
                    Expanded(
                      child: _SwatchButton(
                        tint,
                        tint == theme.tint,
                        Palettes.resolve(
                          Appearance(theme.mode, tint),
                          systemDark: systemDark,
                        ),
                        ring: p.fg,
                        () => onTint(tint),
                      ),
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

class _SwatchButton extends StatelessWidget {
  const _SwatchButton(
    this.tint,
    this.on,
    this.palette,
    this.onTap, {
    required this.ring,
  });

  final Tint tint;
  final bool on;
  final Palette palette;
  final VoidCallback onTap;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.md)),
      ),
      selected: on,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs,
          vertical: Space.sm,
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: on
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ring, width: Sizes.focusRing),
                    )
                  : null,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.bg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: RepsilonTheme.of(context).separator,
                    width: Sizes.hairline,
                  ),
                ),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Txt(
                tint.label,
                on
                    ? TextStyles.weighted(TextStyles.footnote, 600)
                    : TextStyles.footnote,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
