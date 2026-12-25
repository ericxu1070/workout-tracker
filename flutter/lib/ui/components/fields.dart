part of '../components.dart';

/// How wide [text] sets in [style] at the current text scale.
/// The width of [text]'s widest run the line breaker cannot split, in [style]
/// at the text size the reader chose.
double widestWord(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.minIntrinsicWidth;
  painter.dispose();
  return width;
}

/// [style] shown at [k] of its size, never below its size at 100% text.
/// Android enlarges small text more than large, so [k] times the font size
/// would show too big.
TextStyle _shrunk(BuildContext context, TextStyle style, double k) {
  final scaler = MediaQuery.textScalerOf(context);
  var size = style.fontSize!;
  final want = math.max(scaler.scale(size) * k, size);
  for (var i = 0; i < 8; i++) {
    size *= want / scaler.scale(size);
  }
  return style.copyWith(fontSize: size);
}

/// [text] in [style], shrunk until no word breaks, never below its size at
/// 100% text.
class FitTxt extends StatelessWidget {
  const FitTxt(this.text, this.style, {super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final widest = widestWord(context, text, style);
      if (widest <= c.maxWidth) return Txt(text, style);
      return Txt(text, _shrunk(context, style, c.maxWidth / widest * 0.98));
    },
  );
}

/// [text] broken at the space that leaves its wider line narrowest in
/// [style], or whole when it has no space.
String twoLines(BuildContext context, String text, TextStyle style) {
  final cuts = [
    for (var i = 0; i < text.length; i++)
      if (text[i] == ' ') i,
  ];
  if (cuts.isEmpty) return text;
  double wider(int i) => math.max(
    textWidth(context, text.substring(0, i), style),
    textWidth(context, text.substring(i + 1), style),
  );
  final at = cuts.reduce((a, b) => wider(b) < wider(a) ? b : a);
  return '${text.substring(0, at)}\n${text.substring(at + 1)}';
}

double textHeight(BuildContext context, String text, TextStyle style) =>
    (TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      textHeightBehavior: TextStyles.trim,
    )..layout()).height;

double textWidth(BuildContext context, String text, TextStyle style) =>
    (TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout()).width;

/// The room a [NumberField]'s L or R mark takes before its number.
double markWidth(BuildContext context) =>
    textWidth(context, 'R', TextStyles.footnote) + Space.xs;

const _caret = 2.0;

String? _fieldTooltip(String value, String label) =>
    defaultTargetPlatform == TargetPlatform.android && value.isNotEmpty
    ? label
    : null;

