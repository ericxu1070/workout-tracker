import 'package:flutter/widgets.dart';

import '../history/history_math.dart' show MuscleGroup, setsLine;
import '../log/app_state.dart';
import '../log/commands.dart';
import '../engine/programs.dart' show Slot;
import '../log/events.dart';
import '../log/load.dart';
import '../log/muscles.dart' show Muscle;
import '../log/picks.dart';
import '../log/stats.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'format.dart';

const _plain = {
  'àáâãäåā': 'a',
  'çćč': 'c',
  'èéêëēęě': 'e',
  'ìíîïī': 'i',
  'ñńň': 'n',
  'òóôõöøō': 'o',
  'ùúûüūů': 'u',
  'ýÿ': 'y',
  'śš': 's',
  'źżž': 'z',
};
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// [s] lowercased, accents dropped, and only its letters and digits kept.
String fold(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final base = _plain.entries.where((e) => e.key.contains(c)).firstOrNull;
    if (base != null) {
      b.write(base.value);
    } else if (_letterOrDigit.hasMatch(c)) {
      b.write(c);
    }
  }
  return b.toString();
}

/// Whether [query] finds the exercise [name] (or its [id]), forgiving case,
/// accents, spacing, hyphens and a plural "s"; punctuation alone finds
/// nothing.
bool matches(String query, String name, String id) {
  var q = fold(query);
  if (q.length > 3 && q.endsWith('s')) q = q.substring(0, q.length - 1);
  if (q.isEmpty && query.trim().isNotEmpty) return false;
  return fold(name).contains(q) || fold(id).contains(q);
}

int _within(int n, Range r) => n < r.first
    ? r.first
    : n > r.last
    ? r.last
    : n;

/// The sets a quick log of an exercise never quick-logged starts at: one,
/// as a one-off set is logged one at a time (Eric 2026-12-16).
const quickSetsDefault = 1;

/// What a quick log of [exercise] starts from: its last quick log's sets,
/// reps and weight; else [quickSetsDefault] sets at its last
/// logged reps and weight (added weight or help for a bodyweight move, as
/// typed), or 10 reps and none. A hold's reps are seconds, 30 when none is
/// logged.
(int, int, int?) quickDefaults(AppState state, String exercise) {
  final quick = lastQuickSets(state, exercise);
  final sets = _within(
    quick.isEmpty ? quickSetsDefault : quick.length,
    Commands.quickSets,
  );
  final hold = state.builtins.hold(exercise);
  for (final s
      in quick.isEmpty ? state.records.reversed.map((r) => r.sets) : [quick]) {
    final last = s.where((x) => x.exercise == exercise && x.done).firstOrNull;
    if (last == null) continue;
    final w = last.addedLb?.abs().toInt() ?? last.weight;
    return (
      sets,
      _within(
        last.left ?? last.count,
        hold ? Commands.quickSeconds : Commands.quickReps,
      ),
      w == 0 ? null : w,
    );
  }
  return (sets, hold ? 30 : 10, null);
}

/// The Swap sheet's chips for [ex]: its primary muscles, then the other
/// primary muscles of the day it is in, each once; and the ones it opens
/// filtered to, its own, else the day's.
({List<Muscle> chips, Set<Muscle> own}) swapMuscles(
  AppState state,
  Exercise ex,
) {
  List<Muscle> of(String id) =>
      state.builtins.targets(id)?.primary ?? const <Muscle>[];
  final own = of(ex.swappedFrom ?? ex.id);
  final chips = {
    ...own,
    for (final s in state.active?.day.slots ?? const <Slot>[]) ...of(s.ex),
  }.toList();
  return (chips: chips, own: own.isEmpty ? chips.toSet() : own.toSet());
}

/// [ids]' names in the order they fit a swap of [ex]: one the slot was
/// swapped to before first, the most swaps first; then the more
/// primary muscles a move shares with [ex] the sooner; among those, one
/// logged often first, then one whose equipment the program
/// already uses, then the catalog's order.
List<String> bySwapFit(AppState state, Exercise ex, Iterable<String> ids) {
  final picks = swapPicks(state, (ex.swappedFrom ?? ex.id, ex.tier));
  final own =
      (state.builtins.targets(ex.swappedFrom ?? ex.id)?.primary ??
              const <Muscle>[])
          .toSet();
  final gear = {
    for (final d in state.program.days)
      for (final s in state.slots(state.program, d)) state.builtins.gear(s.ex),
  };
  final order = {for (final (i, id) in state.moves.keys.indexed) id: i};
  List<int> fit(String id) {
    final (swapped, swaps) = swappedFirst(picks, id);
    final (often, times) = loggedFirst(picks, id);
    return [
      swapped,
      swaps,
      -(state.builtins.targets(id)?.primary ?? const <Muscle>[])
          .where(own.contains)
          .length,
      often,
      times,
      gear.contains(state.builtins.gear(id)) ? 0 : 1,
      order[id] ?? order.length,
    ];
  }

  final keyed = [for (final id in ids) (id, fit(id))]
    ..sort((a, b) {
      for (final (i, x) in a.$2.indexed) {
        if (x != b.$2[i]) return x - b.$2[i];
      }
      return 0;
    });
  return [for (final (id, _) in keyed) state.name(id)];
}

