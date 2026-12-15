import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/muscles.dart';
import '../log/recovery.dart';
import '../log/time.dart';
import '../stretch/stretch_coach.dart';
import '../ui/components.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../ui/format.dart';
import '../workout/pickers.dart' show OnQuickLog;
import 'hold_timer.dart';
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
/// Untrained lists Train at home under the map: a move's name opens its
/// page, and Log logs its suggestion at once, or opens [HoldTimer] for a
/// hold, voiced by [coach].
class MusclesCard extends StatefulWidget {
  const MusclesCard({
    super.key,
    required this.state,
    required this.now,
    required this.female,
    required this.onQuickLog,
    required this.onExercise,
    required this.coach,
    this.initial = MuscleView.sets,
  });

  final AppState state;
  final Stamp now;
  final bool female;
  final OnQuickLog onQuickLog;
  final ValueChanged<String> onExercise;
  final StretchCoach Function() coach;
  final MuscleView initial;

  @override
  State<MusclesCard> createState() => _MusclesCardState();
}

class _MusclesCardState extends State<MusclesCard> {
  late var _view = widget.initial;
  HomeMove? _hold;
  var _holding = false;
  var _opened = 0;

  void _log(HomeMove m) {
    final b = widget.state.builtins;
    if (b.hold(m.id)) {
      setState(() {
        _hold = m;
        _holding = true;
        _opened++;
      });
    } else {
      widget.onQuickLog(
        widget.state.name(m.id),
        m.sets,
        m.reps,
        null,
        b.oneSided(m.id) ? m.reps : null,
      );
    }
  }

  void _close() => setState(() => _holding = false);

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
    final hold = _hold;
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
                      for (final m in home)
                        _HomeRow(
                          widget.state,
                          m,
                          () => _log(m),
                          () => widget.onExercise(m.id),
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
          visible: _holding,
          onDismiss: _close,
          children: [
            if (hold != null)
              HoldTimer(
                key: ValueKey(_opened),
                name: widget.state.name(hold.id),
                seconds: hold.reps,
                oneSided: widget.state.builtins.oneSided(hold.id),
                coach: widget.coach,
                running: _holding,
                onCancel: _close,
                onHeld: (left, right) {
                  _close();
                  widget.onQuickLog(
                    widget.state.name(hold.id),
                    1,
                    left,
                    null,
                    right,
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// One Train at home row: the move's name and the muscle it is listed for,
/// a tap on them opening its page, and Log beside them on the same line at
/// any width and text size, the name wrapping first.
class _HomeRow extends StatelessWidget {
  const _HomeRow(this.state, this.move, this.onLog, this.onHow);

  final AppState state;
  final HomeMove move;
  final VoidCallback onLog;
  final VoidCallback onHow;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final name = state.name(move.id);
    return Row(
      children: [
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -Space.sm,
                right: 0,
                top: 0,
                bottom: 0,
                child: Pressable(
                  onTap: onHow,
                  scale: 1,
                  label: '$name, how to',
                  child: const SizedBox.expand(),
                ),
              ),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      0,
                      Space.sm,
                      Space.sm,
                      Space.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(name, TextStyles.body),
                        Txt(
                          move.muscle.label,
                          TextStyles.subhead,
                          color: p.fg2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: Space.sm),
        SmallPill(
          'Log',
          onLog,
          primary: true,
          label: 'Log $name',
          writes: true,
        ),
      ],
    );
  }
}