/// A number in a filled field, right-aligned, [width] wide or as wide as its
/// text needs; [mark] (L or R) sits at its start. Losing focus calls
/// [onCommit], and so does leaving the app, which may end it. On iOS, whose
/// number pad has no Done key, a tap outside lets go of the field.
///
/// With a [wheel] the number is turned, not typed: a tap opens the wheel over
/// the field, and a [live] field is the wheel itself. [onChanged] then gets
/// each number passing the middle and [onCommit] runs once as it comes to
/// rest. A tap on the wheel's middle, or its keyboard button, types it.
class NumberField extends StatefulWidget {
  const NumberField(
    this.value,
    this.onChanged, {
    super.key,
    required this.label,
    this.placeholder = '0',
    this.width = 88,
    this.color,
    this.fill,
    this.mark,
    this.onCommit,
    this.decimal = false,
    this.last = true,
    this.focus,
    this.autofocus = false,
    this.enabled = true,
    this.wheel,
    this.live = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String placeholder;
  final double width;
  final Color? color;
  final Color? fill;
  final String? mark;
  final VoidCallback? onCommit;
  final bool decimal;
  final bool last;
  final FocusNode? focus;
  final bool autofocus;

  /// Off, the field shows its value dimmed, read-only, and takes no tap or
  /// focus.
  final bool enabled;
  final WheelRange? wheel;
  final bool live;

  @override
  State<NumberField> createState() => NumberFieldState();
}

class NumberFieldState extends State<NumberField> {
  final _card = OverlayPortalController();
  final _liveWheel = GlobalKey<_WheelState>();
  final _cardWheel = GlobalKey<_WheelState>();
  bool _typing = false;
  bool _ring = false;
  double? _odd;
  (WheelRange, double?, List<double?>)? _made;

  GlobalKey<_WheelState> get _wheel =>
      _card.isShowing ? _cardWheel : _liveWheel;

  double? get _number => double.tryParse(widget.value);

  List<double?> get _stops {
    final range = widget.wheel!;
    if (_made case (final r, final o, final stops)
        when r == range && o == _odd) {
      return stops;
    }
    final stops = range.stops(_odd);
    _made = (range, _odd, stops);
    return stops;
  }

  int get _index =>
      math.max(0, _stops.indexOf(_number ?? widget.wheel!.start?.toDouble()));

  void _keepOdd() {
    if (_number case final n? when widget.wheel != null) {
      if (_made == null || !_stops.contains(n)) _odd = n;
    }
  }

  String _textAt(int i) => switch (_stops[i]) {
    null => '',
    final v when v % 1 == 0 => '${v.toInt()}',
    final v => '$v',
  };

  String _shownAt(int i) {
    if (widget.value.isEmpty && i == _index && widget.wheel!.start != null) {
      return widget.placeholder;
    }
    final text = _textAt(i);
    return text.isEmpty ? '–' : text;
  }

  void _turnTo(int i) => widget.onChanged(_textAt(i));

  void _step(int by) {
    final to = _index + by;
    if (to < 0 || to >= _stops.length) return;
    Haptics.selectionClick();
    _turnTo(to);
    widget.onCommit?.call();
  }

  /// Opens the wheel over the field.
  void open() {
    if (_card.isShowing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(_card.show);
  }

  void _close() {
    if (!_card.isShowing) return;
    _wheel.currentState?.rest();
    if (mounted) setState(_card.hide);
  }

  void _type() {
    _close();
    setState(() => _typing = true);
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Rect _anchor() {
    final box = context.findRenderObject()! as RenderBox;
    final over = Overlay.of(context).context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero, ancestor: over) & box.size;
  }

  Widget _turning(
    BuildContext context, {
    required TextStyle style,
    required int rows,
    AlignmentGeometry alignment = AlignmentDirectional.centerEnd,
  }) {
    final p = RepsilonTheme.of(context);
    return _Wheel(
      key: _wheel,
      count: _stops.length,
      index: _index,
      textOf: _shownAt,
      onIndex: _turnTo,
      onSettle: () => widget.onCommit?.call(),
      onTap: _type,
      style: style,
      color: widget.value.isEmpty ? p.fg3 : widget.color ?? p.fg,
      extent: wheelExtent(context, style),
      rows: rows,
      alignment: alignment,
    );
  }

  /// [child] as one adjustable control: its number, a step either way, and
  /// [onTap] on activating it.
  Widget _adjustable(Widget child, VoidCallback onTap) {
    final i = _index;
    String say(int i) => _textAt(i).isEmpty ? 'Not set' : _textAt(i);
    final up = widget.enabled && i < _stops.length - 1;
    final down = widget.enabled && i > 0;
    return Semantics(
      container: true,
      slider: true,
      enabled: widget.enabled,
      label: widget.label,
      identifier: widget.label,
      value: say(i),
      hint: widget.value.isEmpty && widget.wheel!.start != null
          ? 'Suggested'
          : null,
      increasedValue: up ? say(i + 1) : null,
      decreasedValue: down ? say(i - 1) : null,
      onIncrease: up ? () => _step(1) : null,
      onDecrease: down ? () => _step(-1) : null,
      onTap: widget.enabled ? onTap : null,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap();
              return null;
            },
          ),
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (i) {
              switch (i.direction) {
                case TraversalDirection.up:
                  _step(1);
                case TraversalDirection.down:
                  _step(-1);
                case final d:
                  FocusManager.instance.primaryFocus?.focusInDirection(d);
              }
              return null;
            },
          ),
        },
        child: ExcludeSemantics(child: child),
      ),
    );
  }

  Widget _box(BuildContext context, double width, Widget child) {
    final p = RepsilonTheme.of(context);
    return Container(
      width: width,
      constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: widget.fill ?? p.fill,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      foregroundDecoration: _ring
          ? BoxDecoration(
              border: Border.all(color: p.accent, width: Sizes.focusRing),
              borderRadius: BorderRadius.circular(Radii.md),
            )
          : null,
      child: child,
    );
  }

  Widget _marked(BuildContext context, Widget child) => Stack(
    alignment: AlignmentDirectional.centerEnd,
    children: [
      if (widget.mark case final m?)
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          child: Center(
            child: ExcludeSemantics(
              child: Txt(
                m,
                TextStyles.footnote,
                color: RepsilonTheme.of(context).fg2,
                maxLines: 1,
              ),
            ),
          ),
        ),
      child,
    ],
  );

  Widget _closed(BuildContext context, double width, double mark) {
    final p = RepsilonTheme.of(context);
    final empty = widget.value.isEmpty;
    return Opacity(
      opacity: widget.enabled ? 1 : Motion.disabledOpacity,
      child: _adjustable(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? open : null,
          child: _box(
            context,
            width,
            _marked(
              context,
              Container(
                padding: EdgeInsetsDirectional.only(start: mark),
                height: widget.live && widget.enabled
                    ? wheelExtent(
                            context,
                            TextStyles.tabularOf(TextStyles.body),
                          ) *
                          3
                    : null,
                child: Align(
                  heightFactor: 1,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Txt(
                    empty ? widget.placeholder : widget.value,
                    TextStyles.tabularOf(TextStyles.body),
                    color: empty ? p.fg3 : widget.color ?? p.fg,
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
        open,
      ),
    );
  }

  Widget _opened(BuildContext context) {
    final style = TextStyles.tabularOf(TextStyles.title2);
    final widest = [
      for (final i in [0, _index, _stops.length - 1])
        textWidth(context, _shownAt(i), style),
    ].reduce(math.max);
    return _WheelCard(
      anchor: _anchor(),
      label: widget.label,
      onType: _type,
      onClose: _close,
      wheel: (rows) => _adjustable(
        SizedBox(
          width: math.max(Sizes.tapTarget, widest + Space.sm),
          child: _turning(
            context,
            style: style,
            rows: rows,
            alignment: Alignment.center,
          ),
        ),
        _type,
      ),
    );
  }

  late final _text = TextEditingController(text: widget.value);
  FocusNode? _own;
  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());
  bool _focused = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _keepOdd();
    _focus.addListener(_changed);
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        _wheel.currentState?.rest();
        if (_focused) _focus.unfocus();
      },
    );
  }

  void _changed() {
    final left = _focused && !_focus.hasFocus;
    _focused = _focus.hasFocus;
    if (!left) return;
    if (mounted) setState(() => _typing = false);
    widget.onCommit?.call();
  }

  @override
  void didUpdateWidget(NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focus != widget.focus) {
      (oldWidget.focus ?? _own)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
    if (widget.value != _text.text) _text.text = widget.value;
    _keepOdd();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _focus.removeListener(_changed);
    _own?.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _card,
    overlayChildBuilder: _opened,
    child: _field(context),
  );

  Widget _field(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = TextStyles.tabularOf(TextStyles.body);
    final mark = widget.mark == null ? 0.0 : markWidth(context);
    final shown = widget.value.isEmpty ? widget.placeholder : widget.value;
    final need =
        textWidth(context, shown, style) + Space.md * 2 + _caret + mark;
    final width = math.max(widget.width, need);
    if (widget.wheel != null && !_typing) {
      return widget.live && widget.enabled && !_card.isShowing
          ? _adjustable(
              _box(
                context,
                width,
                _marked(context, _turning(context, style: style, rows: 3)),
              ),
              _type,
            )
          : _closed(context, width, mark);
    }
    final field = MergeSemantics(
      child: Semantics(
        label: widget.label,
        identifier: widget.label,
        tooltip: _fieldTooltip(widget.value, widget.label),
        hint: widget.value.isEmpty && widget.placeholder.isNotEmpty
            ? widget.placeholder
            : null,
        textField: true,
        readOnly: !widget.enabled,
        child: ExcludeFocus(
          excluding: !widget.enabled,
          child: Opacity(
            opacity: widget.enabled ? 1 : Motion.disabledOpacity,
            child: TextFieldTapRegion(
              child: GestureDetector(
                onTap: widget.enabled ? _focus.requestFocus : null,
                child: Container(
                  width: width,
                  constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  decoration: BoxDecoration(
                    color: widget.fill ?? p.fill,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Stack(
                    alignment: AlignmentDirectional.centerEnd,
                    children: [
                      if (widget.mark case final m?)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ExcludeSemantics(
                            child: Txt(
                              m,
                              TextStyles.footnote,
                              color: p.fg2,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      if (widget.value.isEmpty)
                        ExcludeSemantics(
                          child: Txt(
                            widget.placeholder,
                            style,
                            color: p.fg3,
                            maxLines: 1,
                            align: TextAlign.end,
                          ),
                        ),
                      Padding(
                        padding: EdgeInsetsDirectional.only(start: mark),
                        child: EditableText(
                          controller: _text,
                          focusNode: _focus,
                          readOnly: !widget.enabled,
                          autofocus: widget.autofocus,
                          style: style.copyWith(color: widget.color ?? p.fg),
                          textAlign: TextAlign.end,
                          textHeightBehavior: TextStyles.trim,
                          cursorColor: p.accent,
                          selectionColor: withAlpha(p.accent, 0.3),
                          backgroundCursorColor: p.fg3,
                          maxLines: 1,
                          keyboardType: TextInputType.numberWithOptions(
                            decimal: widget.decimal,
                          ),
                          textInputAction: widget.last
                              ? TextInputAction.done
                              : TextInputAction.next,
                          keyboardAppearance: p.brightness,
                          scrollPadding:
                              const EdgeInsets.all(20) +
                              EdgeInsets.only(bottom: BottomRoom.of(context)),
                          onChanged: widget.onChanged,
                          onTapOutside:
                              defaultTargetPlatform == TargetPlatform.iOS
                              ? (_) => _focus.unfocus()
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.live
        ? SizedBox(
            height: wheelExtent(context, style) * 3,
            child: Center(widthFactor: 1, child: field),
          )
        : field;
  }
}

/// A filled 44 dp search field with a magnifier, and a clear button while
/// it holds text. A tap anywhere outside it lets go of the keyboard, so a
/// page opened from it, or a sheet, does not bring the keyboard back.
class SearchField extends StatefulWidget {
  const SearchField(
    this.value,
    this.onChanged, {
    super.key,
    this.label = 'Search exercises',
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(SearchField old) {
    super.didUpdateWidget(old);
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return TextFieldTapRegion(
      child: Container(
        constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
        padding: const EdgeInsetsDirectional.only(start: Space.md),
        decoration: BoxDecoration(
          color: p.fill,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            GlyphIcon(Glyph.search, color: p.fg2, size: Sizes.smallGlyph),
            const SizedBox(width: Space.sm),
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  label: widget.label,
                  identifier: widget.label,
                  tooltip: _fieldTooltip(widget.value, widget.label),
                  textField: true,
                  child: GestureDetector(
                    onTap: _focus.requestFocus,
                    child: Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [
                        if (widget.value.isEmpty)
                          ExcludeSemantics(
                            child: Txt(
                              widget.label,
                              TextStyles.body,
                              color: p.fg3,
                              maxLines: 1,
                            ),
                          ),
                        EditableText(
                          controller: _text,
                          focusNode: _focus,
                          style: TextStyles.body.copyWith(color: p.fg),
                          textHeightBehavior: TextStyles.trim,
                          cursorColor: p.accent,
                          backgroundCursorColor: p.fg3,
                          maxLines: 1,
                          textInputAction: TextInputAction.search,
                          keyboardAppearance: p.brightness,
                          onChanged: widget.onChanged,
                          onTapOutside: (_) => _focus.unfocus(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (widget.value.isNotEmpty)
              IconButton(
                Glyph.x,
                'Clear search',
                () => widget.onChanged(''),
                tint: p.fg2,
              )
            else
              const SizedBox(width: Space.md),
          ],
        ),
      ),
    );
  }
}

/// A 44 dp slider over [count] stops at [stop]: a press on the track jumps
/// there and a drag that starts on the thumb keeps its grab. With [from] the
/// fill runs from that stop either way, marked with a tick. A screen reader
/// hears each stop as [say] words it, with its unit.
class StepSlider extends StatefulWidget {
  const StepSlider(
    this.stop,
    this.count,
    this.onStop, {
    super.key,
    required this.description,
    required this.say,
    this.from,
  });

  final int stop;
  final int count;
  final ValueChanged<int> onStop;
  final String description;
  final String Function(int stop) say;
  final int? from;

  @override
  State<StepSlider> createState() => _StepSliderState();
}

class _StepSliderState extends State<StepSlider> {
  double _grab = 0;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final StepSlider(:stop, :count, :onStop, :from, :say) = widget;
    final n = math.max(count, 1);
    final frac = (stop / n).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, box) {
        const thumb = Sizes.sliderKnob;
        final track = box.maxWidth - thumb;
        final available = math.max(track, 1.0);
        int stopAt(double center) =>
            ((center - thumb / 2) / available * n).round().clamp(0, count);
        void down(DragDownDetails d) {
          final x = d.localPosition.dx;
          final center = thumb / 2 + available * stop / n;
          _grab = (x - center).abs() <= thumb ? center - x : 0;
          onStop(stopAt(x + _grab));
        }

        Widget bar(double left, double width, Color color, [double h = 4]) =>
            Positioned(
              left: left,
              width: width,
              top: (Sizes.tapTarget - h) / 2,
              height: h,
              child: DecoratedBox(
                decoration: ShapeDecoration(color: color, shape: _stadium),
              ),
            );
        final origin = from == null ? 0.0 : (from / n).clamp(0.0, 1.0);
        return Semantics(
          slider: true,
          label: widget.description,
          value: say(stop),
          increasedValue: stop < count ? say(stop + 1) : null,
          decreasedValue: stop > 0 ? say(stop - 1) : null,
          onIncrease: stop < count ? () => onStop(stop + 1) : null,
          onDecrease: stop > 0 ? () => onStop(stop - 1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragDown: down,
            onHorizontalDragUpdate: (d) =>
                onStop(stopAt(d.localPosition.dx + _grab)),
            child: SizedBox(
              height: Sizes.tapTarget,
              width: double.infinity,
              child: Stack(
                children: [
                  bar(0, box.maxWidth, p.fillPressed),
                  if (from == null)
                    bar(0, thumb / 2 + track * frac, p.accent)
                  else ...[
                    bar(thumb / 2 + track * origin - 1, 2, p.fg3, 12),
                    bar(
                      thumb / 2 + track * math.min(frac, origin),
                      track * (frac - origin).abs(),
                      p.accent,
                    ),
                  ],
                  Positioned(
                    left: track * frac,
                    top: (Sizes.tapTarget - thumb) / 2,
                    child: const SliderThumb(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
