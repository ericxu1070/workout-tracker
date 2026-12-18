import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../exercises/library.dart';
import '../history/history_math.dart' show MuscleGroup;
import '../exercises/lift_math.dart';
import '../home/train_at_home.dart';
import '../log/app_state.dart';
import '../log/builtins.dart';
import '../log/commands.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// What the exercises offered lean toward; it orders them and hides none.
enum TrainWith {
  weights('Weights', Glyph.dumbbell),
  bodyweight('Bodyweight', Glyph.body),
  mix('A mix', Glyph.repeat);

  const TrainWith(this.label, this.glyph);

  final String label;
  final Glyph glyph;
}

/// The muscle groups a workout is built from, each the map's muscles it
/// covers; every muscle is in exactly one.
enum BodyPart {
  chest('Chest', [Muscle.chest]),
  shoulders('Shoulders', [Muscle.shoulders, Muscle.rearDelts]),
  back('Back', [Muscle.upperBack, Muscle.traps, Muscle.lowerBack]),
  biceps('Biceps', [Muscle.biceps]),
  forearms('Forearms', [Muscle.forearms]),
  triceps('Triceps', [Muscle.triceps]),
  abs('Abs', [Muscle.abs, Muscle.obliques]),
  glutes('Glutes', [Muscle.glutes, Muscle.adductors]),
  quads('Quads', [Muscle.quads]),
  hamstrings('Hamstrings', [Muscle.hamstrings]),
  calves('Calves', [Muscle.calves]);

  const BodyPart(this.label, this.muscles);

  final String label;
  final List<Muscle> muscles;

  bool get lower => index >= glutes.index;

  static BodyPart of(Muscle m) =>
      values.firstWhere((p) => p.muscles.contains(m));
}

const _full = [
  BodyPart.chest,
  BodyPart.back,
  BodyPart.shoulders,
  BodyPart.quads,
  BodyPart.hamstrings,
];
const _upper = [
  BodyPart.chest,
  BodyPart.back,
  BodyPart.shoulders,
  BodyPart.biceps,
  BodyPart.triceps,
];
const _lower = [
  BodyPart.glutes,
  BodyPart.quads,
  BodyPart.hamstrings,
  BodyPart.calves,
  BodyPart.abs,
];
const _push = [BodyPart.chest, BodyPart.shoulders, BodyPart.triceps];
const _pull = [BodyPart.back, BodyPart.biceps];
const _legs = [
  BodyPart.glutes,
  BodyPart.quads,
  BodyPart.hamstrings,
  BodyPart.calves,
];

/// The muscles suggested for each of [n] workouts a week: full body at 1
/// to 3, upper and lower at 4, push, pull and legs from 5.
List<List<BodyPart>> suggestedParts(int n) => switch (n) {
  <= 3 => List.filled(n, _full),
  4 => const [_upper, _lower, _upper, _lower],
  5 => const [_push, _pull, _legs, _upper, _lower],
  6 => const [_push, _pull, _legs, _push, _pull, _legs],
  _ => const [_push, _pull, _legs, _push, _pull, _legs, _full],
};

/// How many exercises are suggested for each muscle of a workout of
/// [parts] muscles.
int suggestedPer(int parts) => parts <= 3 ? 2 : 1;

/// A workout's name from its muscles: "Chest and triceps", or the half of
/// the body it trains past three.
String partsName(List<BodyPart> parts) {
  if (parts.isEmpty) return 'Workout';
  if (parts.length > 3) {
    final limbs = parts.where((p) => p != BodyPart.abs);
    return limbs.every((p) => !p.lower)
        ? 'Upper body'
        : limbs.every((p) => p.lower)
        ? 'Lower body'
        : 'Full body';
  }
  final words = [
    for (final (i, p) in parts.indexed) i == 0 ? p.label : lowercase(p.label),
  ];
  return words.length == 1
      ? words.single
      : '${words.take(words.length - 1).join(', ')} and ${words.last}';
}

const _variants = [
  'weighted_',
  'assisted_',
  'single_arm_',
  'single_leg_',
  'one_arm_',
];

final _catalogAt = {for (final (i, m) in Catalog.all.indexed) m.id: i};

