import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/muscles.dart';
import '../log/recovery.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../ui/format.dart';
import '../workout/format.dart';
import '../workout/pickers.dart';
import 'train_at_home.dart';

/// Days without training at which a muscle is shaded fully on Untrained.
const untrainedFull = 14;

/// The muscles the views list, at most.
const listed = 3;

enum MuscleView {
  sets('Sets'),
  recovery('Recovery'),
  untrained('Untrained');

  const MuscleView(this.label);
  final String label;
}

/// One view of the map: each muscle's shade, the key's two ends, a few
/// muscles to name, and what a screen reader hears; [rows] empty when the
/// log holds no set for it.
typedef MuscleShade = ({
  Map<Muscle, double> levels,
  (String, String) key,
  List<(String, String)> rows,
  String said,
});

MuscleShade setsShade(AppState state, Day today) {
  final window = muscleWindow(today, MuscleSpan.week);
  final work = state.muscleWork(window.$1, window.$2);
  final days = baselineDays(MuscleSpan.week, window);
  final top = work.entries.where((e) => e.value.sets > 0).toList()
    ..sort(
      (a, b) => switch (b.value.sets.compareTo(a.value.sets)) {
        0 => a.key.index.compareTo(b.key.index),
        final c => c,
      },
    );
  final rows = [
    for (final e in top) (e.key.label, plural(e.value.sets, 'set')),
  ];
  return (
    levels: Muscles.levels(work, days),
    key: (
      '0',
      plural(Muscles.full(work, days).round().clamp(1, 1 << 30), 'set'),
    ),
    rows: rows.take(listed).toList(),
    said: 'Sets this week: ${rows.map((r) => '${r.$1} ${r.$2}').join(', ')}',
  );
}

MuscleShade recoveryShade(List<Hit> hits, Stamp now) {
  final f = fatigue(hits, now);
  final worst = f.entries.toList()
    ..sort(
      (a, b) => switch (b.value.compareTo(a.value)) {
        0 => a.key.index.compareTo(b.key.index),
        final c => c,
      },
    );
  String pct(double fatigue) => '${(recovered(fatigue) * 100).floor()}%';
  final rows = [
    for (final (i, e) in worst.indexed)
      (
        e.key.label,
        switch (hoursUntilBack(e.key, e.value)) {
          final h when i == 0 && h > 0 => '${pct(e.value)}, back in ~$h${nb}h',
          _ => pct(e.value),
        },
      ),
  ];
  return (
    levels: {for (final m in Muscle.values) m: 1 - recovered(f[m] ?? 0)},
    key: ('100%', '0% recovered'),
    rows: rows.take(listed).toList(),
    said: 'Recovered: ${rows.map((r) => '${r.$1} ${r.$2}').join(', ')}',
  );
}

MuscleShade untrainedShade(List<Hit> hits, Day today) {
  final since = daysSince(hits, today);
  final order = byDaysSince(since);
  final rows = hits.isEmpty
      ? <(String, String)>[]
      : [
          for (final m in order)
            (
              m.label,
              switch (since[m]) {
                null => 'No sets yet',
                0 => 'Today',
                final d => plural(d, 'day'),
              },
            ),
        ];
  return (
    levels: {
      for (final m in Muscle.values)
        m: (since[m] ?? untrainedFull) / untrainedFull,
    },
    key: ('Today', '$untrainedFull days or more'),
    rows: rows.take(listed).toList(),
    said:
        'Days since trained: ${rows.map((r) => '${r.$1} ${r.$2}').join(', ')}',
  );
}

/// Home's Muscles card: the map shaded by this week's sets on the accent
/// scale, or by recovery or days since each muscle was trained on the heat
/// scale, chosen on a segmented control; a switch eases the map's colors.
/// Untrained lists Train at home under the map: a tap opens Quick log on
/// the move, How to its page.
class MusclesCard extends StatefulWidget {
  const MusclesCard({
    super.key,
    required this.state,
    required this.now,
    required this.female,
    required this.onQuickLog,
    required this.onExercise,
    this.initial = MuscleView.sets,
  });

  final AppState state;
  final Stamp now;
  final bool female;
  final OnQuickLog onQuickLog;
  final ValueChanged<String> onExercise;
  final MuscleView initial;

  @override
  State<MusclesCard> createState() => _MusclesCardState();
}

class _MusclesCardState extends State<MusclesCard> {
  late var _view = widget.initial;
  HomeMove? _move;
  var _logging = false;
  var _opened = 0;

  void _log(HomeMove move) => setState(() {
    _move = move;
    _logging = true;
    _opened++;
  });

