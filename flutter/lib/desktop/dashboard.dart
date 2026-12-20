import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../log/exact.dart';
import '../settings/store.dart';
import '../ui/theme.dart' show Motion, Radii, Space, SpringCurve, withAlpha;
import 'charts.dart';
import 'format.dart';
import 'metrics.dart';
import 'palette.dart';
import 'style.dart';
import 'watch.dart';

enum DeskTab {
  lifting('Lifting'),
  cardio('Cardio'),
  stretching('Stretching'),
  body('Body');

  const DeskTab(this.label);
  final String label;
}

const _short = {
  'squat': 'Squat',
  'bench': 'Bench',
  'deadlift': 'Deadlift',
  'ohp': 'OHP',
  'pull_up': 'Pull-up',
  'chin_up': 'Chin-up',
  'dip': 'Dip',
  'push_up': 'Push-up',
  'inverted_row': 'Row',
  'pistol_squat': 'Pistol',
  'muscle_up': 'Muscle-up',
  'other': 'Other',
};

const _help = [
  ('Tabs', '1  2  3  4'),
  ('Liquid Glass', 'G'),
  ('Scroll', '↑ ↓  J K'),
  ('Page', 'Space  Shift+Space'),
  ('Top, bottom', 'Home  End'),
  ('Shortcuts', '?'),
  ('Quit', 'Q'),
];

/// The read-only dashboard over the log Syncthing mirrors from the phone
/// (ADR 30): four tabs, the live Omarchy theme's colors, Liquid Glass or
/// flat (G), and the tab and look remembered in [prefs].
class DeskApp extends StatefulWidget {
  const DeskApp({
    super.key,
    required this.log,
    required this.theme,
    required this.prefs,
    required this.path,
    this.now = DateTime.now,
    this.onQuit,
  });

  final ValueListenable<LogState> log;
  final ValueListenable<DeskTheme> theme;
  final PrefStore prefs;
  final String path;
  final DateTime Function() now;
  final VoidCallback? onQuit;

  @override
  State<DeskApp> createState() => _DeskAppState();
}

class _DeskAppState extends State<DeskApp> {
  late var glass = widget.prefs['glass'] as bool? ?? true;
  late var tab = DeskTab.values.firstWhere(
    (t) => t.name == widget.prefs['tab'],
    orElse: () => DeskTab.lifting,
  );
  var help = false;
  final scrolls = [for (final _ in DeskTab.values) ScrollController()];

  @override
  void dispose() {
    for (final s in scrolls) {
      s.dispose();
    }
    super.dispose();
  }

  void _glass(bool v) {
    setState(() => glass = v);
    widget.prefs.put('glass', v);
  }

  void _tab(DeskTab t) {
    setState(() => tab = t);
    widget.prefs.put('tab', t.name);
  }