/// The bodyweight moves that hang from a bar, push on bars or rings, or
/// roll a wheel, so need [Equipment.other] beside the body; a weighted or
/// assisted one counts as its plain move.
const needsApparatus = {
  'pull_up',
  'chin_up',
  'muscle_up',
  'scapular_pull_up',
  'negative_pull_up',
  'l_sit_pull_up',
  'archer_pull_up',
  'one_arm_pull_up',
  'inverted_row',
  'dip',
  'ring_dip',
  'hanging_knee_raise',
  'hanging_leg_raise',
  'toes_to_bar',
  'dead_hang',
  'flexed_arm_hang',
  'ab_wheel_rollout',
};

/// Whether [gear] lets the user do [id]: its equipment is there, a move on
/// a bar, rings or a wheel also needs Other, a weighted or assisted move
/// something besides the body, and the one-leg calf raise Train at home
/// logs with no weight needs only the body.
bool fitsGear(Builtins builtins, String id, Set<Equipment> gear) {
  if (id == homeGearException && gear.contains(Equipment.bodyweight)) {
    return true;
  }
  if (!gear.contains(builtins.gear(id))) return false;
  final plain = id.replaceFirst(RegExp('^(weighted|assisted)_'), '');
  return (!needsApparatus.contains(plain) || gear.contains(Equipment.other)) &&
      (plain == id || gear.any((e) => e != Equipment.bodyweight));
}

/// The exercises that train [part] first or among their main muscles and
/// that [gear] allows, best first: those [focus] leans to, then those of
/// equipment in [prefer], then at home Train at home's own, then those that
/// train it most, plain before a variant, then the catalog's order.
List<String> offeredFor(
  AppState state,
  BodyPart part, {
  required Set<Equipment> gear,
  required TrainWith focus,
  bool home = false,
  Set<Equipment> prefer = const {},
}) {
  final builtins = state.builtins;
  final ranked = <(List<int>, String)>[];
  for (final m in libraryMoves(state, const {})) {
    final primary = builtins.targets(m.id)?.primary ?? const <Muscle>[];
    final at = primary.indexWhere(part.muscles.contains);
    if (at < 0 || !fitsGear(builtins, m.id, gear)) continue;
    final body =
        builtins.gear(m.id) == Equipment.bodyweight ||
        m.id == homeGearException;
    ranked.add((
      [
        switch (focus) {
          TrainWith.weights => body ? 1 : 0,
          TrainWith.bodyweight => body ? 0 : 1,
          TrainWith.mix => 0,
        },
        prefer.isEmpty || prefer.contains(builtins.gear(m.id)) ? 0 : 1,
        home &&
                part.muscles.any(
                  (x) => homeMoves[x]?.any((h) => h.$1 == m.id) ?? false,
                )
            ? 0
            : 1,
        at,
        part.muscles.indexOf(primary[at]),
        _variants.any(m.id.startsWith) ? 1 : 0,
        _catalogAt[m.id] ?? Catalog.all.length,
      ],
      m.id,
    ));
  }
  int compare(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return 0;
  }

  return [
    for (final (_, id) in ranked..sort((a, b) => compare(a.$1, b.$1))) id,
  ];
}

/// One workout as the builder holds it: its own name (empty for the one
/// its muscles give), its muscles (null for the suggested ones), the
/// exercises picked for a muscle (a muscle left out takes the suggested
/// ones), those it started with, the order its exercises had, and the
/// exercises no muscle covers.
final class _Workout {
  _Workout(this.id, {this.title = '', this.parts});

  final String id;
  String title;
  List<BodyPart>? parts;
  final Map<BodyPart, List<String>> picks = {};
  final Map<BodyPart, List<String>> seeded = {};
  final List<String> kept = [];
  final List<String> extra = [];
}

String _letter(int i) => String.fromCharCode(65 + i % 26);

/// How much a workout's exercises are chosen for the user: a noob gets 3
/// or 4 a workout, machine and dumbbell moves first, and none of the
/// draft's; a regular keeps the draft's; a hacker may also leave a workout
/// with no muscles.
enum DayLevel { noob, regular, hacker }

/// One screen of a workout: its muscles when [part] is null, else that
/// muscle's exercises.
typedef DayScreen = ({int day, BodyPart? part});

