part of 'session.dart';

/// The next set's row, for the bar that shows and logs the same numbers.
class _LiveSet extends ChangeNotifier {
  _SetRowState? row;
  bool _gone = false;

  void changed() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// Where the next set lands when the page moves to it.
const _nextTop = 180.0;

/// Holds the current row for the bar. When the [next] set changes to one the
/// page's header or bottom bar covers, or the Undo bar for another of the
/// [logged] sets rises over it, moves the page to it.
class _NextSet extends StatefulWidget {
  const _NextSet(this.next, this.logged, {required this.child});

  final SetKey? next;
  final int logged;
  final Widget child;

  static _LiveSet? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<_NextSetState>()?._live;

  @override
  State<_NextSet> createState() => _NextSetState();
}

class _NextSetState extends State<_NextSet> {
  final _live = _LiveSet();
  Timer? _follow;
  int _fingers = 0;

  @override
  void didUpdateWidget(_NextSet old) {
    super.didUpdateWidget(old);
    if (widget.next != old.next || widget.logged != old.logged && _inView) {
      _followSoon();
    }
  }

  bool get _inView {
    final row = _live.row;
    if (row == null || !row.mounted) return false;
    final (above, below) = row._clearance();
    return above >= 0 && below >= 0;
  }

  /// Waits out the Undo bar's rise, which makes the bottom bar taller.
  void _followSoon() {
    _follow?.cancel();
    _follow = Timer(Motion.sheetIn, _toNext);
  }

  /// Moves the page so the next set sits at [_nextTop], or lower when it opens
  /// a lift, to leave the lift's name in view. A finger down, a number turning
  /// or a page still scrolling puts it off.
  void _toNext() {
    final row = _live.row;
    if (row == null || !row.mounted || !row.widget.current) return;
    final at = Scrollable.of(row.context).position;
    if (_fingers > 0 || row._turning || at.isScrollingNotifier.value) {
      return _followSoon();
    }
    final (above, below) = row._clearance();
    if (above >= 0 && below >= 0) return;
    final head = MediaQuery.viewPaddingOf(context).top + Sizes.tapTarget;
    final lift = row.context.findAncestorStateOfType<_ExerciseBlockState>()!;
    final name = (row.context.findRenderObject()! as RenderBox)
        .localToGlobal(Offset.zero, ancestor: lift.context.findRenderObject())
        .dy;
    final want = row.widget.index > 1
        ? _nextTop - head
        : math.max(_nextTop - head, name);
    final to = (at.pixels + above - math.max(0, math.min(want, above + below)))
        .clamp(at.minScrollExtent, at.maxScrollExtent);
    if (Motion.on(context)) {
      at.animateTo(
        to,
        duration: Motion.highlightSettle,
        curve: Motion.highlightCurve,
      );
    } else {
      at.jumpTo(to);
    }
  }

  @override
  void dispose() {
    _follow?.cancel();
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _fingers++,
    onPointerUp: (_) => _fingers--,
    onPointerCancel: (_) => _fingers--,
    child: NotificationListener<ScrollStartNotification>(
      onNotification: (n) {
        if (n.dragDetails != null) _follow?.cancel();
        return false;
      },
      child: widget.child,
    ),
  );
}

/// End workout where Log was. It takes no tap for its first [_wait], so a
/// second tap meant for the last Log cannot end the workout.
class _EndInBar extends StatefulWidget {
  const _EndInBar(this.end, {super.key});

  final Widget end;

