import 'package:flutter/widgets.dart';

import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../exercises/library.dart';
import '../exercises/lift_math.dart';
import '../home/train_at_home.dart';
import '../log/app_state.dart';
import '../log/builtins.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/muscles.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/muscle_map.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'rows.dart';
import 'settings_nav.dart';

/// The guided builder's kinds of screen, one decision each, in order.
enum BuildStep {
  where,
  home,
  equipment,
  focus,
  week,
  muscles,
  exercises,
  review,
}

/// Where the user trains, the equipment that place starts with, and the
/// focus it suggests.
enum Place {
  gym('Gym', Glyph.dumbbell, Equipment.values, TrainWith.weights),
  bodyweight('Bodyweight only', Glyph.body, [
    Equipment.bodyweight,
  ], TrainWith.bodyweight),
  light('Light weights', Glyph.weight, [
    Equipment.dumbbell,
    Equipment.bodyweight,
    Equipment.other,
  ], TrainWith.mix),
  homeGym('Home gym', Glyph.dumbbell, [
    Equipment.barbell,
    Equipment.dumbbell,
    Equipment.bodyweight,
    Equipment.other,
  ], TrainWith.weights);

  const Place(this.label, this.glyph, this.gear, this.focus);

  final String label;
  final Glyph glyph;
  final List<Equipment> gear;
  final TrainWith focus;