  void _scrollBy(double dy) {
    final s = scrolls[tab.index];
    if (!s.hasClients) return;
    final p = s.position;
    s.jumpTo(scrollTarget(p.pixels, dy, p.maxScrollExtent));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final page = scrolls[tab.index].hasClients
        ? scrolls[tab.index].position.viewportDimension * 0.9
        : 0.0;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final digit = const [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ].indexOf(k);
    if (e.character == '?') {
      setState(() => help = !help);
    } else if (k == LogicalKeyboardKey.escape && help) {
      setState(() => help = false);
    } else if (digit >= 0) {
      _tab(DeskTab.values[digit]);
    } else if (k == LogicalKeyboardKey.keyG) {
      _glass(!glass);
    } else if (k == LogicalKeyboardKey.keyQ) {
      (widget.onQuit ?? SystemNavigator.pop)();
    } else if (deskScroll(k, shift: shift, page: page) case final dy?) {
      _scrollBy(dy);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.log, widget.theme]),
    builder: (context, _) {
      final roles = Roles(widget.theme.value, glass: glass);
      final log = widget.log.value;
      return WidgetsApp(
        title: 'Repsilon',
        color: roles.p.accent,
        debugShowCheckedModeBanner: false,
        builder: (context, _) => Desk(
          roles: roles,
          child: Focus(
            autofocus: true,
            onKeyEvent: _key,
            child: ColoredBox(
              color: roles.p.bg,
              child: switch (log) {
                (
                  status: LogStatus.ready,
                  data: final data?,
                  syncedAt: final synced?,
                ) =>
                  _stage(roles, data, synced),
                _ => _status(log.status),
              },
            ),
          ),
        ),
      );
    },
  );

  Widget _status(LogStatus status) => Center(
    child: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: Space.sm,
        children: [
          DText(
            status == LogStatus.missing ? 'No log yet' : 'The log is empty',
            role: Role.title2,
            align: TextAlign.center,
          ),
          Builder(
            builder: (context) => DText(
              widget.path,
              color: Desk.of(context).p.fg2,
              align: TextAlign.center,
              wrap: true,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _stage(Roles r, Dashboard d, DateTime synced) {
    final now = widget.now();
    final today =
        synced.year == now.year &&
        synced.month == now.month &&
        synced.day == now.day;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (r.glass) const _Wallpaper(),
        IndexedStack(
          index: tab.index,
          sizing: StackFit.expand,
          children: [
            for (final t in DeskTab.values)
              _Page(
                scroll: scrolls[t.index],
                content: (half) => switch (t) {
                  DeskTab.lifting => _Lifting(d: d, half: half),
                  DeskTab.cardio => _cardio(r, d, half),
                  DeskTab.stretching => _stretching(r, d, half),
                  DeskTab.body => _body(r, d, half),
                },
              ),
          ],
        ),
        Positioned(
          top: 16,
          left: 0,
          right: 0,
          child: Center(
            child: SizedBox(
              width: 4 * 112 + 4,
              child: Segmented(
                floating: true,
                options: [for (final t in DeskTab.values) (t, t.label)],
                value: tab,
                onPicked: _tab,
              ),
            ),
          ),
        ),
        Positioned(
          top: 20,
          right: pageMargin,
          height: 28,
          child: _GlassPane(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Center(
                widthFactor: 1,
                child: DText(
                  'Synced ${syncedLabel(synced, today: today)}',
                  role: Role.footnote,
                  tabular: true,
                  color: r.p.fg2,
                ),
              ),
            ),
          ),
        ),
        if (help) _helpCard(r),
      ],
    );
  }

  Widget _helpCard(Roles r) => GestureDetector(
    onTap: () => setState(() => help = false),
    child: ColoredBox(
      color: withAlpha(r.p.bg, 0.6),
      child: Center(
        child: Container(
          width: 320,
          padding: const EdgeInsets.all(Space.xl),
          decoration: BoxDecoration(
            color: r.p.elevated,
            borderRadius: BorderRadius.circular(Radii.xl),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [
              const DText('Shortcuts', role: Role.title3),
              for (final (label, keys) in _help)
                SizedBox(
                  height: 28,
                  child: Row(
                    children: [
                      Expanded(child: DText(label)),
                      DText(keys, color: r.p.fg2),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _cardio(Roles r, Dashboard d, double half) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.xxl,
    children: [
      _Module(
        width: half,
        title: 'Minutes per week',
        empty: d.cardioMinutes.any((m) => m > 0) ? null : 'No cardio yet.',
        child: BarChart(
          height: 280,
          values: d.cardioMinutes,
          labels: [for (final w in d.weeks) dayLabel(dayMs(w))],
          fmt: (v) => '${v.round()}',
          unit: ' min',
          say: hm,
        ),
      ),
      if (d.activities.isNotEmpty)
        _Module(
          width: half,
          title: 'Last 8 weeks',
          value: hm(d.activities.fold(0.0, (a, t) => a + t.minutes)),
          child: _ListCard(
            rows: [
              for (final a in d.activities)
                (
                  a.name,
                  [
                    plural(a.sessions, '%1 session', '%1 sessions'),
                    hm(a.minutes),
                    _distance(a),
                  ],
                ),
            ],
          ),
        ),
    ],
  );

  Widget _stretching(Roles r, Dashboard d, double half) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.xxl,
    children: [
      _Module(
        width: half,
        title: 'Sessions per week',
        empty: d.stretchesTotal > 0 ? null : 'No stretching yet.',
        child: BarChart(
          height: 280,
          values: [for (final c in d.stretchesPerWeek) c.toDouble()],
          labels: [for (final w in d.weeks) dayLabel(dayMs(w))],
          fmt: (v) => '${v.round()}',
          say: (v) => plural(v, '%1 session', '%1 sessions'),
        ),
      ),
      if (d.routines.isNotEmpty)
        _Module(
          width: half,
          title: 'Last 8 weeks',
          value: hm(d.routines.fold(0.0, (a, t) => a + t.minutes)),
          child: _ListCard(
            rows: [
              for (final t in d.routines)
                (
                  t.name,
                  [
                    plural(t.sessions, '%1 session', '%1 sessions'),
                    hm(t.minutes),
                  ],
                ),
            ],
          ),
        ),
    ],
  );

  Widget _body(Roles r, Dashboard d, double half) {
    Widget daily(
      String title,
      List<AvgPoint> pts,
      String unit,
      String Function(double) fmt,
      String empty,
      String day,
    ) => _Module(
      width: half,
      title: title,
      value: pts.isEmpty ? null : '${fmt(pts.last.v)}$unit',
      empty: pts.isEmpty ? empty : null,
      child: LineChart(
        height: 248,
        unit: unit,
        fmt: fmt,
        series: [
          series(day, r.p.fg2, [
            for (final p in pts) (t: p.t, v: p.v),
          ], line: false),
          series(
            '7-day average',
            r.p.accent,
            [for (final p in pts) (t: p.t, v: p.avg)],
            dots: false,
            width: 2.5,
            end: pts.isEmpty ? null : 'Avg ${fmt(pts.last.avg)}',
          ),
        ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.xxl,
      children: [
        daily(
          'Body weight',
          d.bodyWeight,
          ' lb',
          (v) => v == v.roundToDouble() ? '${v.round()}' : Exact.of(v).fixed(1),
          'No weigh-ins yet.',
          'Weigh-in',
        ),
        daily('Water', d.water, ' ml', grouped, 'No water yet.', 'Day'),
      ],
    );
  }
}

String _distance(Totals a) {
  final m = a.distanceM;
  if (m == 0) return '';
  if (a.id == 'swimming' || a.id == 'open_water_swim') {
    return '${grouped(m / 0.9144)} yd';
  }
  if (a.id == 'rowing_machine' || a.id == 'rowing') return '${grouped(m)} m';
  return '${(m / 1609.344).toStringAsFixed(1)} mi';
}

class _Page extends StatelessWidget {
  const _Page({required this.scroll, required this.content});

  final ScrollController scroll;
  final Widget Function(double half) content;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    return LayoutBuilder(
      builder: (context, box) => RawScrollbar(
        controller: scroll,
        thumbColor: withAlpha(r.p.fg, 0.3),
        shape: const StadiumBorder(),
        thickness: 6,
        child: SingleChildScrollView(
          controller: scroll,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            pageMargin,
            headerHeight,
            pageMargin,
            pageMargin,
          ),
          child: content((box.maxWidth - 2 * pageMargin - Space.xxl) / 2),
        ),
      ),
    );
  }
}

class _Lifting extends StatefulWidget {
  const _Lifting({required this.d, required this.half});

  final Dashboard d;
  final double half;

  @override
  State<_Lifting> createState() => _LiftingState();
}

class _LiftingState extends State<_Lifting> {
  var metric = 'tonnage';
  var tier = 'all';
  var lift = 'all';

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final d = widget.d;
    final half = widget.half;
    final labels = [for (final w in d.weeks) dayLabel(dayMs(w))];
    final totals = List.filled(d.weeks.length, 0.0);
    for (final v in d.volume) {
      if ((tier == 'all' || v.tier == tier) &&
          (lift == 'all' || v.lift == lift)) {
        totals[v.week] += metric == 'tonnage' ? v.tonnage : v.reps;
      }
    }
    final present = [
      for (final t in tiers)
        if (d.volume.any((v) => v.tier == t)) t,
    ];
    final lifts = [
      for (final l in [...mainLifts, 'other'])
        if (d.volume.any((v) => v.lift == l)) l,
    ];
    final events = [for (final row in d.timeline.rows) ...row.events];
    final sessions = d.sessions;
    const separator = SizedBox(height: 1);
    Widget rule() => ColoredBox(color: r.p.separator, child: separator);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.x3,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.xxl,
          children: [
            _Module(
              width: half,
              title: 'Estimated 1RM',
              empty: d.strength.lifts.isEmpty ? 'No lifts logged yet.' : null,
              child: LineChart(
                height: 256,
                unit: ' lb',
                rightMargin: 136,
                series: [
                  for (final l in d.strength.lifts)
                    series(
                      _short[l.id] ?? l.name,
                      r.lift(l.id),
                      l.points,
                      end:
                          '${_short[l.id] ?? l.name} ${l.latest.round()}'
                          '${l.ratio > 0 ? ' · ${Exact.of(l.ratio).fixed(2)}×' : ''}',
                    ),
                ],
              ),
            ),
            _Module(
              width: half,
              title: 'Weekly volume',
              empty: d.weeks.isEmpty ? 'No sets yet.' : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.md,
                children: [
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      Segmented(
                        options: const [
                          ('tonnage', 'Tonnage'),
                          ('reps', 'Reps'),
                        ],
                        value: metric,
                        onPicked: (v) => setState(() => metric = v),
                      ),
                      Segmented(
                        options: [
                          ('all', 'All tiers'),
                          for (final t in present) (t, tierName(t)),
                        ],
                        value: tier,
                        onPicked: (v) => setState(() => tier = v),
                      ),
                      Segmented(
                        options: [
                          ('all', 'All lifts'),
                          for (final l in lifts) (l, _short[l]!),
                        ],
                        value: lift,
                        onPicked: (v) => setState(() => lift = v),
                      ),
                    ],
                  ),
                  BarChart(
                    height: 180,
                    values: totals,
                    labels: labels,
                    unit: metric == 'tonnage' ? ' lb' : ' reps',
                    fmt: (v) => metric == 'tonnage' && v >= 10000
                        ? '${(v / 1000).round()}k'
                        : grouped(v),
                  ),
                ],
              ),
            ),
          ],
        ),
        rule(),
        _Module(
          title: 'Stalls and resets',
          empty: events.isEmpty ? 'No stalls yet.' : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.md,
            children: [
              Row(
                spacing: Space.lg,
                children: [
                  for (final (kind, label) in const [
                    ('stage_change', 'Stage change'),
                    ('reset', 'Reset'),
                    ('cycle_repeat', 'Cycle repeat'),
                  ])
                    if (events.where((e) => e.kind == kind).length case final n
                        when n > 0)
                      Row(
                        spacing: Space.sm,
                        children: [
                          _Dot(kind: kind),
                          DText(label, role: Role.footnote, color: r.p.fg2),
                          DText(
                            '$n',
                            role: Role.footnote,
                            tabular: true,
                            weight: FontWeight.w600,
                          ),
                        ],
                      ),
                ],
              ),
              StallTimeline(timeline: d.timeline),
            ],
          ),
        ),
        rule(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.xxl,
          children: [
            _Module(
              width: half,
              title: 'Workout length',
              empty: sessions.isEmpty ? 'No finished workouts yet.' : null,
              child: LineChart(
                height: 180,
                rightMargin: 136,
                unit: ' min',
                series: [
                  series(
                    'Workout',
                    r.p.accent,
                    sessions,
                    end: sessions.isEmpty
                        ? null
                        : '${sessions.last.v.round()} min',
                  ),
                ],
              ),
            ),
            _Module(
              width: half,
              title: 'Workouts per week',
              empty: sessions.isEmpty ? 'No finished workouts yet.' : null,
              child: BarChart(
                height: 180,
                values: [for (final c in d.perWeek) c.toDouble()],
                labels: labels,
                fmt: (v) => '${v.round()}',
                say: (v) => plural(v, '%1 workout', '%1 workouts'),
              ),
            ),
          ],
        ),
        rule(),
        Align(
          alignment: Alignment.centerLeft,
          child: _Module(
            width: half,
            title: 'Rest by tier',
            empty: d.rest.isEmpty ? 'No timed rests yet.' : null,
            child: RestChart(rows: d.rest),
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final reset = kind == 'reset';
    final ring = kind == 'cycle_repeat';
    final size = reset ? 10.0 : 8.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: reset
            ? r.p.red
            : ring
            ? null
            : r.warning,
        border: ring ? Border.all(color: r.warning, width: 2) : null,
      ),
    );
  }
}

class _Module extends StatelessWidget {
  const _Module({
    required this.title,
    required this.child,
    this.width,
    this.value,
    this.empty,
  });

  final String title;
  final Widget child;
  final double? width;
  final String? value;
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.md,
        children: [
          Row(
            spacing: Space.sm,
            children: [
              DText(title, role: Role.title3),
              if (value case final v? when empty == null)
                DText(v, role: Role.title3, tabular: true, color: r.p.fg2),
            ],
          ),
          if (empty case final e?)
            DText(e, role: Role.callout, color: r.p.fg2, wrap: true)
          else
            child,
        ],
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.rows});

  final List<(String, List<String>)> rows;

  static const column = 104.0;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    return Container(
      decoration: BoxDecoration(
        color: r.p.card,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Column(
        children: [
          for (final (i, (name, values)) in rows.indexed)
            Container(
              height: 40,
              margin: const EdgeInsets.only(left: Space.lg),
              padding: const EdgeInsets.only(right: Space.lg),
              decoration: BoxDecoration(
                border: i > 0
                    ? Border(top: BorderSide(color: r.p.separator))
                    : null,
              ),
              child: Row(
                spacing: Space.sm,
                children: [
                  Expanded(child: DText(name)),
                  for (final v in values)
                    SizedBox(
                      width: column,
                      child: DText(
                        v,
                        tabular: true,
                        color: r.p.fg2,
                        align: TextAlign.right,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Wallpaper extends StatelessWidget {
  const _Wallpaper();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _Glows(Desk.of(context).p.glows));
}

class _Glows extends CustomPainter {
  _Glows(this.glows);

  final List<Color> glows;

  static const _spots = [
    (0.1, 0.12, 0.95),
    (0.95, 0.5, 0.85),
    (0.15, 0.92, 0.85),
  ];

  @override
  void paint(Canvas c, Size size) {
    if (glows.length != 3) return;
    final s = math.min(size.width, size.height);
    final rect = Offset.zero & size;
    for (final (i, (x, y, radius)) in _spots.indexed) {
      final center = Offset(size.width * x, size.height * y);
      c.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [glows[i], glows[i].withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: s * radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_Glows old) => !listEquals(old.glows, glows);
}

class _Rim extends CustomPainter {
  _Rim(this.strength);

  final double strength;

  @override
  void paint(Canvas c, Size size) {
    final rect = (Offset.zero & size).deflate(0.5);
    c.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.45, 1],
          colors: [
            for (final a in const [0.42, 0.06, 0.16])
              Color.fromRGBO(255, 255, 255, a * strength),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.strength != strength;
}

const _sheen = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: [0, 0.5],
  colors: [Color(0x1AFFFFFF), Color(0x00FFFFFF)],
);

/// A stadium of frosted glass over the page: the page blurred under the
/// bar's tint, a sheen and a rim. Flat, the page's own color.
class _GlassPane extends StatelessWidget {
  const _GlassPane({this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final p = r.p;
    final body = DecoratedBox(
      decoration: ShapeDecoration(
        color: r.glass ? p.bar : p.bg,
        shape: const StadiumBorder(),
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: r.glass ? null : p.fill,
          gradient: r.glass ? _sheen : null,
          shape: const StadiumBorder(),
        ),
        child: CustomPaint(
          foregroundPainter: r.glass ? _Rim(1) : null,
          child: child,
        ),
      ),
    );
    if (!r.glass) return body;
    return ClipPath(
      clipper: const ShapeBorderClipper(shape: StadiumBorder()),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: body,
      ),
    );
  }
}

/// A segmented control: floating, the tab bar's glass with equal segments;
/// else a filter's track sized to its labels. Its thumb can be dragged, and
/// turns to clear glass while held; Left and Right change it when focused.
class Segmented<T> extends StatefulWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onPicked,
    this.floating = false,
  });

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onPicked;
  final bool floating;

  @override
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>> {
  static const inset = 2.0;
  double? hoverX;
  var pressed = false;
  var onThumb = false;
  var dragging = false;
  var moved = false;
  double grab = 0, pressX = 0, pointerX = 0;

  int get count => widget.options.length;
  int get index =>
      math.max(0, widget.options.indexWhere((o) => o.$1 == widget.value));

  void _pick(int i) {
    final v = widget.options[i.clamp(0, count - 1)].$1;
    if (v != widget.value) widget.onPicked(v);
  }

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final role = widget.floating ? Role.body : Role.footnote;
    final labels = [
      for (final (i, (_, l)) in widget.options.indexed)
        paintText(
          l,
          r.text(role, weight: i == index ? FontWeight.w600 : FontWeight.w400),
        ).width,
    ];
    final height = widget.floating ? 36.0 : 28.0;
    return LayoutBuilder(
      builder: (context, box) {
        final widths = widget.floating
            ? [for (final _ in labels) (box.maxWidth - 2 * inset) / count]
            : [for (final w in labels) w + 24];
        final starts = [inset];
        for (final w in widths) {
          starts.add(starts.last + w);
        }
        int at(double x) {
          for (var i = 0; i < count; i++) {
            if (x < starts[i + 1]) return i;
          }
          return count - 1;
        }

        double center(int i) => starts[i] + widths[i] / 2;
        final held = pressed && onThumb;
        final target = dragging
            ? (pointerX - grab).clamp(center(0), center(count - 1))
            : center(index);
        final shown = dragging ? at(target) : index;
        final hovered = hoverX == null || pressed ? null : at(hoverX!);

        Widget thumb(double px, double lift) {
          final grow = r.glass ? lift : 0.0;
          final w = widths[at(px)] * (1 + 0.06 * grow);
          final h = (height - 2 * inset) * (1 + 0.6 * grow);
          final fill = Color.lerp(r.p.pill, r.p.clear, grow)!;
          return Positioned(
            left: px - w / 2,
            top: (height - h) / 2,
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (grow > 0)
                  Positioned(
                    left: w / 2 - h * 2,
                    top: -h * 1.5,
                    width: h * 4,
                    height: h * 4,
                    child: Transform.scale(
                      scaleX: w / h,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.25,
                            colors: [
                              r.p.accent.withValues(alpha: 0.35 * grow),
                              r.p.accent.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(h / 2),
                    ),
                  ),
                ),
                if (grow > 0)
                  Positioned.fill(
                    child: Opacity(
                      opacity: grow,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: _sheen,
                          borderRadius: BorderRadius.circular(h / 2),
                        ),
                        child: CustomPaint(painter: _Rim(grow)),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        final track = widget.floating
            ? const _GlassPane()
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: r.p.fill,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
                child: r.glass ? CustomPaint(painter: _Rim(0.5)) : null,
              );
        final body = SizedBox(
          width: widget.floating ? box.maxWidth : starts.last + inset,
          height: height,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: held ? 1 : 0),
            duration: Motion.of(context, const Duration(milliseconds: 220)),
            curve: Curves.easeOutCubic,
            builder: (context, lift, _) => TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: dragging
                  ? Duration.zero
                  : Motion.of(context, const Duration(milliseconds: 350)),
              curve: SpringCurve(
                Motion.follow,
                const Duration(milliseconds: 350),
              ),
              builder: (context, px, _) => Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: track),
                  if (hovered != null && hovered != index)
                    Positioned(
                      left: starts[hovered],
                      top: inset,
                      width: widths[hovered],
                      height: height - 2 * inset,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: r.p.fill,
                          borderRadius: BorderRadius.circular(height / 2),
                        ),
                      ),
                    ),
                  thumb(px, lift),
                  for (final (i, (_, l)) in widget.options.indexed)
                    Positioned(
                      left: starts[i],
                      width: widths[i],
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: DText(
                          l,
                          role: role,
                          weight: i == shown
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );

        return Focus(
          onKeyEvent: (_, e) {
            if (e is KeyUpEvent) return KeyEventResult.ignored;
            if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
              _pick(index - 1);
            } else if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
              _pick(index + 1);
            } else {
              return KeyEventResult.ignored;
            }
            return KeyEventResult.handled;
          },
          child: Builder(
            builder: (context) => MouseRegion(
              cursor: SystemMouseCursors.click,
              onHover: (e) => setState(() => hoverX = e.localPosition.dx),
              onExit: (_) => setState(() => hoverX = null),
              child: Listener(
                onPointerDown: (e) {
                  Focus.of(context).requestFocus();
                  final x = e.localPosition.dx;
                  setState(() {
                    pressed = true;
                    moved = false;
                    pressX = pointerX = x;
                    onThumb = (x - center(index)).abs() < widths[index] / 2 + 8;
                    grab = x - center(index);
                  });
                  if (!onThumb && widget.floating) _pick(at(x));
                },
                onPointerMove: (e) {
                  final x = e.localPosition.dx;
                  if ((x - pressX).abs() <= 4 && !moved) return;
                  setState(() {
                    pointerX = x;
                    moved = true;
                    dragging = onThumb;
                  });
                },
                onPointerUp: (e) {
                  final x = e.localPosition.dx;
                  if (dragging) {
                    _pick(at(target));
                  } else if (!onThumb && !moved) {
                    _pick(at(x));
                  }
                  setState(() => pressed = dragging = false);
                },
                onPointerCancel: (_) =>
                    setState(() => pressed = dragging = false),
                child: AnimatedScale(
                  scale: held ? 1.04 : 1,
                  duration: Duration(milliseconds: held ? 100 : 200),
                  curve: Curves.easeOutCubic,
                  child: Focus.of(context).hasFocus
                      ? DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(height),
                            border: Border.all(
                              color: r.p.accent,
                              width: 2,
                              strokeAlign: BorderSide.strokeAlignOutside,
                            ),
                          ),
                          child: body,
                        )
                      : body,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

double scrollTarget(double pixels, double dy, double max) =>
    (pixels + dy).clamp(0, max);

double? deskScroll(
  LogicalKeyboardKey k, {
  required bool shift,
  required double page,
}) => switch (k) {
  LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.keyJ => 64,
  LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.keyK => -64,
  LogicalKeyboardKey.pageDown => page,
  LogicalKeyboardKey.space => shift ? -page : page,
  LogicalKeyboardKey.pageUp => -page,
  LogicalKeyboardKey.home => -double.infinity,
  LogicalKeyboardKey.end => double.infinity,
  _ => null,
};
