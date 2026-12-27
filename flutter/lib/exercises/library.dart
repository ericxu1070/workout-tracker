import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' hide Focus;

import '../engine/programs.dart';
import '../form/fit.dart' show defaultYaw;
import '../form/motion.dart' as form;
import '../form/focus.dart';
import '../form/motions.dart';
import '../form/worked.dart';
import '../form_ui/form_view.dart' show FormView, Orbit, keptStill, loadFigure;
import '../log/kotlin.dart' show toFloat;
import '../log/muscles.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'row_zoom.dart';
import 'lift_math.dart';
import '../log/builtins.dart';

/// The muscles [id] works as its page's map reads them: what it trains at
/// two sets, what only helps at one.
Map<Muscle, MuscleWork>? targetWork(String id) =>
    switch (const Builtins().targets(id)) {
      null => null,
      final t => {
        for (final m in t.secondary)
          if (!t.primary.contains(m)) m: const MuscleWork(1, 1),
        for (final m in t.primary) m: const MuscleWork(2, 2),
      },
    };

/// What an exercise page's map says of a muscle with [sets] there.
String targetSay(double sets) => switch (sets) {
  <= 0 => 'Not worked',
  < 2 => 'Helps',
  _ => 'Trains',
};

/// A library row's figure.
const thumb = 56.0;

/// An exercise's figure in its library row or on its page. A row's is still
/// at the far end of its rep and drawn once ([FormView.keep]), the muscles it
/// works lit. A page that is [playing] runs the rep from that still pose as
/// the camera draws back and circles it; a page that stands still (Remove
/// animations, [playing] false) shows it as its row does.
/// An exercise with no motion of its own shows a plain dumbbell.
class FigureWell extends StatefulWidget {
  const FigureWell(this.id, {super.key, this.playing, this.leaving});

  final String id;
  final bool? playing;
  final ValueNotifier<bool>? leaving;

  @override
  State<FigureWell> createState() => _FigureWellState();
}

class _FigureWellState extends State<FigureWell>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  _Cam? _on;
  Duration _last = Duration.zero;
  late SpringSimulation _zoom;
  double _startYaw = 0;
  double _yawDelta = 0;
  double _startK = 0;

  void _turn() {
    final cam = _on;
    if (cam == null) return;
    final leaving = widget.leaving?.value ?? false;
    _startK = cam.k;
    _startYaw = cam.orbit.yaw;
    _yawDelta = (cam.home - _startYaw + 180) % 360 - 180;
    _zoom = SpringSimulation(
      Motion.zoom,
      leaving ? 0 : _startK,
      leaving ? 1 : 0,
      0,
      tolerance: RowZoomRoute.tolerance,
    );
    _last = Duration.zero;
    (_ticker ??= createTicker(_tick))
      ..stop()
      ..start();
  }

  _Cam? _cam(String id) => switch (Motions.resolve(id)) {
    final m? => _cams.putIfAbsent(id, () => _Cam(Motions.of(m))),
    null => null,
  };

  void _play(String id, bool on) {
    if (on && _on == null) {
      final cam = _cam(id);
      if (cam == null) return;
      _on = cam;
      final move = Motions.resolve(id)!;
      if (!Motions.apart || Motions.ready(move) != null) return _turn();
      loadFigure().then((_) => Motions.solved(move)).then((_) {
        if (mounted && _on == cam) _turn();
      }, onError: (_) {});
    } else if (!on && _on != null) {
      _ticker?.stop();
      _last = Duration.zero;
      _on!.rest();
      _on = null;
    }
  }

  void _tick(Duration at) {
    final cam = _on!;
    final dt = (at - _last).inMicroseconds / 1e6;
    _last = at;
    final t = at.inMicroseconds / 1e6;
    setState(() {
      final done = !Motion.on(context) || _zoom.isDone(t);
      if (widget.leaving?.value == true) {
        if (done) {
          _ticker!.stop();
          cam.rest();
        } else {
          final v = _zoom.x(t);
          cam.orbit.yaw = _startYaw + _yawDelta * v;
          cam.k = toFloat(_startK + (1 - _startK) * v);
        }
        return;
      }
      cam
        ..sec += dt
        ..k = done ? 0 : toFloat(_zoom.x(t));
      cam.orbit.spin(dt);
    });
  }

  @override
  void initState() {
    super.initState();
    widget.leaving?.addListener(_turn);
    _play(widget.id, widget.playing == true);
  }

  @override
  void didUpdateWidget(FigureWell old) {
    super.didUpdateWidget(old);
    if (widget.leaving != old.leaving) {
      old.leaving?.removeListener(_turn);
      widget.leaving?.addListener(_turn);
    }
    if (old.id != widget.id) _play(old.id, false);
    _play(widget.id, widget.playing == true);
  }

  @override
  void dispose() {
    widget.leaving?.removeListener(_turn);
    _play(widget.id, false);
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final moving = Motions.resolve(widget.id);
    final playing = widget.playing;
    final cam = playing == null ? null : _cam(widget.id);
    Focus? focus() => Worked.of(widget.id);
    FormView row(String m) =>
        FormView(m, focus: focus, still: _still, keep: true);
    return ExcludeSemantics(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: p.fill,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
        ),
        child: switch ((moving, cam)) {
          (final m?, final c?) => FormView(
            m,
            focus: focus,
            still: c.pose,
            orbit: c.orbit,
            turning: c.turning,
            moving: playing,
            waiting: FittedBox(
              child: SizedBox.square(dimension: thumb, child: row(m)),
            ),
          ),
          (final m?, null) => row(m),
          (null, _) => LayoutBuilder(
            builder: (context, box) => Center(
              child: GlyphIcon(
                Glyph.dumbbell,
                color: p.fg3,
                size: box.biggest.shortestSide * 24 / 56,
              ),
            ),
          ),
        },
      ),
    );
  }
}

