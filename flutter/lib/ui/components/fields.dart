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

/// [style] shrunk until no word of [text] breaks in [width], never below its
/// size at 100% text.
TextStyle fitWords(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
) {
  final widest = widestWord(context, text, style);
  return widest <= width
      ? style
      : _shrunk(context, style, width / widest * 0.98);
}

/// [text] in [style], shrunk as [fitWords] does to the width it gets.
class FitTxt extends StatelessWidget {
  const FitTxt(this.text, this.style, {super.key, this.color, this.maxLines});

  final String text;
  final TextStyle style;
  final Color? color;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => Txt(
      text,
      fitWords(context, text, style, c.maxWidth),
      color: color,
      maxLines: maxLines,
    ),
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

/// The outline of a box that holds a value: [Palette.edge], or a hairline
/// where [faint]. Drawn over the box, so it takes no room from the value.
BoxDecoration fieldEdge(Palette p, {bool faint = false}) => BoxDecoration(
  border: Border.all(
    color: faint ? p.separator : p.edge,
    width: Sizes.hairline,
  ),
  borderRadius: BorderRadius.circular(Radii.md),
);

/// The room a [NumberField]'s L or R mark takes before its number.
double markWidth(BuildContext context) =>
    textWidth(context, 'R', TextStyles.footnote) + Space.xs;

const _caret = 2.0;

String? _fieldTooltip(String value, String label) =>
    defaultTargetPlatform == TargetPlatform.android && value.isNotEmpty
    ? label
    : null;

/// A number in an outlined field, right-aligned, [width] wide or as wide as its
/// text needs, the outline [faint] on a set that is not the current one;
/// [mark] (L or R) sits at its start. Losing focus calls [onCommit], and so
/// does leaving the app, which may end it. On iOS, whose
/// number pad has no Done key, a tap outside lets go of the field.
///
/// With a [wheel] a drag up or down turns the number, and the box grows into
/// a wheel in its place while it does: at once on a [live] field, and after a
/// short hold on one whose page must scroll under a swipe. [onChanged] and
/// [onCommit] run once, as the number comes to rest, so nothing around it
/// moves under the finger; [onTurn] hears each number on the way, for a copy
/// of it shown elsewhere. A tap types over it. While [onHint] is set the
/// field shows once, by itself, that it turns, and calls it then or at the
/// first turn.
class NumberField extends StatefulWidget {
  const NumberField(
    this.value,
    this.onChanged, {
    super.key,
    required this.label,
    this.placeholder = '0',
    this.width = 88,
    this.color,
    this.faint = false,
    this.mark,
    this.onCommit,
    this.decimal = false,
    this.enabled = true,
    required this.wheel,
    this.live = true,
    this.style,
    this.onHint,
    this.onTurn,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String placeholder;
  final double width;
  final Color? color;
  final bool faint;
  final String? mark;
  final VoidCallback? onCommit;
  final bool decimal;

  /// Off, the field shows its value dimmed, read-only, and takes no tap or
  /// focus.
  final bool enabled;
  final WheelRange wheel;
  final bool live;

  /// The number's style, body when null.
  final TextStyle? style;
  final VoidCallback? onHint;
  final ValueChanged<String>? onTurn;

  @override
  State<NumberField> createState() => NumberFieldState();
}

/// A hold that takes a still finger, so one slowly scrolling the page never
/// starts it.
class _Hold extends LongPressGestureRecognizer {
  _Hold() : super(duration: Motion.wheelHold);

  @override
  double get preAcceptSlopTolerance => Sizes.wheelStill;
}

class NumberFieldState extends State<NumberField>
    with TickerProviderStateMixin {
  final _card = OverlayPortalController();
  late final AnimationController _shown;
  late final CurvedAnimation _grown;
  _Turn? _turn;
  Timer? _hintWait;
  bool _hinted = false;

  /// Whether any number has turned since the app started, which tells all
  /// the hint would.
  static bool _known = false;
  bool _caught = false;
  bool _dragging = false;
  GestureRecognizer? _by;
  double _moved = 0;
  Duration _downAt = Duration.zero;
  Duration _held = Duration.zero;
  bool _typing = false;
  bool _ring = false;
  double? _odd;
  (WheelRange, double?, List<double?>)? _made;

  double? get _number => double.tryParse(widget.value);

  List<double?> get _stops {
    final range = widget.wheel;
    if (_made case (final r, final o, final stops)
        when r == range && o == _odd) {
      return stops;
    }
    final stops = range.stops(_odd);
    _made = (range, _odd, stops);
    return stops;
  }

  int get _index =>
      math.max(0, _stops.indexOf(_number ?? widget.wheel.start?.toDouble()));

  void _keepOdd() {
    if (_number case final n?) {
      if (_made == null || !_stops.contains(n)) _odd = n;
    }
  }

  String _textOf(double? v) => switch (v) {
    null => '',
    final v when v % 1 == 0 => '${v.toInt()}'.padLeft(widget.wheel.digits, '0'),
    final v => '$v',
  };

  String _textAt(int i) => _textOf(_stops[i]);

  /// What the wheel shows for [v]: the field's own gray text on the
  /// suggestion nobody has moved.
  String _shownOf(double? v) {
    if (v == null) return '–';
    if (_suggesting && v == widget.wheel.start?.toDouble()) {
      return widget.placeholder;
    }
    return widget.wheel.step < 1 ? v.toStringAsFixed(1) : _textOf(v);
  }

  bool get _suggesting => widget.value.isEmpty && !(_turn?.turned ?? false);

  void _turnTo(int i) => widget.onChanged(_textAt(i));

  void _step(int by) {
    final to = _index + by;
    if (to < 0 || to >= _stops.length) return;
    Haptics.selectionClick();
    _turnTo(to);
    widget.onCommit?.call();
  }

  /// Opens the number pad on the field.
  void open() => _type();

  /// Whether a number is under a finger or still gliding.
  bool get turning => _turn != null && !_turn!.over;

  void _start({required bool hint}) {
    _drop();
    late final _Turn turn;
    turn = _turn = _Turn(
      this,
      stops: _stops,
      from: _index,
      glides: Motion.on(context),
      hint: hint,
      onPass: (i) => widget.onTurn?.call(_textOf(turn.stops[i])),
      onRest: (i) {
        if (turn.turned) {
          widget.onChanged(_textOf(turn.stops[i]));
          widget.onCommit?.call();
        }
        _shown.reverse().then((_) {
          if (_turn == turn) setState(_drop);
        });
      },
    );
    setState(_card.show);
    _shown
      ..duration = Motion.of(context, Motion.wheelIn)
      ..reverseDuration = Motion.of(context, Motion.wheelOut)
      ..forward();
  }

  void _drop() {
    if (_card.isShowing) _card.hide();
    _turn?.dispose();
    _turn = null;
  }

  /// [by] takes the number, unless another finger is turning it.
  void _grab(GestureRecognizer by) {
    if (_dragging && turning) return;
    if (!turning) {
      FocusManager.instance.primaryFocus?.unfocus();
      _known = true;
      _wasHinted();
      _start(hint: false);
    }
    _dragging = true;
    _by = by;
    _moved = 0;
    _turn!.grab();
  }

  void _drag(GestureRecognizer by, double dy) {
    if (_by == by && turning) _turn!.drag(dy);
  }

  void _let(GestureRecognizer by, double speed) {
    if (_by != by) return;
    _dragging = false;
    _by = null;
    if (turning) _turn!.drop(speed);
  }

  /// A touch on numbers still gliding stops them, and is no tap that types.
  void _down(PointerDownEvent e) {
    _downAt = e.timeStamp;
    if (_turn case final t? when t.hint) t.rest();
    _caught = turning;
    if (_caught) _turn!.grab();
  }

  void _up(PointerEvent e) {
    _held = e.timeStamp - _downAt;
    if (_caught && !_dragging && turning) _turn!.drop(0);
  }

  void _tap() {
    if (!_caught) _type();
  }

  void _wasHinted() {
    _hintWait?.cancel();
    if (_hinted) return;
    _hinted = true;
    widget.onHint?.call();
  }

  void _waitToHint() {
    if (widget.onHint == null || _hinted || (_hintWait?.isActive ?? false)) {
      return;
    }
    _hintWait = Timer(Motion.wheelHintWait, () {
      final typing = FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>();
      if (!mounted || typing != null || _turn != null) return;
      if (_known) return _wasHinted();
      if (!_inSight()) return;
      _wasHinted();
      _start(hint: true);
      _turn!.show();
    });
  }

  /// Whether a finger on the field would reach it: it is on the screen, with
  /// no bar, sheet or page over it.
  bool _inSight() {
    final box = context.findRenderObject()! as RenderBox;
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hit,
      box.localToGlobal(box.size.center(Offset.zero)),
      View.of(context).viewId,
    );
    return hit.path.any((e) => e.target == box);
  }

  void _type() {
    _turn?.rest();
    setState(() => _typing = true);
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  Widget _touched(Map<Type, GestureRecognizerFactory> gestures, Widget child) =>
      Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: gestures,
          child: child,
        ),
      );