/// "Works chest, front delts, triceps": the muscles [id] trains. The
/// shoulders a press or a fly also works are the front delts.
String? worksText(Builtins builtins, String id) => switch (builtins.targets(
  id,
)) {
  null => null,
  final t =>
    'Works ${[for (final m in t.primary) lowercase(m.label), for (final m in t.secondary) m == Muscle.shoulders ? 'front delts' : lowercase(m.label)].join(', ')}',
};

/// How many of [ids] train each muscle group by their primary muscles, an
/// exercise counted once per group, in [MuscleGroup] order; groups none
/// trains are left out.
Map<MuscleGroup, int> muscleCounts(Builtins builtins, Iterable<String> ids) {
  final n = <MuscleGroup, int>{};
  for (final id in ids) {
    for (final g in {
      for (final m in builtins.targets(id)?.primary ?? const <Muscle>[])
        MuscleGroup.ofMuscle(m),
    }) {
      n[g] = (n[g] ?? 0) + 1;
    }
  }
  return {for (final g in MuscleGroup.values) g: ?n[g]};
}

/// [counts] as a row of tags: "Chest 2".
class MuscleCounts extends StatelessWidget {
  const MuscleCounts(this.counts, {super.key});

  final Map<MuscleGroup, int> counts;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.xs,
    runSpacing: Space.xs,
    children: [
      for (final MapEntry(key: g, value: n) in counts.entries)
        Tag('${g.label} $n'),
    ],
  );
}

/// A program's workouts as the user picks their muscles and exercises,
/// shared by the builder and onboarding: each workout's screens, whether
/// one can go on, and the workouts it makes.
final class DayPlanner extends ChangeNotifier {
  DayPlanner(
    this._state,
    Program draft, {
    Set<Equipment>? gear,
    TrainWith focus = TrainWith.weights,
    bool home = false,
    this.level = DayLevel.regular,
  }) : _gear = {...(gear ?? Equipment.values)} {
    _focus = focus;
    _home = home;
    final builtins = _state().builtins;
    for (final d in draft.days) {
      final w = _Workout(d.id, title: d.title, parts: []);
      for (final s in d.slots) {
        final parts = {
          for (final m in builtins.targets(s.ex)?.primary ?? const <Muscle>[])
            BodyPart.of(m),
        };
        for (final p in parts) {
          if (!w.parts!.contains(p)) w.parts!.add(p);
        }
        if (level == DayLevel.noob) continue;
        _slots[(d.id, s.ex)] = s;
        w.kept.add(s.ex);
        if (parts.isEmpty) w.extra.add(s.ex);
        for (final p in parts) {
          (w.picks[p] ??= []).add(s.ex);
        }
      }
      w.seeded.addAll({
        for (final MapEntry(:key, :value) in w.picks.entries) key: [...value],
      });
      _workouts.add(w);
    }
    if (_workouts.isEmpty) count = 3;
  }

  final AppState Function() _state;
  final DayLevel level;
  final _workouts = <_Workout>[];
  final _slots = <(String, String), Slot>{};
  Set<Equipment> _gear;
  var _focus = TrainWith.weights;
  var _home = false;

  Set<Equipment> get gear => {..._gear};
  set gear(Set<Equipment> v) => _change(() => _gear = {...v});
  TrainWith get focus => _focus;
  set focus(TrainWith v) => _change(() => _focus = v);
  bool get home => _home;
  set home(bool v) => _change(() => _home = v);

  void _change(VoidCallback change) {
    change();
    notifyListeners();
  }

  /// How many workouts a week; more adds new ones, fewer drops the last.
  int get count => _workouts.length;
  set count(int n) => _change(() {
    while (_workouts.length < n) {
      _workouts.add(
        _Workout(
          Commands.slugId(
            'Workout ${_letter(_workouts.length)}',
            'day',
            (id) => _workouts.any((w) => w.id == id),
          ),
        ),
      );
    }
    while (_workouts.length > n) {
      _workouts.removeLast();
    }
  });

  List<DayScreen> get screens => [
    for (var i = 0; i < count; i++) ...[
      (day: i, part: null),
      for (final p in partsOf(i)) (day: i, part: p),
    ],
  ];

  /// Whether Next can leave [at]: a workout needs a muscle unless a hacker
  /// builds it.
  bool ready(DayScreen at) =>
      at.part != null || level == DayLevel.hacker || partsOf(at.day).isNotEmpty;