  bool get home => this != gym;
}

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
  biceps('Biceps', [Muscle.biceps, Muscle.forearms]),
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
/// that [gear] allows, best first: those [focus] leans to, then at home
/// Train at home's own, then those that train it most, plain before a
/// variant, then the catalog's order.
List<String> offeredFor(
  AppState state,
  BodyPart part, {
  required Set<Equipment> gear,
  required TrainWith focus,
  bool home = false,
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

/// A new program's draft: empty from scratch, or a copy of preset [from].
Program programDraft(AppState state, [String? from]) {
  if (from == null) return const Program('', '', []);
  final preset = Programs.of(from);
  return Program('', '', [
    for (final d in preset.days)
      ProgramDay(d.id, d.title, [
        for (final s in state.slots(preset, d))
          Slot(
            s.ex,
            Tier.custom,
            state.builtins.hold(s.ex) ? Wave.hold : Wave.defaultWave,
          ),
      ]),
  ], preset.id);
}

/// One workout as the builder holds it: its own name (empty for the one
/// its muscles give), its muscles (null for the suggested ones), the
/// exercises picked for a muscle (a muscle left out takes the suggested
/// ones), the order its exercises had, and the exercises no muscle covers.
final class _Workout {
  _Workout(
    this.id, {
    this.title = '',
    this.parts,
    Map<BodyPart, List<String>>? picks,
    this.kept = const [],
    List<String>? extra,
  }) : picks = picks ?? {},
       extra = extra ?? [];

  final String id;
  String title;
  List<BodyPart>? parts;
  final Map<BodyPart, List<String>> picks;
  final List<String> kept;
  final List<String> extra;
}

typedef BuildAt = ({BuildStep step, int day, BodyPart? part});

String _letter(int i) => String.fromCharCode(65 + i % 26);

/// Builds or edits a custom program one screen at a time and saves it from
/// the review; [onSaved] gets its id. A program saved new is put in use.
class ProgramBuilder extends StatefulWidget {
  const ProgramBuilder({
    super.key,
    required this.nav,
    required this.draft,
    this.start = BuildStep.where,
    this.onSaved,
  });

  final SettingsNav nav;
  final Program draft;
  final BuildStep start;
  final ValueChanged<String>? onSaved;

  @override
  State<ProgramBuilder> createState() => _ProgramBuilderState();
}

class _ProgramBuilderState extends State<ProgramBuilder> {
  var _forward = true;
  late var _place = widget.start == BuildStep.home
      ? Place.bodyweight
      : Place.gym;
  Set<Equipment>? _ownGear;
  TrainWith? _ownFocus;
  late var _name = _editing ? widget.draft.name : '';
  final _slots = <(String, String), Slot>{};
  late final _workouts = _fromDraft();
  late final BuildAt _start = _screens.firstWhere(
    (s) => s.step == widget.start,
    orElse: () => _screens.first,
  );
  late BuildAt _at = _start;
  BuildAt? _detour;
  var _touched = false;
  var _sheetOpen = false;
  ShowSheet? _show;

  AppState get _state => widget.nav.model.state;
  bool get _editing => _state.customPrograms.containsKey(widget.draft.id);
  Set<Equipment> get _gear => _ownGear ?? {..._place.gear};
  TrainWith get _focus => _ownFocus ?? _place.focus;

  List<_Workout> _fromDraft() {
    final builtins = _state.builtins;
    return [
      for (final d in widget.draft.days)
        () {
          final w = _Workout(
            d.id,
            title: d.title,
            parts: [],
            kept: [for (final s in d.slots) s.ex],
          );
          for (final s in d.slots) {
            _slots[(d.id, s.ex)] = s;
            switch (builtins.targets(s.ex)?.primary.firstOrNull) {
              case final m?:
                final p = BodyPart.of(m);
                if (!w.parts!.contains(p)) w.parts!.add(p);
                (w.picks[p] ??= []).add(s.ex);
              case null:
                w.extra.add(s.ex);
            }
          }
          return w;
        }(),
      if (widget.draft.days.isEmpty)
        for (var i = 0; i < 3; i++) _newWorkout(i, const []),
    ];
  }

  _Workout _newWorkout(int i, List<_Workout> others) => _Workout(
    Commands.slugId(
      'Workout ${_letter(i)}',
      'day',
      (id) => others.any((w) => w.id == id),
    ),
  );

  List<BuildAt> get _screens => [
    (step: BuildStep.where, day: 0, part: null),
    if (_place.home) (step: BuildStep.home, day: 0, part: null),
    (step: BuildStep.equipment, day: 0, part: null),
    (step: BuildStep.focus, day: 0, part: null),
    (step: BuildStep.week, day: 0, part: null),
    for (var i = 0; i < _workouts.length; i++) ...[
      (step: BuildStep.muscles, day: i, part: null),
      for (final p in _partsOf(i)) (step: BuildStep.exercises, day: i, part: p),
    ],
    (step: BuildStep.review, day: 0, part: null),
  ];

  List<BodyPart> _partsOf(int i) =>
      _workouts[i].parts ?? suggestedParts(_workouts.length)[i];

  List<String> _offered(BodyPart p, Set<String> taken) => [
    for (final id in offeredFor(
      _state,
      p,
      gear: _gear,
      focus: _focus,
      home: _place.home,
    ))
      if (!taken.contains(id)) id,
  ];

  /// Workout [i]'s muscles, each with the exercises it offers (less those
  /// an earlier muscle of the workout took), the suggested ones and the
  /// picked ones.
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
    final parts = _partsOf(i);
    final per = suggestedPer(parts.length);
    final taken = <String>{};
    return [
      for (final p in parts)
        () {
          final offered = _offered(p, taken);
          final before = [
            for (var j = 0; j < i; j++)
              if (_partsOf(j).contains(p)) j,
          ].length;
          final suggested = [
            for (var n = 0; n < per && n < offered.length; n++)
              offered[(before % 2 * per + n) % offered.length],
          ];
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

  List<String> _exercisesOf(int i) {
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
    '' => partsName(_partsOf(i)),
    final t => t,
  };

  /// [i]'s name from its muscles, lettered in order among the saved
  /// workouts that share it.
  String _derived(int i) {
    final base = partsName(_partsOf(i));
    final same = [
      for (var j = 0; j < _workouts.length; j++)
        if (_baseName(j) == base && (j == i || _exercisesOf(j).isNotEmpty)) j,
    ];
    return same.length > 1 ? '$base ${_letter(same.indexOf(i))}' : base;
  }

  String _titleOf(int i) => switch (_workouts[i].title.trim()) {
    '' => _derived(i),
    final t => t,
  };

  Slot _slotOf(String day, String ex) =>
      _slots[(day, ex)] ?? Commands.suggestedSlot(_state, ex);

  List<ProgramDay> get _days => [
    for (final (i, w) in _workouts.indexed)
      ProgramDay(w.id, _titleOf(i), [
        for (final ex in _exercisesOf(i)) _slotOf(w.id, ex),
      ]),
  ];

  Program get _program => Program(
    widget.draft.id,
    _name.trim(),
    [
      for (final d in _days)
        if (d.slots.isNotEmpty) d,
    ],
    widget.draft.from,
    _workouts.length == widget.draft.days.length ? widget.draft.weekdays : null,
  );

  bool get _ready => switch (_at.step) {
    BuildStep.equipment => _gear.isNotEmpty,
    BuildStep.muscles => _partsOf(_at.day).isNotEmpty,
    BuildStep.review => _name.trim().isNotEmpty && _program.days.isNotEmpty,
    _ => true,
  };

  void _go(BuildAt to) {
    final screens = _screens;
    setState(() {
      _forward = screens.indexOf(to) > screens.indexOf(_at);
      _at = to;
      if (to.step == BuildStep.review) _detour = null;
    });
  }

  static const _review = (step: BuildStep.review, day: 0, part: null);

  /// Opens [to] from the review; Back from its first screen and Next from
  /// its last come back to the review.
  void _jump(BuildAt to) {
    _go(to);
    _detour = to;
  }

  Object _section(BuildAt a) => switch (a.step) {
    BuildStep.where || BuildStep.home => BuildStep.where,
    BuildStep.muscles || BuildStep.exercises => a.day,
    final s => s,
  };

  bool _leavesDetour(int by) {
    final screens = _screens;
    final to = screens.indexOf(_at) + by;
    return _detour != null &&
        (to < 0 ||
            to >= screens.length ||
            _section(screens[to]) != _section(_at));
  }

  bool get _leaves =>
      _detour == null && (_at == _start || _screens.indexOf(_at) <= 0);

  void _back() => _leaves
      ? _leave()
      : _leavesDetour(-1)
      ? _go(_review)
      : _go(_screens[_screens.indexOf(_at) - 1]);

  void _next() {
    _touched = true;
    if (_leavesDetour(1)) return _go(_review);
    final screens = _screens;
    _go(screens[screens.indexOf(_at) + 1]);
  }

  void _leave() => !_touched
      ? Navigator.of(context).pop()
      : _show?.call((_) => _discardSheet());

  Widget _discardSheet() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      SheetTitle(_editing ? 'Discard your changes?' : 'Discard this program?'),
      PillButton('Discard', () {
        _show?.call(null);
        Navigator.of(context).pop();
      }, danger: true),
      PillButton('Keep editing', () => _show?.call(null), onSurface: true),
    ],
  );

  void _edit(VoidCallback change) => setState(() {
    _touched = true;
    change();
  });

  void _setPlace(Place p) => _edit(() {
    _place = p;
    _ownGear = null;
    _ownFocus = null;
  });

  void _setWeek(int n) => _edit(() {
    while (_workouts.length < n) {
      _workouts.add(_newWorkout(_workouts.length, _workouts));
    }
    while (_workouts.length > n) {
      _workouts.removeLast();
    }
  });

  void _togglePart(int i, BodyPart p) => _edit(() {
    final now = _partsOf(i);
    _workouts[i].parts = [
      for (final q in BodyPart.values)
        if ((q == p) != now.contains(q)) q,
    ];
  });

  void _togglePick(int i, BodyPart p, String id) => _edit(() {
    final now = _plan(i).firstWhere((m) => m.part == p).picked;
    _workouts[i].picks[p] = now.contains(id)
        ? [
            for (final x in now)
              if (x != id) x,
          ]
        : [...now, id];
  });

  void _remove(int i, String id) => _edit(() {
    final w = _workouts[i];
    for (final m in _plan(i)) {
      w.picks[m.part] = [
        for (final x in m.picked)
          if (x != id) x,
      ];
    }
    w.extra.remove(id);
  });

  void _setSlot(String day, String ex, Slot Function(Slot) edit) =>
      _edit(() => _slots[(day, ex)] = edit(_slotOf(day, ex)));

  Future<void> _save() async {
    final model = widget.nav.model;
    final events = Commands.saveProgram(model.state, _program, use: !_editing);
    await model.apply(events);
    final id =
        events.whereType<ProgramDefine>().firstOrNull?.program ??
        (_editing ? widget.draft.id : null);
    if (id != null) widget.onSaved?.call(id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.nav.model,
    builder: (context, _) {
      final p = RepsilonTheme.of(context);
      final sign = _forward ? 1.0 : -1.0;
      final screens = _screens;
      final page = KeyedSubtree(
        key: ValueKey(_at),
        child: SheetHost(
          onOpen: (open) => setState(() => _sheetOpen = open),
          builder: (context, show) {
            _show = show;
            return _page(context, show);
          },
        ),
      );
      return PopScope(
        canPop: _leaves && !_touched && !_sheetOpen,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          _sheetOpen ? _show?.call(null) : _back();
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
                    IconButton(Glyph.chevronLeft, 'Back', _back),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: _Meter(screens.indexOf(_at), screens.length),
                      ),
                    ),
                    IconButton(Glyph.x, 'Leave without saving', _leave),
                  ],
                ),
              ),
              Expanded(
                child: ClipRect(
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: !Motion.on(context)
                          ? page
                          : AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              transitionBuilder: (child, animation) {
                                final shown = child.key == ValueKey(_at);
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
              ),
              SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
            ],
          ),
        ),
      );
    },
  );

  Widget _frame(
    String title,
    List<Widget> children, {
    String? over,
    Widget? action,
  }) => PageFrame(
    bottom: BottomBar(
      children: [
        action ??
            PillButton(
              _leavesDetour(1) ? 'Done' : 'Next',
              _next,
              primary: true,
              enabled: _ready,
            ),
      ],
    ),
    children: [
      const SizedBox(height: Space.sm),
      if (over != null)
        Txt(over, TextStyles.subhead, color: RepsilonTheme.of(context).fg2),
      Semantics(header: true, child: Txt(title, TextStyles.largeTitle)),
      const SizedBox(height: Space.xxl),
      ...children,
    ],
  );

  Widget _page(BuildContext context, ShowSheet show) => switch (_at.step) {
    BuildStep.where => _frame('Where do you train?', [
      TileRow([
        _tile('Gym', Glyph.dumbbell, !_place.home, () => _setPlace(Place.gym)),
        _tile('Home', Glyph.house, _place.home, () {
          if (!_place.home) _setPlace(Place.bodyweight);
        }),
      ]),
    ]),
    BuildStep.home => _frame('What do you have at home?', [
      _tiles([
        for (final pl in Place.values)
          if (pl.home)
            _tile(pl.label, pl.glyph, _place == pl, () => _setPlace(pl)),
      ]),
    ]),
    BuildStep.equipment => _frame('What equipment can you use?', [
      Group(
        children: [
          for (final (i, e) in Equipment.values.indexed)
            CheckRow(
              e.label,
              _gear.contains(e),
              () => setState(() {
                final now = _gear;
                _touched = true;
                _ownGear = now.contains(e) ? (now..remove(e)) : (now..add(e));
              }),
              first: i == 0,
            ),
        ],
      ),
    ]),
    BuildStep.focus => _frame('What do you want to train with?', [
      _tiles([
        for (final f in TrainWith.values)
          _tile(
            f.label,
            f.glyph,
            _focus == f,
            () => _edit(() => _ownFocus = f),
          ),
      ]),
    ]),
    BuildStep.week => _frame('How many workouts a week?', [
      Segmented(
        [for (var n = 1; n <= 7; n++) '$n'],
        (_workouts.length - 1).clamp(0, 6),
        (i) => _setWeek(i + 1),
        said: [for (var n = 1; n <= 7; n++) '${plural(n, 'workout')} a week'],
      ),
    ]),
    BuildStep.muscles => _musclesStep(context, _at.day),
    BuildStep.exercises => _exercisesStep(context, _at.day, _at.part!),
    BuildStep.review => _reviewStep(context, show),
  };

  VisualTile _tile(String label, Glyph glyph, bool on, VoidCallback onTap) =>
      VisualTile(
        label: label,
        selected: on,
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

  Widget _tiles(List<VisualTile> tiles) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.md,
    children: tiles,
  );

  Widget _musclesStep(BuildContext context, int i) {
    final w = _workouts[i];
    final parts = _partsOf(i);
    return _frame('What should Workout ${_letter(i)} train?', [
      MuscleMap(
        levels: {
          for (final p in parts)
            for (final m in p.muscles) m: 1.0,
        },
        female: widget.nav.model.prefs.bodyFemale,
        label: 'Body map',
        onPick: (m) => _togglePart(i, BodyPart.of(m)),
      ),
      const SizedBox(height: Space.xl),
      Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final p in BodyPart.values)
            FilterChip(p.label, parts.contains(p), () => _togglePart(i, p)),
        ],
      ),
      const GroupHeader('Name'),
      NameField(
        w.title,
        (v) => _edit(() => w.title = v),
        placeholder: _derived(i),
        selectAll: true,
        max: Commands.splitNameMax,
      ),
    ]);
  }

  Widget _exercisesStep(BuildContext context, int i, BodyPart part) {
    final p = RepsilonTheme.of(context);
    final m = _plan(i).firstWhere((m) => m.part == part);
    return _frame(
      'Which ${lowercase(part.label)} exercises?',
      over: _titleOf(i),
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
                    name: _state.name(id),
                    detail: primaryMuscles(id),
                    first: n == 0,
                    picked: m.picked.contains(id),
                    trailing: m.suggested.contains(id)
                        ? Txt('Suggested', TextStyles.footnote, color: p.accent)
                        : null,
                    onTap: () => _togglePick(i, part, id),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  String _ruleText(Slot s) => switch (s.plan) {
    final plan? => planText(plan, hold: _state.builtins.hold(s.ex)),
    null => '3-week wave',
  };

  Widget _reviewStep(BuildContext context, ShowSheet show) {
    final p = RepsilonTheme.of(context);
    final builtins = _state.builtins;
    final days = _days;
    BuildAt at(BuildStep step, [int day = 0]) =>
        (step: step, day: day, part: null);
    return _frame(
      'Your program',
      action: PillButton(
        'Save program',
        _save,
        primary: true,
        enabled: _ready,
        writes: true,
      ),
      [
        NameField(
          _name,
          (v) => _edit(() => _name = v),
          placeholder: 'My program',
          max: Commands.splitNameMax,
          selectAll: true,
        ),
        GroupHeader('${plural(days.length, 'workout')} a week'),
        for (final (i, day) in days.indexed) ...[
          if (i > 0) const SizedBox(height: Space.lg),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: () => _jump(at(BuildStep.muscles, i)),
                children: [
                  _Figure(day, builtins),
                  const SizedBox(width: Space.md),
                  Expanded(child: Txt(day.title, TextStyles.headline)),
                  GlyphIcon(Glyph.chevronRight, color: p.fg3),
                ],
              ),
              if (day.slots.isEmpty)
                GroupRow(
                  first: false,
                  children: [
                    Expanded(
                      child: Txt(
                        'No exercises, so not saved',
                        TextStyles.body,
                        color: p.red,
                      ),
                    ),
                  ],
                ),
              for (final s in day.slots)
                GroupRow(
                  first: false,
                  onTap: () =>
                      show((_) => _exerciseSheet(i, day.id, s.ex, show)),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(_state.name(s.ex), TextStyles.body),
                          Txt(
                            '${s.wave!.schemeText(s.plan)} · ${_ruleText(s)}',
                            TextStyles.footnote,
                            color: p.fg2,
                          ),
                        ],
                      ),
                    ),
                    GlyphIcon(Glyph.chevronRight, color: p.fg3),
                  ],
                ),
            ],
          ),
        ],
        const GroupHeader('Change'),
        Group(
          children: [
            PageRow(
              'Where you train',
              () => _jump(at(BuildStep.where)),
              first: true,
              value: _place.home ? _place.label : 'Gym',
            ),
            PageRow(
              'Equipment',
              () => _jump(at(BuildStep.equipment)),
              first: false,
            ),
            PageRow(
              'Focus',
              () => _jump(at(BuildStep.focus)),
              first: false,
              value: _focus.label,
            ),
            PageRow(
              'Workouts a week',
              () => _jump(at(BuildStep.week)),
              first: false,
              value: '${_workouts.length}',
            ),
          ],
        ),
      ],
    );
  }

  Widget _exerciseSheet(int i, String day, String ex, ShowSheet show) {
    final s = _slotOf(day, ex);
    final w = s.wave!;
    final hold = _state.builtins.hold(ex);
    final unit = hold ? 's' : 'reps';
    final plan = s.plan;
    final lb = switch (plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ => null,
    };
    void set(Slot Function(Slot) edit) => _setSlot(day, ex, edit);
    Plan? withTop(Plan? p, int reps) => switch (p) {
      RepsPlan(:final top, :final lb) when top < reps => RepsPlan(reps, lb),
      final p => p,
    };
    Widget stepper(
      String label,
      int value,
      String text,
      int min,
      int max,
      Slot Function(Slot, int) to, {
      required String what,
      bool first = false,
    }) => StepRow(
      label,
      text,
      first: first,
      valueWidth: 96,
      less: 'Fewer $what',
      more: 'More $what',
      onLess: () => set((s) => to(s, (value - 1).clamp(min, max))),
      onMore: () => set((s) => to(s, (value + 1).clamp(min, max))),
    );
    Plan withLb(int v) => switch (plan) {
      WeightPlan(:final weeks) => WeightPlan(weeks, v),
      RepsPlan(:final top) => RepsPlan(top, v),
      final p => p!,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        SheetTitle(_state.name(ex)),
        Group(
          children: [
            stepper(
              'Sets',
              w.sets,
              '${w.sets}',
              Wave.setsMin,
              Wave.setsMax,
              (s, v) => Slot(s.ex, s.tier, Wave(v, s.wave!.reps), s.plan),
              what: 'sets',
              first: true,
            ),
            if (plan == null)
              for (final (k, r) in w.reps.indexed)
                stepper(
                  'Week ${k + 1}',
                  r,
                  '$r $unit',
                  Wave.repsMin,
                  Wave.repsMax,
                  (s, v) => Slot(
                    s.ex,
                    s.tier,
                    Wave(s.wave!.sets, [
                      for (final (j, x) in s.wave!.reps.indexed) j == k ? v : x,
                    ]),
                  ),
                  what: '${hold ? 'seconds' : 'reps'} in week ${k + 1}',
                )
            else
              stepper(
                hold ? 'Seconds' : 'Reps',
                w.reps.first,
                '${w.reps.first} $unit',
                Wave.repsMin,
                Wave.repsMax,
                (s, v) => Slot(
                  s.ex,
                  s.tier,
                  Wave(s.wave!.sets, [v, v, v]),
                  withTop(s.plan, v),
                ),
                what: hold ? 'seconds' : 'reps',
              ),
          ],
        ),
        _RuleRows(_ruleOf(s), (r) => set((s) => _withRule(s, r))),
        if (plan case WeightPlan(:final weeks))
          _HowOften(
            weeks,
            (n) => set((s) => Slot(s.ex, s.tier, s.wave, WeightPlan(n, lb!))),
          ),
        if (plan case RepsPlan(:final top))
          Group(
            children: [
              StepRow(
                'Up to',
                '$top $unit',
                first: true,
                valueWidth: 96,
                less: 'Fewer at the top',
                more: 'More at the top',
                onLess: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    RepsPlan(
                      (top - 1).clamp(s.wave!.reps.first, Wave.repsMax),
                      lb!,
                    ),
                  ),
                ),
                onMore: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    RepsPlan((top + 1).clamp(1, Wave.repsMax), lb!),
                  ),
                ),
              ),
            ],
          ),
        if (lb != null)
          Group(
            children: [
              StepRow(
                'Add',
                '+$lb lb',
                first: true,
                valueWidth: 96,
                less: 'Add less weight',
                more: 'Add more weight',
                onLess: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    withLb((lb - 5).clamp(0, Plans.lbMax)),
                  ),
                ),
                onMore: () => set(
                  (s) => Slot(
                    s.ex,
                    s.tier,
                    s.wave,
                    withLb((lb + 5).clamp(0, Plans.lbMax)),
                  ),
                ),
              ),
            ],
          ),
        PillButton('Done', () => show(null), primary: true),
        PillButton('Remove from workout', () {
          show(null);
          _remove(i, ex);
        }, danger: true),
      ],
    );
  }

  Slot _withRule(Slot s, _Rule rule) {
    final w = s.wave!;
    final hold = _state.builtins.hold(s.ex);
    final bottom = s.plan == null ? w.reps.last : w.reps.first;
    final lb = switch (s.plan) {
      WeightPlan(:final lb) || RepsPlan(:final lb) => lb,
      _ when hold => 0,
      _ => _state.increments.step(_state.moves[s.ex]?.lower ?? false),
    };
    final flat = Wave(w.sets, [bottom, bottom, bottom]);
    return switch (rule) {
      _Rule.weight => Slot(s.ex, s.tier, flat, switch (s.plan) {
        final WeightPlan p => p,
        _ => WeightPlan(0, lb),
      }),
      _Rule.reps => Slot(s.ex, s.tier, flat, switch (s.plan) {
        final RepsPlan p => p,
        _ => RepsPlan((bottom + (hold ? 15 : 2)).clamp(bottom, 50), lb),
      }),
      _Rule.keep => Slot(s.ex, s.tier, flat, const KeepPlan()),
      _Rule.wave => Slot(
        s.ex,
        s.tier,
        Wave(w.sets, (hold ? Wave.hold : Wave.defaultWave).reps),
      ),
    };
  }
}