/// The still a library row shows of the move [id] in [palette] at [dpr]
/// ([keptStill]).
(Object, int, int, void Function(ui.Canvas)) rowStill(
  String id,
  Palette palette,
  double dpr,
) => keptStill(
  id,
  _still,
  const Size.square(thumb),
  dpr,
  palette,
  Worked.of(id),
);

/// Where a library figure rests: the far end of its rep, mostly the move's
/// clearest pose (a squat's bottom, a pull-up's top).
const _still = 1.0;

/// A library figure's camera and how far into its rep it is: [sec] runs from
/// the rep's [_still] pose, and [k] draws the pose back to it (1 resting in
/// its row, 0 playing on its page).
final class _Cam {
  _Cam(form.Motion motion)
    : tempo = motion.tempo,
      home = motion.yaw ?? defaultYaw,
      start = motion.tempo.flows
          ? ((_still - motion.tempo.at(0)).remainder(1) + 1).remainder(1) *
                motion.tempo.period
          : motion.tempo.out;

  final form.Tempo tempo;
  final double home;
  late final orbit = Orbit(home);

  /// When in its loop the rep is at [_still]: a rep at the end of its way
  /// out, a flow where it passes it.
  final double start;
  double sec = 0;
  double k = 1;

  double get seconds => start + sec;

  /// How far the camera has drawn back, well ahead of the pose, so that a rep
  /// starting or stopping stays in view.
  double get turning => 1 - k * k * k;

  double get pose => toFloat((1 - k) * toFloat(tempo.at(seconds)) + k * _still);

  void rest() {
    sec = 0;
    k = 1;
    orbit.reset();
  }
}

final _cams = <String, _Cam>{};

/// Seconds into [id]'s rep as its page plays it, for the 3D sheet to keep in
/// step with the page.
double figureSeconds(String id) => _cams[id]?.seconds ?? 0;

/// What a filter chip filters by.
enum FilterFacet { muscle, equipment, type }

/// The three filter chips under the search field, each saying what it is
/// set to and opening its list, and Clear once any is set, in one row that
/// scrolls sideways when they do not fit: the chips that are set come
/// first, with Clear after them, and the row goes back to its start when a
/// filter changes, so what is set stays in view.
class FilterRow extends StatelessWidget {
  const FilterRow({
    super.key,
    required this.filter,
    required this.onPick,
    required this.onClear,
  });

  final LibraryFilter filter;
  final ValueChanged<FilterFacet> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final chips = [
      (FilterFacet.muscle, 'Muscle', filter.muscle?.label, 'All muscles'),
      (
        FilterFacet.equipment,
        'Equipment',
        filter.equipment?.label,
        'All equipment',
      ),
      (FilterFacet.type, 'Type', filter.type?.label, 'All types'),
    ];
    Widget chip((FilterFacet, String, String?, String) c) => Semantics(
      label: '${c.$2}: ${c.$3 ?? c.$4}',
      excludeSemantics: true,
      button: true,
      onTap: () => onPick(c.$1),
      child: FilterChip(
        c.$3 ?? c.$4,
        c.$3 != null,
        () => onPick(c.$1),
        glyph: Glyph.chevronDown,
      ),
    );
    return SingleChildScrollView(
      key: ValueKey((filter.muscle, filter.equipment, filter.type)),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Row(
        spacing: Space.sm,
        children: [
          for (final c in chips)
            if (c.$3 != null) chip(c),
          if (filter.any)
            Semantics(
              label: 'Clear filters',
              excludeSemantics: true,
              button: true,
              onTap: onClear,
              child: FilterChip('Clear', false, onClear),
            ),
          for (final c in chips)
            if (c.$3 == null) chip(c),
        ],
      ),
    );
  }
}