  List<BodyPart> partsOf(int i) =>
      _workouts[i].parts ?? suggestedParts(count)[i];

  List<int> _perPart(int n) {
    if (level != DayLevel.noob) return List.filled(n, suggestedPer(n));
    final total = n == 3 ? 3 : 4;
    return [for (var k = 0; k < n; k++) total ~/ n + (k < total % n ? 1 : 0)];
  }

  /// Workout [i]'s muscles, each with the exercises it offers (less those
  /// an earlier muscle of the workout took, unless picked for this one too),
  /// the suggested ones (those it started with, else the best offered) and
  /// the picked ones.
  List<
    ({
      BodyPart part,
      List<String> offered,
      List<String> suggested,
      List<String> picked,
    })
  >
  _plan(int i) {
    final w = _workouts[i];
    final parts = partsOf(i);
    final per = _perPart(parts.length);
    final taken = <String>{};
    return [
      for (final (k, p) in parts.indexed)
        () {
          final own = w.picks[p] ?? const [];
          final offered = [
            for (final id in offeredFor(
              _state(),
              p,
              gear: _gear,
              focus: _focus,
              home: _home,
              prefer: level == DayLevel.noob
                  ? const {Equipment.machine, Equipment.dumbbell}
                  : const {},
            ))
              if (!taken.contains(id) || own.contains(id)) id,
          ];
          final before = [
            for (var j = 0; j < i; j++)
              if (partsOf(j).contains(p)) j,
          ].length;
          final suggested = switch (w.seeded[p]) {
            final start? => [
              for (final id in start)
                if (offered.contains(id)) id,
            ],
            null => [
              for (var n = 0; n < per[k] && n < offered.length; n++)
                offered[(before % 2 * per[k] + n) % offered.length],
            ],
          };
          final picked = switch (w.picks[p]) {
            final own? => [
              for (final id in own)
                if (offered.contains(id)) id,
            ],
            null => suggested,
          };
          taken.addAll(picked);
          return (
            part: p,
            offered: offered,
            suggested: suggested,
            picked: picked,
          );
        }(),
    ];
  }

  List<String> exercisesOf(int i) {
    final w = _workouts[i];
    final all = {for (final m in _plan(i)) ...m.picked, ...w.extra};
    return [
      for (final id in w.kept)
        if (all.contains(id)) id,
      for (final id in all)
        if (!w.kept.contains(id)) id,
    ];
  }

  String _baseName(int i) => switch (_workouts[i].title.trim()) {
    '' => partsName(partsOf(i)),
    final t => t,
  };

  /// [i]'s name from its muscles, lettered in order among the saved
  /// workouts that share it.
  String derived(int i) {
    final base = partsName(partsOf(i));
    final same = [
      for (var j = 0; j < count; j++)
        if (_baseName(j) == base && (j == i || exercisesOf(j).isNotEmpty)) j,
    ];
    return same.length > 1 ? '$base ${_letter(same.indexOf(i))}' : base;
  }

  /// The name the user gave workout [i], empty for its [derived] one.
  String ownTitle(int i) => _workouts[i].title;

  String titleOf(int i) => switch (_workouts[i].title.trim()) {
    '' => derived(i),
    final t => t,
  };

  void rename(int i, String title) => _change(() => _workouts[i].title = title);

  Slot slotOf(String day, String ex) =>
      _slots[(day, ex)] ?? Commands.suggestedSlot(_state(), ex);

  void setSlot(String day, String ex, Slot Function(Slot) edit) =>
      _change(() => _slots[(day, ex)] = edit(slotOf(day, ex)));

  /// Every workout, an empty one included.
  List<ProgramDay> get allDays => [
    for (final (i, w) in _workouts.indexed)
      ProgramDay(w.id, titleOf(i), [
        for (final ex in exercisesOf(i)) slotOf(w.id, ex),
      ]),
  ];

  /// The workouts that have exercises, the ones a program keeps.
  List<ProgramDay> get days => [
    for (final d in allDays)
      if (d.slots.isNotEmpty) d,
  ];

  void togglePart(int i, BodyPart p) => _change(() {
    final now = partsOf(i);
    _workouts[i].parts = [
      for (final q in BodyPart.values)
        if ((q == p) != now.contains(q)) q,
    ];
  });