  @override
  State<_EndInBar> createState() => _EndInBarState();
}

class _EndInBarState extends State<_EndInBar> {
  static const _wait = Duration(seconds: 1);
  bool _ready = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_wait, () => setState(() => _ready = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: AbsorbPointer(absorbing: !_ready, child: widget.end),
  );
}

/// The next set, pinned under the workout: the running rest, the lift and its
/// plates, its numbers, and a wide Log. The numbers are the current row's own.
/// On a short screen, for its text size, it keeps the rest, the numbers and
/// Log, side by side where they fit; with the [keyboard] up there, the numbers
/// and Log alone. RPE stays in the row where the text is large or the numbers
/// leave it no room.
class _SetBar extends StatefulWidget {
  const _SetBar({
    required this.sets,
    required this.rest,
    required this.onSkipRest,
    required this.onWheelHint,
    required this.keyboard,
    required this.lighter,
    required this.onLighter,
  });

  final int sets;
  final Rest? rest;
  final VoidCallback onSkipRest;
  final VoidCallback? onWheelHint;
  final double keyboard;

  /// The lower weight to offer after a missed set, unless this set has a
  /// weight of its own.
  final int? lighter;
  final ValueChanged<int> onLighter;

  @override
  State<_SetBar> createState() => _SetBarState();
}

typedef _Part = ({
  String head,
  bool timer,
  double min,
  Widget Function(double) build,
});

class _SetBarState extends State<_SetBar> {
  static const _gap = Space.sm;
  final _logKey = GlobalKey();
  late final _live = _NextSet.maybeOf(context)!;