/// The Swap sheet: a search for what replaces [ex] in this workout, or, with
/// [create], whether to make the typed name a new exercise. With nothing
/// typed it lists the exercises of the muscles in [filter], at first
/// [swapMuscles]' own, best fit first ([bySwapFit]); a chip adds or drops a
/// muscle, and Show all exercises clears them ([onFilter]).
List<Widget> swapSheet(
  AppState state,
  Exercise ex,
  String name,
  bool create,
  Set<Muscle>? filter,
  void Function(String name, bool create) update,
  ValueChanged<Set<Muscle>> onFilter,
  ValueChanged<String> confirm,
) {
  final q = name.trim();
  if (create) {
    return [
      SheetTitle('Create “$q”?'),
      CancelOr('Create', () => update(name, false), () => confirm(q)),
    ];
  }
  final original = state.name(ex.swappedFrom ?? ex.id);
  final lower = q.toLowerCase();
  final found = [
    for (final m in state.moves.values)
      if (q.isNotEmpty &&
          m.name.toLowerCase().contains(lower) &&
          m.name.toLowerCase() != lower &&
          Commands.swap(state, ex, m.name, keepSets: true).isNotEmpty)
        m.name,
  ];
  final muscles = swapMuscles(state, ex);
  final groups = filter ?? muscles.own;
  final listed = q.isNotEmpty
      ? const <String>[]
      : bySwapFit(state, ex, [
          for (final m in state.moves.values)
            if (m.id != ex.id &&
                (groups.isEmpty ||
                    (state.builtins.targets(m.id)?.primary ?? const []).any(
                      groups.contains,
                    )) &&
                Commands.swap(state, ex, m.name, keepSets: true).isNotEmpty)
              m.id,
        ]);
  final picks = [
    if (ex.swappedFrom != null && q.isEmpty) ('Back to $original', original),
    for (final m in found.take(4)) (m, m),
    for (final m in listed) (m, m),
  ];
  final events = Commands.swap(state, ex, q, keepSets: true);
  final creates = events.any((e) => e is ExerciseDefine);
  final learned = swapPicks(state, (ex.swappedFrom ?? ex.id, ex.tier));
  return [
    SheetTitle('Swap ${ex.name.toLowerCase()}'),
    SearchField(
      name,
      (v) => update(v.length > 40 ? v.substring(0, 40) : v, false),
    ),
    if (q.isEmpty)
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          spacing: Space.sm,
          children: [
            for (final g in muscles.chips)
              FilterChip(
                g.label,
                groups.contains(g),
                () => onFilter(
                  groups.contains(g)
                      ? ({...groups}..remove(g))
                      : {...groups, g},
                ),
              ),
            if (groups.isNotEmpty)
              SmallPill('Show all exercises', () => onFilter(const {})),
          ],
        ),
      ),
    Suggestions(
      picks,
      confirm,
      tags: {
        for (final m in state.moves.values)
          if (oftenPicked(learned, m.id)) m.name: 'You often pick this',
      },
    ),
    PillButton(
      q.isEmpty
          ? 'Swap exercise'
          : creates
          ? 'Create “$q”'
          : 'Swap for $q',
      () => creates ? update(name, true) : confirm(q),
      primary: !creates || picks.isEmpty,
      enabled: events.isNotEmpty,
      onSurface: true,
      writes: !creates,
    ),
  ];
}

/// Recent exercises and a search of every exercise; a pick calls
/// [onSelect]. With [onCreate], a typed name no exercise has can be added.
class AddExerciseSheet extends StatefulWidget {
  const AddExerciseSheet({
    super.key,
    required this.state,
    required this.onSelect,
    required this.onDismiss,
    this.title = 'Add exercise',
    this.onCreate,
    this.exclude = const {},
  });

  final AppState state;
  final ValueChanged<String> onSelect;
  final VoidCallback onDismiss;
  final String title;
  final ValueChanged<String>? onCreate;
  final Set<String> exclude;

  @override
  State<AddExerciseSheet> createState() => _AddExerciseSheetState();
}