  Map<Type, GestureRecognizerFactory> _gestures({required bool atOnce}) => {
    if (atOnce)
      VerticalDragGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
            VerticalDragGestureRecognizer.new,
            (r) => r
              ..gestureSettings = const DeviceGestureSettings(
                touchSlop: Sizes.wheelSlop,
              )
              ..onStart = ((_) => _grab(r))
              ..onUpdate = ((d) => _drag(r, d.delta.dy))
              ..onEnd = ((d) => _let(r, d.velocity.pixelsPerSecond.dy)),
          )
    else
      _Hold: GestureRecognizerFactoryWithHandlers<_Hold>(_Hold.new, (r) {
        r
          ..onLongPressStart = (_) {
            Haptics.selectionClick();
            _grab(r);
          }
          ..onLongPressMoveUpdate = (d) {
            final dy = d.offsetFromOrigin.dy;
            _drag(r, dy - _moved);
            _moved = dy;
          }
          ..onLongPressEnd = (d) {
            final brief = _held < kLongPressTimeout;
            final tap = brief && !_caught && !(_turn?.turned ?? true);
            _let(r, d.velocity.pixelsPerSecond.dy);
            if (tap) _type();
          }
          ..onLongPressCancel = () => _let(r, 0);
      }),
  };

  /// [child] as one adjustable control: its number, a step either way, and
  /// the number pad on activating it.
  Widget _adjustable(Widget child) {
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
      hint: widget.value.isEmpty && widget.wheel.start != null
          ? 'Suggested'
          : null,
      increasedValue: up ? say(i + 1) : null,
      decreasedValue: down ? say(i - 1) : null,
      onIncrease: up ? () => _step(1) : null,
      onDecrease: down ? () => _step(-1) : null,
      onTap: widget.enabled ? _type : null,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _type();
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
      foregroundDecoration: _ring
          ? BoxDecoration(
              border: Border.all(color: p.accent, width: Sizes.focusRing),
              borderRadius: BorderRadius.circular(Radii.md),
            )
          : fieldEdge(p, faint: widget.faint),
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
        TapRegion(
          groupId: this,
          child: _touched(
            {
              if (widget.enabled) ...{
                ..._gestures(atOnce: widget.live),
                TapGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                      TapGestureRecognizer.new,
                      (r) => r.onTap = _tap,
                    ),
              },
            },
            _box(
              context,
              width,
              _marked(
                context,
                Padding(
                  padding: EdgeInsetsDirectional.only(start: mark),
                  child: Align(
                    heightFactor: 1,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Txt(
                      empty ? _rest : widget.value,
                      _style,
                      color: empty ? p.fg3 : widget.color ?? p.fg,
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The gray text with nothing entered: a dash on a [NumberField.live] one
  /// with nothing to suggest.
  String get _rest =>
      widget.placeholder.isEmpty && widget.live ? '–' : widget.placeholder;

  Widget _popout(BuildContext context, OverlayChildLayoutInfo field) {
    final p = RepsilonTheme.of(context);
    final turn = _turn;
    if (turn == null) return const SizedBox.shrink();
    final large = _style.fontSize! > TextStyles.title1.fontSize!;
    final style = large ? _style : TextStyles.tabularOf(TextStyles.title1);
    final widest = [
      for (final v in {turn.stops.first, turn.stops.last, _number})
        textWidth(context, _shownOf(v), style),
    ].reduce(math.max);
    return PopScope(
      onPopInvokedWithResult: (_, _) => turn.rest(),
      child: ExcludeSemantics(
        child: _Popout(
          turn: turn,
          grown: _grown,
          box:
              MatrixUtils.transformPoint(
                field.childPaintTransform,
                Offset.zero,
              ) &
              field.childSize,
          textOf: (i) => _shownOf(turn.stops[i]),
          colorOf: (i) => _suggesting || turn.stops[i] == null
              ? p.fg3
              : widget.color ?? p.fg,
          edge: fieldEdge(p, faint: widget.faint),
          boxed: _style,
          style: style,
          mark: widget.mark,
          dash: _rest == '–',
          width: math.max(Sizes.touchTarget * 2, widest + Space.xxl * 2),
          touched: (card) => TapRegion(
            groupId: this,
            onTapOutside: (_) => _turn?.rest(),
            child: _touched(_gestures(atOnce: true), card),
          ),
        ),
      ),
    );
  }

  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _focused = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _shown = AnimationController(vsync: this);
    _grown = CurvedAnimation(
      parent: _shown,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _waitToHint();
    _keepOdd();
    _focus.addListener(_changed);
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        _turn?.rest();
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
    if (widget.value != _text.text) {
      _text.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
    _keepOdd();
    _waitToHint();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _hintWait?.cancel();
    _turn?.dispose();
    _grown.dispose();
    _shown.dispose();
    _focus.removeListener(_changed);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Opacity(
        opacity: _turn == null ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: _field(context),
      ),
      // Around the field, the portal's own semantics node loses its place
      // when the row changes.
      Positioned.fill(
        child: OverlayPortal.overlayChildLayoutBuilder(
          controller: _card,
          overlayChildBuilder: _popout,
          child: const SizedBox.expand(),
        ),
      ),
    ],
  );

  TextStyle get _style => TextStyles.tabularOf(widget.style ?? TextStyles.body);

  Widget _field(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = _style;
    final mark = widget.mark == null ? 0.0 : markWidth(context);
    final shown = widget.value.isEmpty ? widget.placeholder : widget.value;
    final need =
        textWidth(context, shown, style) + Space.md * 2 + _caret + mark;
    final width = math.max(widget.width, need);
    if (!_typing) return _closed(context, width, mark);
    return MergeSemantics(
      child: Semantics(
        label: widget.label,
        identifier: widget.label,
        tooltip: _fieldTooltip(widget.value, widget.label),
        hint: widget.value.isEmpty && widget.placeholder.isNotEmpty
            ? widget.placeholder
            : null,
        textField: true,
        child: TextFieldTapRegion(
          child: GestureDetector(
            onTap: _focus.requestFocus,
            child: Container(
              width: width,
              constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              foregroundDecoration: fieldEdge(p, faint: widget.faint),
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
                      textInputAction: TextInputAction.done,
                      keyboardAppearance: p.brightness,
                      scrollPadding:
                          const EdgeInsets.all(20) +
                          EdgeInsets.only(bottom: BottomRoom.of(context)),
                      onChanged: widget.onChanged,
                      onTapOutside: defaultTargetPlatform == TargetPlatform.iOS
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
    );
  }
}

/// An outlined 44 dp search field with a magnifier, and a clear button while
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
        foregroundDecoration: fieldEdge(p),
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
                            child: LayoutBuilder(
                              builder: (context, box) => Txt(
                                widget.label,
                                fitLabels(
                                  context,
                                  [widget.label],
                                  TextStyles.body,
                                  box.maxWidth,
                                ),
                                color: p.fg3,
                                maxLines: 1,
                              ),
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
            excludeFromSemantics: true,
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
