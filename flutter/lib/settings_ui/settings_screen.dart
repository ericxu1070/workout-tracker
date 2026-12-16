import 'package:flutter/widgets.dart';

import '../app/mirror.dart';
import '../engine/cycle.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/water.dart';
import '../log/commands.dart';
import '../log/time.dart';
import '../platform/features.dart';
import '../settings/prefs.dart' hide Mode, Tint, Theme;
import '../stretch/coach_lines.dart';
import '../stretch/stretch_routine.dart';
import '../stretch_ui/parts.dart' show RoutineFigure;
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'appearance.dart';
import 'program_screens.dart';
import 'rows.dart';
import 'science_rows.dart';
import 'settings_nav.dart';

/// A page under Settings' short root list, as in iOS Settings. Program
/// needs a started log.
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
    (r) => r.$1 == widget.nav.model.prefs.stretchRoutine,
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
        Semantics(
          header: true,
          child: Txt(page?.title ?? 'Settings', TextStyles.largeTitle),
        ),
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
            BodyGoalRows(prefs.bodyGoal, (g) => _set((p) => p.bodyGoal = g)),
            const SizedBox(height: Space.xxl),
            GoalRows(
              cardioGoalMin: prefs.cardioGoalMin,
              onCardioGoal: (v) => _set((p) => p.cardioGoalMin = v),
              waterGoalMl: nav.waterGoalMl,
              onWaterGoal: nav.setWaterGoal,
            ),
          ],
          SettingsPage.stretching => _stretching(context),
          SettingsPage.reminders => [
            const SizedBox(height: Space.xxl),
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
              const GroupFooter(
                'A silent notification with Log weight and Log food. With a gym '
                'pass saved, tapping it shows the pass, on the lock screen too.',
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
    final problem = account?.problem() ?? false;
    final reminders = [
      prefs.weighInReminder,
      prefs.mealReminder,
      prefs.stretchReminder,
      prefs.waterReminder,
    ].where((on) => on).length;
    final failed = prefs.folderUri != null && prefs.lastSyncError != null;
    void open(SettingsPage to) => nav.page(context, to);
    return [
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          PageRow(
            'Account',
            () => open(SettingsPage.account),
            glyph: Glyph.user,
            first: true,
            value: account?.value() ?? 'Signed out',
            valueColor: problem ? p.red : null,
          ),
        ],
      ),
      if (state.started) ...[
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            PageRow(
              'Program',
              () => open(SettingsPage.program),
              glyph: Glyph.calendar,
              first: true,
              value: state.program.name,
            ),
          ],
        ),
      ],
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          PageRow(
            'Lifting',
            () => open(SettingsPage.lifting),
            first: true,
            glyph: Glyph.dumbbell,
          ),
          PageRow(
            'Goals',
            () => open(SettingsPage.goals),
            first: false,
            glyph: Glyph.target,
          ),
          PageRow(
            'Stretching',
            () => open(SettingsPage.stretching),
            glyph: Glyph.stretch,
            first: false,
            value: _routines
                .firstWhere(
                  (r) => r.$1 == prefs.stretchRoutine,
                  orElse: () => _routines.first,
                )
                .$2,
          ),
          PageRow(
            'Reminders',
            () => open(SettingsPage.reminders),
            glyph: Glyph.bell,
            first: false,
            value: reminders == 0 ? 'Off' : '$reminders on',
          ),
        ],
      ),
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          PageRow(
            'Appearance',
            () => open(SettingsPage.appearance),
            glyph: Glyph.contrast,
            first: true,
            value: appearanceOf(prefs).label,
          ),
        ],
      ),
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          PageRow(
            SettingsPage.science.title,
            () => open(SettingsPage.science),
            first: true,
            glyph: Glyph.book,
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
      if (hasSyncFolder) ...[
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            PageRow(
              'Advanced',
              () => open(SettingsPage.advanced),
              glyph: Glyph.sliders,
              first: true,
              value: failed ? 'Sync failed' : null,
              valueColor: failed ? p.red : null,
            ),
          ],
        ),
      ],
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
            GroupRow(
              first: i == 0,
              onTap: () => choose(s.id),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(s.name, TextStyles.body),
                      Txt(splitDetail(s), TextStyles.footnote, color: p.fg2),
                    ],
                  ),
                ),
                if (s.id == state.programId)
                  GlyphIcon(Glyph.check, color: p.accent),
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
      onPick: (from) {
        _show(null);
        nav.newSplit(context, from);
      },
      onCancel: () => _show(null),
    ),
  );

  List<Widget> _lifting() {
    final plates = prefs.plates;
    void setPlates(Plates v) => _set((p) => p.plates = v);
    final rests = [Tier.t1, Tier.t2, Tier.t3, Tier.cycle];
    return [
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
      const GroupHeader('Rest timer'),
      Group(
        children: [
          for (final (i, tier) in rests.indexed)
            () {
              final v = prefs.rest(tier.id);
              return StepRow(
                tier.label,
                Fmt.clock(v),
                first: i == 0,
                valueWidth: 96,
                less: 'Shorter ${tier.label} rest',
                more: 'Longer ${tier.label} rest',
                onLess: () =>
                    _set((p) => p.setRest(tier.id, (v - 15).clamp(15, 600))),
                onMore: () =>
                    _set((p) => p.setRest(tier.id, (v + 15).clamp(15, 600))),
              );
            }(),
        ],
      ),
      const SizedBox(height: Space.xxl),
      Group(
        children: [
          ToggleRow(
            'Warm-up sets',
            prefs.warmups,
            (on) => _set((p) => p.warmups = on),
            first: true,
          ),
          ToggleRow(
            'Auto-adapt weights',
            prefs.autoAdaptWeights,
            (on) => _set((p) => p.autoAdaptWeights = on),
            first: false,
          ),
        ],
      ),
    ];
  }

  List<Widget> _stretching(BuildContext context) {
    final current = _routines
        .firstWhere(
          (r) => r.$1 == prefs.stretchRoutine,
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
        onTheme: (a) => _set((p) => saveAppearance(p, a)),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt('Folder', TextStyles.body),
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
                  folder ?? 'Choose',
                  TextStyles.body,
                  color: folder == null ? p.accent : p.fg2,
                  maxLines: 1,
                ),
              ),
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
      const GroupFooter(
        'Copies the log to a folder you share with Syncthing, for the '
        'desktop app.',
      ),
    ];
  }

  String _when(int millis) {
    final sec = millis ~/ 1000;
    final t = Stamp.ofEpochSecond(sec, nav.model.offsetOf(sec));
    return '${Fmt.date(t.date)}, ${Fmt.time(t)}';
  }
}