enum _Rule { weight, reps, wave, keep }

_Rule _ruleOf(Slot s) => switch (s.plan) {
  WeightPlan() => _Rule.weight,
  RepsPlan() => _Rule.reps,
  KeepPlan() => _Rule.keep,
  null => _Rule.wave,
};

extension on Wave {
  String schemeText(Plan? plan) => switch (plan) {
    RepsPlan(:final top) => '$sets × ${reps.first}–$top',
    _? => '$sets × ${reps.first}',
    null => display,
  };
}

/// How far through the screens the builder is, a track filled in the
/// accent; it reads as "Step N of M".
class _Meter extends StatelessWidget {
  const _Meter(this.at, this.of);

  final int at;
  final int of;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Semantics(
      container: true,
      label: 'Step ${at + 1} of $of',
      child: ExcludeSemantics(
        child: Container(
          height: 4,
          alignment: AlignmentDirectional.centerStart,
          decoration: ShapeDecoration(
            color: p.fill,
            shape: const StadiumBorder(),
          ),
          child: FractionallySizedBox(
            widthFactor: (at + 1) / of,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: p.accent,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The four ways an exercise can progress, the one in use checked.
class _RuleRows extends StatelessWidget {
  const _RuleRows(this.rule, this.onPick);

  final _Rule rule;
  final ValueChanged<_Rule> onPick;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      for (final (i, (r, text, detail)) in const [
        (_Rule.weight, 'Add weight', null),
        (_Rule.reps, 'Add reps, then weight', null),
        (_Rule.wave, '3-week wave', '12, 10, then 8 reps as the weight rises'),
        (_Rule.keep, 'Keep the weight', null),
      ].indexed)
        CheckRow(
          text,
          rule == r,
          () => onPick(r),
          first: i == 0,
          detail: detail,
        ),
    ],
  );
}

/// How often weight is added: every workout, or every 1 to 4 weeks.
class _HowOften extends StatelessWidget {
  const _HowOften(this.weeks, this.onPick);

  final int weeks;
  final ValueChanged<int> onPick;

  static String said(int n) => switch (n) {
    0 => 'Every workout',
    1 => 'Every week',
    _ => 'Every $n weeks',
  };

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Dropdown<int>(
      label: 'How often',
      text: said(weeks),
      options: [for (var n = 0; n <= Plans.weeksMax; n++) (n, said(n))],
      selected: weeks,
      onPick: onPick,
      active: true,
    ),
  );
}

/// A day's figure: the body, the half it trains in the accent.
class _Figure extends StatelessWidget {
  const _Figure(this.day, this.builtins);

  final ProgramDay day;
  final Builtins builtins;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final f = DayFocus.known(day, builtins);
    return ExcludeSemantics(
      child: Stack(
        children: [
          GlyphIcon(Glyph.body, color: p.muscle, size: Sizes.tabIcon),
          if (f != null)
            GlyphIcon(f.glyph, color: p.accent, size: Sizes.tabIcon),
        ],
      ),
    );
  }
}