  /// Checks [id] on [p]'s screen of workout [i], or unchecks it from the
  /// workout, so it leaves every muscle's screen it was on.
  void togglePick(int i, BodyPart p, String id) {
    final now = _plan(i).firstWhere((m) => m.part == p).picked;
    if (now.contains(id)) return remove(i, id);
    _change(() => _workouts[i].picks[p] = [...now, id]);
  }

  void remove(int i, String id) => _change(() {
    final w = _workouts[i];
    for (final m in _plan(i)) {
      w.picks[m.part] = [
        for (final x in m.picked)
          if (x != id) x,
      ];
    }
    w.extra.remove(id);
  });
}

/// A guided screen: [over] it in grey, its large [title], then [children],
/// above [bottom].
class GuideFrame extends StatelessWidget {
  const GuideFrame(
    this.title,
    this.children, {
    super.key,
    this.over,
    required this.bottom,
  });

  final String title;
  final String? over;
  final List<Widget> children;
  final Widget bottom;

  @override
  Widget build(BuildContext context) => PageFrame(
    bottom: bottom,
    children: [
      const SizedBox(height: Space.sm),
      if (over case final o?)
        Txt(o, TextStyles.subhead, color: RepsilonTheme.of(context).fg2),
      Semantics(header: true, child: Txt(title, TextStyles.largeTitle)),
      const SizedBox(height: Space.xxl),
      ...children,
    ],
  );
}

/// One of [planner]'s screens [at]: a workout's muscles on the map and as
/// buttons with its name, or one muscle's exercises, above [bottom].
class DayPage extends StatelessWidget {
  const DayPage(
    this.planner,
    this.at, {
    super.key,
    required this.bottom,
    this.female = false,
  });

  final DayPlanner planner;
  final DayScreen at;
  final Widget bottom;
  final bool female;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: planner,
    builder: (context, _) => switch (at.part) {
      null => _muscles(context),
      final part => _exercises(context, part),
    },
  );

  Widget _muscles(BuildContext context) {
    final i = at.day;
    final parts = planner.partsOf(i);
    return GuideFrame(
      'Which muscles?',
      over: planner.titleOf(i),
      bottom: bottom,
      [
        MuscleMap(
          levels: {
            for (final p in parts)
              for (final m in p.muscles) m: 1.0,
          },
          female: female,
          label: 'Body map',
          onPick: (m) => planner.togglePart(i, BodyPart.of(m)),
        ),
        const SizedBox(height: Space.xl),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final p in BodyPart.values)
              FilterChip(
                p.label,
                parts.contains(p),
                () => planner.togglePart(i, p),
              ),
          ],
        ),
        if (muscleCounts(planner._state().builtins, planner.exercisesOf(i))
            case final counts when counts.isNotEmpty) ...[
          const GroupHeader('Exercises'),
          MuscleCounts(counts),
        ],
        const GroupHeader('Name'),
        NameField(
          planner.ownTitle(i),
          (v) => planner.rename(i, v),
          placeholder: planner.derived(i),
          selectAll: true,
          max: Commands.splitNameMax,
        ),
      ],
    );
  }

  Widget _exercises(BuildContext context, BodyPart part) {
    final p = RepsilonTheme.of(context);
    final i = at.day;
    final state = planner._state();
    final m = planner._plan(i).firstWhere((m) => m.part == part);
    return GuideFrame(
      'Which ${lowercase(part.label)} exercises?',
      over: planner.titleOf(i),
      bottom: bottom,
      [
        if (m.offered.isEmpty)
          Txt(
            'No ${lowercase(part.label)} exercises fit your equipment',
            TextStyles.body,
            color: p.fg2,
          )
        else
          Group(
            children: [
              for (final (n, id) in m.offered.indexed)
                Semantics(
                  key: ValueKey(id),
                  selected: m.picked.contains(id),
                  child: FigureRow(
                    id: id,
                    name: state.name(id),
                    detail: worksText(state.builtins, id),
                    first: n == 0,
                    picked: m.picked.contains(id),
                    trailing: m.suggested.contains(id)
                        ? Txt('Suggested', TextStyles.footnote, color: p.accent)
                        : null,
                    onTap: () => planner.togglePick(i, part, id),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