/// What the user trains for. It is saved and shown, and changes nothing
/// else in the app yet (ADR 78).
enum BodyGoal {
  stronger('Get stronger', 'Lift heavier', Glyph.trophy),
  loseWeight('Lose weight', 'A cut: lose fat, keep muscle', Glyph.flame),
  recomp('Recomp', 'Lose fat and gain muscle', Glyph.repeat),
  bulk('Bulk', 'Gain muscle and weight', Glyph.utensils);

  const BodyGoal(this.label, this.detail, this.glyph);

  final String label;
  final String detail;
  final Glyph glyph;
}

/// One row per [BodyGoal], its picture leading, a check on [selected]; the
/// first-run setup's Goals step shows these same rows.
class BodyGoalRows extends StatelessWidget {
  const BodyGoalRows(this.selected, this.onSelect, {super.key});

  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        for (final (i, g) in BodyGoal.values.indexed)
          CheckRow(
            g.label,
            g.name == selected,
            () => onSelect(g.name),
            first: i == 0,
            detail: g.detail,
            lead: GlyphIcon(g.glyph, color: p.accent, size: Sizes.tabIcon),
            inset: Space.lg + Sizes.tabIcon + Space.sm,
          ),
      ],
    );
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

/// A switch for each reminder, its time under it while on, and Allow
/// notifications while one is on and they are off. The setup's Reminders
/// step shows these same rows.
class ReminderRows extends StatelessWidget {
  const ReminderRows({
    super.key,
    required this.prefs,
    required this.allowed,
    required this.onReminder,
    required this.onTime,
    required this.onAllow,
  });

  final Prefs prefs;
  final bool allowed;
  final void Function(void Function(Prefs, bool) set, bool on) onReminder;
  final void Function(void Function(Prefs, int) set, int minutes) onTime;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    final any =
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
              'Weigh-in',
              p.weighInReminder,
              (on) => onReminder((p, v) => p.weighInReminder = v, on),
              first: true,
              spoken: 'Weigh-in reminder',
            ),
            if (p.weighInReminder)
              TimeRow(
                'Weigh-in time',
                p.weighInMinutes,
                () => onTime((p, v) => p.weighInMinutes = v, p.weighInMinutes),
              ),
            ToggleRow(
              'Meals',
              p.mealReminder,
              (on) => onReminder((p, v) => p.mealReminder = v, on),
              first: false,
              spoken: 'Meal reminder',
            ),
            ToggleRow(
              'Stretching',
              p.stretchReminder,
              (on) => onReminder((p, v) => p.stretchReminder = v, on),
              first: false,
              spoken: 'Stretch reminder',
            ),
            if (p.stretchReminder)
              TimeRow(
                'Stretch time',
                p.stretchReminderMinutes,
                () => onTime(
                  (p, v) => p.stretchReminderMinutes = v,
                  p.stretchReminderMinutes,
                ),
              ),
            ToggleRow(
              'Water pace',
              p.waterReminder,
              (on) => onReminder((p, v) => p.waterReminder = v, on),
              first: false,
              spoken: 'Water pace reminder',
            ),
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

/// Light, Dark or System, and under it a swatch for each tint, the current
/// one ringed. The swatches share one row, or two where one would give each
/// less than a 48 dp touch target.
class ThemeControls extends StatelessWidget {
  const ThemeControls({super.key, required this.theme, required this.onTheme});

  final Appearance theme;
  final ValueChanged<Appearance> onTheme;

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
          (i) => onTheme(Appearance(Mode.values[i], theme.tint)),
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
            LayoutBuilder(
              builder: (context, box) {
                const tints = Tint.values;
                final perRow = box.maxWidth / tints.length < 48
                    ? (tints.length + 1) ~/ 2
                    : tints.length;
                return Column(
                  children: [
                    for (var at = 0; at < tints.length; at += perRow)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.xs),
                        child: Row(
                          children: [
                            for (var i = at; i < at + perRow; i++)
                              Expanded(
                                child: i < tints.length
                                    ? _SwatchButton(
                                        tints[i],
                                        tints[i] == theme.tint,
                                        Palettes.resolve(
                                          Appearance(theme.mode, tints[i]),
                                          systemDark: systemDark,
                                        ),
                                        ring: p.fg,
                                        () => onTheme(
                                          Appearance(theme.mode, tints[i]),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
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
    final swatch = swatchOf(tint, palette);
    return Pressable(
      onTap: onTap,
      shape: const CircleBorder(),
      label: tint.label,
      selected: on,
      child: SizedBox(
        height: 48,
        child: Center(
          child: Container(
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
                color: swatch.page,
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
                  color: swatch.dot,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