  void _close() => setState(() => _logging = false);

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final today = widget.now.toLocalDate();
    final hits = widget.state.hits();
    final shade = switch (_view) {
      MuscleView.sets => setsShade(widget.state, today),
      MuscleView.recovery => recoveryShade(hits, widget.now),
      MuscleView.untrained => untrainedShade(hits, today),
    };
    final heat = _view != MuscleView.sets;
    final home = _view == MuscleView.untrained && widget.state.started
        ? trainAtHome(widget.state.builtins, hits, widget.now)
        : const <HomeMove>[];
    final move = _move;
    final card = Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.lg,
            children: [
              Segmented(
                [for (final v in MuscleView.values) v.label],
                _view.index,
                (i) => setState(() => _view = MuscleView.values[i]),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.md,
                children: [
                  MuscleMap(
                    levels: shade.rows.isEmpty ? const {} : shade.levels,
                    female: widget.female,
                    label: shade.rows.isEmpty ? 'No sets yet' : shade.said,
                    heat: heat,
                  ),
                  if (shade.rows.isEmpty)
                    EmptyState(
                      _view == MuscleView.sets
                          ? 'No sets yet this week'
                          : 'No sets yet',
                      'Muscles shade in as you log sets.',
                    )
                  else ...[
                    MuscleKey(shade.key.$1, to: shade.key.$2, heat: heat),
                    for (final (name, value) in shade.rows)
                      BesideOrUnder(
                        lead: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: Space.md,
                          ),
                          child: Txt(name, TextStyles.subhead),
                        ),
                        trail: Txt(
                          value,
                          TextStyles.tabularOf(TextStyles.subhead),
                          color: p.fg2,
                        ),
                      ),
                    if (home.isNotEmpty) ...[
                      const Hairline(),
                      Semantics(
                        header: true,
                        child: Txt(
                          'Train at home',
                          TextStyles.weighted(TextStyles.subhead, 600),
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, box) {
                          final under = home.any(
                            (m) => !_HomeRow.fits(
                              context,
                              widget.state,
                              m,
                              box.maxWidth,
                            ),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: Space.md,
                            children: [
                              for (final m in home)
                                _HomeRow(
                                  widget.state,
                                  m,
                                  () => _log(m),
                                  () => widget.onExercise(m.id),
                                  under: under,
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
    return Stack(
      children: [
        card,
        Sheet(
          visible: _logging,
          onDismiss: _close,
          children: [
            if (move != null)
              QuickLogSheet(
                key: ValueKey(_opened),
                state: widget.state,
                now: widget.now,
                exercise: move.id,
                start: (move.sets, move.reps),
                onClose: _close,
                onLog: (name, sets, reps, weight, right) {
                  _close();
                  widget.onQuickLog(name, sets, reps, weight, right);
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// What [m] suggests, as Quick log's button says it: sets × reps, or
/// seconds, a side when one-sided.
String homeSuggestion(AppState state, HomeMove m) {
  final sided = state.builtins.oneSided(m.id) ? m.reps : null;
  return '${m.sets} × '
      '${repsDrawn(repsText(m.reps, sided, sided, state.builtins.hold(m.id)))}';
}

/// One Train at home row: the move, its muscle and suggestion, with How to
/// and Log beside them, or [under] them when any row's text would not fit
/// beside them, so every row has one layout; a tap anywhere else on the row
/// logs too.
class _HomeRow extends StatelessWidget {
  const _HomeRow(
    this.state,
    this.move,
    this.onLog,
    this.onHow, {
    required this.under,
  });

  final AppState state;
  final HomeMove move;
  final VoidCallback onLog;
  final VoidCallback onHow;
  final bool under;

  static String _line(AppState state, HomeMove move) =>
      '${move.muscle.label} · '
      '${homeSuggestion(state, move).replaceFirst(' × ', '$nb×$nb')}';

  /// Whether [move]'s text fits on one line beside How to and Log in
  /// [width].
  static bool fits(
    BuildContext context,
    AppState state,
    HomeMove move,
    double width,
  ) =>
      math.max(
            textWidth(context, state.name(move.id), TextStyles.body),
            textWidth(
              context,
              _line(state, move),
              TextStyles.tabularOf(TextStyles.subhead),
            ),
          ) +
          Space.md +
          SmallPill.widthOf(context, 'How to') +
          Space.sm +
          SmallPill.widthOf(context, 'Log') <=
      width;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final name = state.name(move.id);
    final suggestion = homeSuggestion(state, move);
    final lead = IgnorePointer(
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(name, TextStyles.body),
              Txt(
                _line(state, move),
                TextStyles.tabularOf(TextStyles.subhead),
                color: p.fg2,
              ),
            ],
          ),
        ),
      ),
    );
    final trail = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        SmallPill('How to', onHow, label: 'How to do $name'),
        SmallPill(
          'Log',
          onLog,
          primary: true,
          label: 'Log $name, $suggestion, for ${move.muscle.label}',
        ),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -Space.sm,
          right: -Space.sm,
          top: 0,
          bottom: 0,
          child: ExcludeSemantics(
            child: Pressable(
              onTap: onLog,
              scale: 1,
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.sm),
          child: under
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.xs,
                  children: [
                    lead,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: trail,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: lead),
                    trail,
                  ],
                ),
        ),
      ],
    );
  }
}