  void _log() {
    final row = _live.row;
    if (row == null || !row.mounted || row._logged != null) return;
    row._check(_logKey);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _live,
    builder: (context, _) {
      final row = _live.row;
      if (row == null || !row.mounted) return const SizedBox.shrink();
      final own = row._w.isNotEmpty && row._w != '${row.widget.defaultWeight}';
      final offer = widget.keyboard > 0 || own ? null : widget.lighter;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwapFade(
            child: offer == null
                ? const SizedBox(width: double.infinity)
                : Container(
                    key: const ValueKey('lighter'),
                    width: double.infinity,
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: Semantics(
                      container: true,
                      liveRegion: true,
                      child: Suggestion(offer, () {
                        row._turn(() => row._w = '');
                        widget.onLighter(offer);
                      }, text: 'Go lighter from here?'),
                    ),
                  ),
          ),
          LayoutBuilder(
            builder: (context, box) => _bar(context, row, box.maxWidth),
          ),
        ],
      );
    },
  );

  List<_Part> _parts(BuildContext context, _SetRowState row) {
    final w = row.widget;
    final mark = w.oneSided ? markWidth(context) : 0.0;
    double min(String sample, String head) =>
        fieldCol(context, Sizes.tapTarget, sample, head);
    final reps = min(w.hold ? '000' : '00', w.hold ? 'Sec' : 'Reps') + mark;
    final timeRight =
        w.oneSided &&
        (row._ticker.isActive ? row._timingRight : row._r.isNotEmpty);
    return [
      (
        head: 'lb',
        timer: false,
        min: min((row._weight() ?? 0) > 999 ? '0000' : '000', 'lb'),
        build: (width) =>
            row._weightField(width, bar: true, onHint: widget.onWheelHint),
      ),
      (
        head: w.hold ? 'Sec' : 'Reps',
        timer: false,
        min: reps,
        build: (width) => row._repsField(width, bar: true),
      ),
      if (w.oneSided)
        (
          head: w.hold ? 'Sec' : 'Reps',
          timer: false,
          min: reps,
          build: (width) => row._repsField(width, right: true, bar: true),
        ),
      if (w.hold)
        (
          head: !w.oneSided ? '' : (timeRight ? 'R' : 'L'),
          timer: true,
          min: checkSize,
          build: (width) => SizedBox(
            width: width,
            child: Center(child: row._timer(timeRight, null, bar: true)),
          ),
        ),
      if (!largeText(context))
        (
          head: 'RPE',
          timer: false,
          min: min('9.5', 'RPE'),
          build: (width) => row._rpeField(width, bar: true),
        ),
    ];
  }

  static double _sum(List<_Part> parts) =>
      parts.fold(-_gap, (sum, p) => sum + p.min + _gap);

  /// [parts] sharing [width], shrunk to it when they need more.
  Widget _numbers(
    BuildContext context,
    List<_Part> parts,
    double width, {
    bool heads = true,
  }) {
    final spare = math.max(0.0, width - _sum(parts)) / parts.length;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            spacing: _gap,
            children: [
              for (final part in parts)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Space.xs,
                  children: [
                    if (heads)
                      SizedBox(
                        width: part.min + spare,
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            end: part.timer ? 0 : Space.md,
                          ),
                          child: Txt(
                            part.head,
                            TextStyles.caption,
                            color: RepsilonTheme.of(context).fg2,
                            maxLines: 1,
                            align: part.timer
                                ? TextAlign.center
                                : TextAlign.end,
                          ),
                        ),
                      ),
                    part.build(part.min + spare),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, _SetRowState row, double width) {
    final w = row.widget;
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final short =
        MediaQuery.sizeOf(context).height - widget.keyboard < 600 * scale;
    final all = _parts(context, row);
    final parts = _sum(all) <= width || largeText(context)
        ? all
        : all.sublist(0, all.length - 1);
    final need = _sum(parts);
    final logWidth =
        textWidth(context, 'Log', PillButton.mainStyle) + Space.xl * 2 + 1;
    final spare = width - need - logWidth - Space.md;
    final wide =
        short &&
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        spare - Space.md >= SmallPill.widthOf(context, RestBar.skipText);
    final name = Txt(w.exName, TextStyles.title3, maxLines: 1);
    final plates = switch ((w.plates, row._weight())) {
      (final pl?, final wt?) => PlateLine(pl, wt, style: TextStyles.headline),
      _ => null,
    };
    final rest = SwapFade(
      child: switch (widget.rest) {
        final r? => Padding(
          key: const ValueKey('rest'),
          padding: EdgeInsets.only(bottom: wide ? 0 : Space.md),
          child: RestBar(r, widget.onSkipRest, brief: short),
        ),
        null when wide => Column(
          key: const ValueKey('lift'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in [name, ?plates])
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: line,
              ),
          ],
        ),
        null => const SizedBox(width: double.infinity),
      },
    );
    final log = KeyedSubtree(
      key: _logKey,
      child: PillButton(
        short ? 'Log' : 'Log set ${w.index} of ${widget.sets}',
        _log,
        primary: true,
        writes: true,
      ),
    );
    final unseen = row._passingUnseen;
    if (!short) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          rest,
          Stack(
            children: [
              Visibility.maintain(
                visible: unseen == null,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.md,
                    children: [name, ?plates],
                  ),
                ),
              ),
              if (unseen != null)
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.md,
                    children: [
                      Flexible(
                        fit: row._passing!.$1 == 3
                            ? FlexFit.loose
                            : FlexFit.tight,
                        child: name,
                      ),
                      Txt(
                        unseen,
                        TextStyles.tabularOf(TextStyles.title3),
                        color: RepsilonTheme.of(context).accent,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.xs),
          _numbers(context, parts, width),
          const SizedBox(height: Space.md),
          log,
        ],
      );
    }
    final beside = spare >= 0;
    final side = need + (wide ? 0 : spare);
    final typing = widget.keyboard > 0;
    final numbers = _numbers(
      context,
      [
        for (final part in parts)
          if (need <= width || !part.timer) part,
      ],
      beside ? side : width,
      heads: !typing,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide && !typing) rest,
        if (beside)
          Row(
            spacing: Space.md,
            crossAxisAlignment: wide
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.end,
            children: [
              if (wide) Expanded(child: rest),
              numbers,
              SizedBox(width: logWidth, child: log),
            ],
          )
        else ...[
          numbers,
          const SizedBox(height: Space.sm),
          Row(
            spacing: Space.md,
            children: [
              if (need > width)
                for (final part in parts)
                  if (part.timer) part.build(part.min),
              Expanded(child: log),
            ],
          ),
        ],
      ],
    );
  }
}
