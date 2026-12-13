import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/muscles.dart';
import '../log/recovery.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/muscle_map.dart';
import '../ui/theme.dart';
import '../ui/format.dart';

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
  final order = Muscle.values.toList()
    ..sort(
      (a, b) => switch ((since[b] ?? 1 << 30).compareTo(since[a] ?? 1 << 30)) {
        0 => a.index.compareTo(b.index),
        final c => c,
      },
    );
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
class MusclesCard extends StatefulWidget {
  const MusclesCard({
    super.key,
    required this.state,
    required this.now,
    required this.female,
    this.initial = MuscleView.sets,
  });

  final AppState state;
  final Stamp now;
  final bool female;
  final MuscleView initial;

  @override
  State<MusclesCard> createState() => _MusclesCardState();
}

class _MusclesCardState extends State<MusclesCard> {
  late var _view = widget.initial;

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
    return Group(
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
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