/// A filter's list under its [title]: [all] first, then each choice, led
/// by its [glyph] and told by its [hint] to a screen reader, the one set
/// checked; a tap picks it.
List<Widget> filterSheet<T>(
  BuildContext context, {
  required String title,
  required String all,
  required List<(T, String)> choices,
  required T? set,
  required ValueChanged<T?> onPick,
  Glyph Function(T)? glyph,
  String Function(T)? hint,
}) {
  final p = RepsilonTheme.of(context);
  final rows = <(T?, String)>[(null, all), ...choices];
  return [
    SheetTitle(title),
    Flexible(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: Group(
            children: [
              for (final (i, (value, label)) in rows.indexed)
                Semantics(
                  selected: value == set,
                  hint: switch ((value, hint)) {
                    (final v?, final h?) => h(v),
                    _ => null,
                  },
                  child: GroupRow(
                    first: i == 0,
                    onTap: () => onPick(value),
                    glyph: switch ((value, glyph)) {
                      (final v?, final g?) => g(v),
                      _ => null,
                    },
                    children: [
                      if (glyph != null && value == null)
                        const SizedBox(width: Sizes.icon + Space.sm),
                      Expanded(child: Txt(label, TextStyles.body)),
                      if (value == set) GlyphIcon(Glyph.check, color: p.accent),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// A library row: the figure in a square on the left, or above when a word
/// would not fit beside it, the name, and [detail] under it; [trailing] sits
/// before the chevron.
class FigureRow extends StatelessWidget {
  const FigureRow({
    super.key,
    required this.id,
    required this.name,
    required this.detail,
    required this.first,
    required this.onTap,
    this.trailing,
    this.picked,
    this.source,
  });

  final String id;
  final String name;
  final String? detail;
  final bool first;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Set when a tap checks the row rather than opening it.
  final bool? picked;
  final GlobalKey? source;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final well = SizedBox.square(
      dimension: thumb,
      child: sharedFigure(source, FigureWell(id)),
    );
    final text = BesideOrUnder(
      lead: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(name, TextStyles.headline),
          if (detail case final d?) Txt(d, TextStyles.footnote, color: p.fg2),
        ],
      ),
      trail: trailing ?? const SizedBox.shrink(),
    );
    final widest = [
      widestWord(context, name, TextStyles.headline),
      if (detail case final d?) widestWord(context, d, TextStyles.footnote),
    ].reduce(math.max);
    return GroupRow(
      key: source,
      first: first,
      onTap: onTap,
      inset: Space.lg + thumb + Space.md,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => widest <= c.maxWidth - thumb - Space.md
                ? Row(
                    children: [
                      well,
                      const SizedBox(width: Space.md),
                      Expanded(child: text),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      well,
                      const SizedBox(height: Space.sm),
                      text,
                    ],
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: Space.xs),
          child: switch (picked) {
            null => GlyphIcon(Glyph.chevronRight, color: p.fg3),
            true => GlyphIcon(Glyph.check, color: p.accent),
            false => const SizedBox.square(dimension: Sizes.icon),
          },
        ),
      ],
    );
  }
}

/// Picks the split and day exercise [id] goes on; a day that already has it
/// is checked and cannot take it twice.
List<Widget> addToSplitSheet(
  BuildContext context, {
  required List<Program> splits,
  required String id,
  required void Function(Program split, String day) onPick,
  required VoidCallback? onNewSplit,
}) {
  final p = RepsilonTheme.of(context);
  return [
    SheetTitle(
      'Add to program',
      body: splits.isEmpty ? 'No programs yet' : null,
    ),
    if (splits.isEmpty)
      if (onNewSplit != null)
        PillButton('New program', onNewSplit, primary: true)
      else
        const SizedBox.shrink()
    else
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (n, split) in splits.indexed) ...[
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: Space.lg,
                      top: n == 0 ? 0 : Space.lg,
                      bottom: Space.sm,
                    ),
                    child: Txt(split.name, TextStyles.footnote, color: p.fg2),
                  ),
                  Group(
                    children: [
                      for (final (i, day) in split.days.indexed)
                        _SplitDayRow(
                          day: day,
                          first: i == 0,
                          has: day.slots.any((s) => s.ex == id),
                          onTap: () => onPick(split, day.id),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
  ];
}

class _SplitDayRow extends StatelessWidget {
  const _SplitDayRow({
    required this.day,
    required this.first,
    required this.has,
    required this.onTap,
  });

  final ProgramDay day;
  final bool first;
  final bool has;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final n = day.slots.length;
    return MergeSemantics(
      child: GroupRow(
        first: first,
        onTap: has ? null : onTap,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(day.title, TextStyles.body),
                Txt(
                  n == 0
                      ? 'No exercises'
                      : '$n ${n == 1 ? 'exercise' : 'exercises'}',
                  TextStyles.footnote,
                  color: p.fg2,
                ),
              ],
            ),
          ),
          if (has) ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.xs),
              child: Txt('Added', TextStyles.footnote, color: p.fg2),
            ),
            GlyphIcon(Glyph.check, color: p.accent, size: 18),
          ] else
            GlyphIcon(Glyph.plus, color: p.accent),
        ],
      ),
    );
  }
}