class _AddExerciseSheetState extends State<AddExerciseSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final AddExerciseSheet(:state, :exclude, :onSelect, :onCreate) = widget;
    final recents = [
      for (final id in pickedExercises(state))
        if (!exclude.contains(id)) id,
    ];
    final all = [
      for (final m in state.moves.values)
        if (!exclude.contains(m.id)) m,
    ];
    final blank = _query.trim().isEmpty;
    final shown = blank
        ? all
        : [
            for (final m in all)
              if (matches(_query, m.name, m.id)) m,
          ];
    final typed = _query.trim().replaceAll(RegExp(r'\s+'), ' ');
    final offer =
        onCreate != null &&
        typed.isNotEmpty &&
        !all.any((m) => m.name.toLowerCase() == typed.toLowerCase());
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 500),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Txt(widget.title, TextStyles.title2),
                ),
              ),
              SmallPill('Close', widget.onDismiss),
            ],
          ),
          const SizedBox(height: Space.md),
          SearchField(_query, (v) => setState(() => _query = v)),
          const SizedBox(height: Space.md),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (recents.isNotEmpty && blank) ...[
                    Txt('Recent exercises', TextStyles.footnote, color: p.fg2),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final id in recents)
                          Pressable(
                            onTap: () => onSelect(id),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                            fill: p.fill,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.md,
                                vertical: Space.sm,
                              ),
                              child: Txt(
                                state.name(id),
                                TextStyles.subhead,
                                color: p.accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: Space.lg),
                  ],
                  if (offer) ...[
                    Group(
                      children: [
                        GroupRow(
                          first: true,
                          onTap: () => onCreate(typed),
                          children: [
                            GlyphIcon(Glyph.plus, color: p.accent),
                            const SizedBox(width: Space.md),
                            Expanded(
                              child: Txt(
                                'Add “$typed”',
                                TextStyles.headline,
                                color: p.accent,
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.lg),
                  ],
                  Txt('All exercises', TextStyles.footnote, color: p.fg2),
                  const SizedBox(height: Space.sm),
                  Group(
                    children: [
                      for (final (i, m) in shown.indexed)
                        GroupRow(
                          first: i == 0,
                          onTap: () => onSelect(m.id),
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Txt(m.name, TextStyles.headline),
                                  Txt(
                                    MuscleGroup.of(m.id).label,
                                    TextStyles.footnote,
                                    color: p.fg2,
                                  ),
                                ],
                              ),
                            ),
                            GlyphIcon(
                              Glyph.chevronRight,
                              color: p.fg3,
                              size: Sizes.chevron,
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef OnQuickLog = void Function(
  String name,
  int sets,
  int reps,
  int? weight,
  int? right,
);

/// What a quick log wrote, as the bar after it says it ("Saved Push-up ·
/// 3 × 10"), and its undo, which clears the one-off it wrote and nothing
/// else; null when it wrote no sets.
(String, List<Event> Function(AppState))? quickLogged(
  AppState before,
  List<Entry> written,
) {
  final id = written.map((e) => e.event).whereType<OneOff>().firstOrNull?.id;
  final after = written.fold(before, (s, e) => s.apply(e));
  return switch (after.oneOffs[id]) {
    null => null,
    final r => (
      'Saved ${setsLine(after, r)}',
      (now) => Commands.delete(now, WorkoutDeletion(r.id)),
    ),
  };
}

/// A quick log: an exercise from the catalog (or a new one), sets × reps and
/// an optional weight, logged as one-off sets done just now. It opens on the
/// exercise list; closing that before any pick calls [onClose]. [exercise]
/// opens it on one, and [single] on one set of one rep: a max attempt.
class QuickLogSheet extends StatefulWidget {
  const QuickLogSheet({
    super.key,
    required this.state,
    required this.now,
    required this.onClose,
    required this.onLog,
    this.exercise,
    this.single = false,
  });

  final AppState state;
  final Stamp now;
  final VoidCallback onClose;
  final OnQuickLog onLog;
  final String? exercise;
  final bool single;

  @override
  State<QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends State<QuickLogSheet> {
  String? _name;
  bool _picking = true;
  String _sets = '';
  String _reps = '';
  String _weight = '';
  String _right = '';

  @override
  void initState() {
    super.initState();
    if (widget.exercise case final id?) {
      final (n, r, w) = quickDefaults(widget.state, id);
      _fill(widget.state.name(id), widget.single ? (1, 1, w) : (n, r, w));
    } else if (lastQuickLog(widget.state) case final id?) {
      _fill(widget.state.name(id), quickDefaults(widget.state, id));
    }
  }

  static String _digits(String s, int n) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > n ? d.substring(0, n) : d;
  }

  static int? _in(String s, Range r) => switch (int.tryParse(s)) {
    final n? when n >= r.first && n <= r.last => n,
    _ => null,
  };

  void _fill(String name, (int, int, int?) d) {
    _name = name;
    _sets = '${d.$1}';
    _reps = '${d.$2}';
    _weight = d.$3?.toString() ?? '';
    _right = '';
    _picking = false;
  }

  void _start(String name, (int, int, int?) d) =>
      setState(() => _fill(name, d));

  Widget _field(
    String label,
    String value,
    String placeholder,
    ValueChanged<String> onChanged,
    WheelRange wheel,
  ) => GroupRow(
    first: false,
    children: [
      Expanded(
        child: BesideOrUnder(
          lead: Txt(label, TextStyles.body),
          trail: NumberField(
            value,
            onChanged,
            label: label,
            placeholder: placeholder,
            wheel: wheel,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (_picking) {
      return AddExerciseSheet(
        state: state,
        title: 'Quick log',
        onSelect: (id) {
          _start(state.name(id), quickDefaults(state, id));
        },
        onDismiss: () =>
            _name == null ? widget.onClose() : setState(() => _picking = false),
        onCreate: (typed) => _start(typed, (quickSetsDefault, 10, null)),
      );
    }
    final p = RepsilonTheme.of(context);
    final name = _name;
    final id = name == null
        ? null
        : state.moves.values
              .where((m) => m.name.toLowerCase() == name.toLowerCase())
              .firstOrNull
              ?.id;
    final bodyweight = id != null && state.builtins.calisthenics(id);
    final hold = id != null && state.builtins.hold(id);
    final oneSided = id != null && state.builtins.oneSided(id);
    final counts = hold ? Commands.quickSeconds : Commands.quickReps;
    final unit = hold ? 'Seconds' : 'Reps';
    final dflt = hold ? '30' : '10';
    final wheel = WheelRange(counts.first, counts.last, start: int.parse(dflt));
    final step = id == null ? 5 : state.step(id).gcd(5);
    final nSets = _in(_sets, Commands.quickSets);
    final nReps = _in(_reps, counts);
    final nRight = !oneSided
        ? null
        : _right.isEmpty
        ? nReps
        : _in(_right, counts);
    final ready =
        name != null &&
        nSets != null &&
        nReps != null &&
        (!oneSided || nRight != null);
    final bw = state.snapshotBodyweight(widget.now);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitle('Quick log'),
        const SizedBox(height: Space.lg),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: () => setState(() => _picking = true),
              children: [
                Expanded(
                  child: BesideOrUnder(
                    lead: Txt('Exercise', TextStyles.body),
                    trail: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: Space.sm,
                            ),
                            child: Txt(
                              name ?? 'Choose',
                              TextStyles.body,
                              color: name == null ? p.accent : p.fg2,
                              align: TextAlign.end,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: Space.xs,
                          ),
                          child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            _field(
              'Sets',
              _sets,
              '$quickSetsDefault',
              (v) => setState(() => _sets = _digits(v, 2)),
              WheelRange(
                Commands.quickSets.first,
                Commands.quickSets.last,
                start: quickSetsDefault,
              ),
            ),
            if (!oneSided)
              _field(
                unit,
                _reps,
                dflt,
                (v) => setState(() => _reps = _digits(v, 3)),
                wheel,
              )
            else
              GroupRow(
                first: false,
                children: [
                  Expanded(
                    child: BesideOrUnder(
                      lead: Txt(unit, TextStyles.body),
                      trail: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: Space.sm,
                        children: [
                          NumberField(
                            _reps,
                            (v) => setState(() => _reps = _digits(v, 3)),
                            label: 'Left ${unit.toLowerCase()}',
                            placeholder: dflt,
                            wheel: wheel,
                            mark: 'L',
                          ),
                          NumberField(
                            _right,
                            (v) => setState(() => _right = _digits(v, 3)),
                            label: 'Right ${unit.toLowerCase()}',
                            placeholder: _reps.isEmpty ? dflt : _reps,
                            wheel: WheelRange(
                              counts.first,
                              counts.last,
                              start: nReps ?? int.parse(dflt),
                            ),
                            mark: 'R',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            _field(
              bodyweight ? 'Added weight, lb' : 'Weight, lb',
              _weight,
              bodyweight ? '0' : 'None',
              (v) => setState(() => _weight = _digits(v, 4)),
              WheelRange(step, maxLb, step: step),
            ),
          ],
        ),
        if (bw != null && bodyweight && !hold)
          GroupFooter(
            'Your body weight, ${bw.toStringAsFixed(1)} lb, counts as the load, '
            'plus anything added.',
          ),
        const SizedBox(height: Space.lg),
        PillButton(
          ready
              ? 'Log $nSets × ${repsDrawn(repsText(nReps, oneSided ? nReps : null, nRight, hold))}'
              : 'Log',
          () {
            if (!ready) return;
            final w = int.tryParse(_weight);
            widget.onLog(
              name,
              nSets,
              nReps,
              w != null && w > 0 ? w : null,
              nRight,
            );
          },
          primary: true,
          enabled: ready,
          writes: true,
        ),
      ],
    );
  }
}
