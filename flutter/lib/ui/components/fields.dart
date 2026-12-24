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
      final size = style.fontSize!;
      final floor = size / MediaQuery.textScalerOf(context).scale(size);
      final k = math.max(c.maxWidth / widest * 0.98, floor);
      return Txt(text, style.copyWith(fontSize: size * k));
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

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final _text = TextEditingController(text: widget.value);
  FocusNode? _own;
  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());
  bool _focused = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        if (_focused) _focus.unfocus();
      },
    );
  }

  void _changed() {
    if (_focused && !_focus.hasFocus) widget.onCommit?.call();
    _focused = _focus.hasFocus;
  }

  @override
  void didUpdateWidget(NumberField old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      (old.focus ?? _own)?.removeListener(_changed);
      _focus.addListener(_changed);
    }
    if (widget.value != _text.text) _text.text = widget.value;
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
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final style = TextStyles.tabularOf(TextStyles.body);
    final mark = widget.mark == null ? 0.0 : markWidth(context);
    final shown = widget.value.isEmpty ? widget.placeholder : widget.value;
    final need =
        textWidth(context, shown, style) + Space.md * 2 + _caret + mark;
    return MergeSemantics(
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
                  width: math.max(widget.width, need),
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
                          onTapUpOutside:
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
