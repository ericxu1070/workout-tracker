import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, SemanticsRole;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'haptics.dart';
import 'icons.dart';
import 'sheets.dart' show sheetCloses;
import 'theme.dart';
import 'thumb.dart';

/// Text in a [TextStyles] style, in [color] or the palette's fg; [fixed]
/// keeps it at its 100% size whatever the text scale, for big display digits.
class Txt extends StatelessWidget {
  const Txt(
    this.text,
    this.style, {
    super.key,
    this.color,
    this.maxLines,
    this.align,
    this.fixed = false,
  });

  final String text;
  final TextStyle style;
  final Color? color;
  final int? maxLines;
  final TextAlign? align;
  final bool fixed;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: style.copyWith(color: color ?? RepsilonTheme.of(context).fg),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    textAlign: align,
    textScaler: fixed ? TextScaler.noScaling : null,
    textHeightBehavior: TextStyles.trim,
  );
}

const _stadium = StadiumBorder();
const _circle = CircleBorder();
const _rounded = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(Radii.md)),
);
const _card = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(Radii.xl)),
);

/// What a [Pressable] is to a screen reader.
enum PressRole { button, toggle, tab, menuItem, plain }

/// The one press surface (DESIGN rule 6, no ripple): gives to [scale] within
/// 80 ms and steps its fill, eases back over 200 ms, shows a 2 dp accent ring
/// on keyboard focus, and fades to 40% when disabled. Its hit and
/// screen-reader area is at least [hit] square, centered on what it paints.
/// [writes] drops a second tap within [Motion.once], for controls that write
/// to the log; [repeat] fires again every [Motion.repeatEvery] once held,
/// and every [Motion.repeatFast] after [Motion.repeatFaster] repeats.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.shape = _rounded,
    this.fill = Shades.clear,
    this.pressedFill,
    this.border,
    this.enabled = true,
    this.onLongPress,
    this.label,
    this.repeat = false,
    this.writes = false,
    this.role = PressRole.button,
    this.toggled,
    this.selected,
    this.scale = Motion.pressScale,
    this.hit = Sizes.tapTarget,
    this.actions,
  });

  final VoidCallback onTap;
  final Widget child;
  final OutlinedBorder shape;
  final Color fill;
  final Color? pressedFill;
  final Color? border;
  final bool enabled;
  final VoidCallback? onLongPress;
  final String? label;
  final bool repeat;
  final bool writes;
  final PressRole role;
  final bool? toggled;
  final bool? selected;
  final double scale;
  final double hit;

  /// More actions a screen reader offers, by their spoken names.
  final Map<CustomSemanticsAction, VoidCallback>? actions;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(vsync: this, value: 0);
  bool _down = false;
  bool _focused = false;
  Timer? _repeat;
  final _since = Stopwatch();

  void _setDown(bool down) {
    if (_down == down || !mounted) return;
    setState(() => _down = down);
    final d = Motion.of(context, down ? Motion.pressIn : Motion.pressOut);
    _press.animateTo(down ? 1 : 0, duration: d, curve: Motion.standard);
  }

  void _tap() {
    if (!widget.enabled) return;
    if (widget.writes) {
      if (_since.isRunning && _since.elapsed < Motion.once) return;
      _since
        ..reset()
        ..start();
    }
    widget.onTap();
  }

  void _tapDown(Object _) => _setDown(true);
  void _tapUp(Object _) => _setDown(false);
  void _tapCancel() {
    if (!(_repeat?.isActive ?? false)) _setDown(false);
  }

  void _longStart(Object _) {
    if (widget.repeat) {
      _tap();
      _hold(1);
    } else {
      widget.onLongPress?.call();
    }
  }

  void _hold(int n) => _repeat = Timer(
    n < Motion.repeatFaster ? Motion.repeatEvery : Motion.repeatFast,
    () {
      _tap();
      _hold(n + 1);
    },
  );

  void _longEnd(Object _) {
    _repeat?.cancel();
    _setDown(false);
  }

  @override
  void didUpdateWidget(Pressable old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && old.enabled) {
      _repeat?.cancel();
      _down = false;
      _press.value = 0;
    }
  }

  @override
  void dispose() {
    _repeat?.cancel();
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = _down
        ? over(widget.pressedFill ?? p.fillPressed, widget.fill)
        : widget.fill;
    final ring = _focused ? p.accent : widget.border;
    final shape = ring == null
        ? widget.shape
        : widget.shape.copyWith(
            side: BorderSide(color: ring, width: Sizes.focusRing),
          );
    final long = widget.repeat || widget.onLongPress != null;
    final painted = AnimatedBuilder(
      animation: _press,
      builder: (context, child) => Transform.scale(
        scale: 1 - (1 - widget.scale) * _press.value,
        child: child,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: shape),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: widget.shape),
          child: widget.child,
        ),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: widget.role == PressRole.button,
        role: switch (widget.role) {
          PressRole.tab => SemanticsRole.tab,
          PressRole.menuItem => SemanticsRole.menuItem,
          _ => null,
        },
        toggled: widget.toggled,
        selected: widget.selected,
        enabled: widget.enabled,
        label: widget.label,
        onTap: widget.enabled ? _tap : null,
        customSemanticsActions: widget.enabled ? widget.actions : null,
        child: FocusableActionDetector(
          enabled: widget.enabled,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _tap();
                return null;
              },
            ),
          },
          child: Opacity(
            opacity: widget.enabled ? 1 : Motion.disabledOpacity,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              gestures: {
                if (widget.enabled)
                  TapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TapGestureRecognizer
                      >(TapGestureRecognizer.new, (r) {
                        r
                          ..onTapDown = _tapDown
                          ..onTapUp = _tapUp
                          ..onTapCancel = _tapCancel
                          ..onTap = _tap;
                      }),
                if (widget.enabled && long)
                  LongPressGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        LongPressGestureRecognizer
                      >(
                        () => LongPressGestureRecognizer(
                          duration: Motion.longPress,
                        ),
                        (r) {
                          r
                            ..onLongPressDown = _tapDown
                            ..onLongPressStart = _longStart
                            ..onLongPressEnd = _longEnd
                            ..onLongPressCancel = _tapCancel;
                        },
                      ),
              },
              child: _MinHit(widget.hit, child: painted),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays [child] out as its parent asks, then grows itself to at least
/// [hit] square with [child] centered, so a small control keeps its look and
/// still takes a whole finger.
class _MinHit extends SingleChildRenderObjectWidget {
  const _MinHit(this.hit, {required super.child});
  final double hit;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMinHit(hit);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMinHit).hit = hit;
}

class _RenderMinHit extends RenderShiftedBox {
  _RenderMinHit(this._hit) : super(null);
  double _hit;
  set hit(double v) {
    if (v == _hit) return;
    _hit = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!..layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(math.max(c.size.width, _hit), math.max(c.size.height, _hit)),
    );
    (c.parentData! as BoxParentData).offset = Alignment.center.alongOffset(
      size - c.size as Offset,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(child!.getMinIntrinsicWidth(height), _hit);
  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(child!.getMaxIntrinsicWidth(height), _hit);
  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(child!.getMinIntrinsicHeight(width), _hit);
  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(child!.getMaxIntrinsicHeight(width), _hit);
}

/// A 52 dp pill: [primary] on the accent, [destructive] on red, [danger] a
/// red label on a neutral pill, otherwise the card's fill ([onSurface] for
/// one on a sheet or card). Its label takes up to two lines.
class PillButton extends StatelessWidget {
  const PillButton(
    this.text,
    this.onTap, {
    super.key,
    this.primary = false,
    this.enabled = true,
    this.glyph,
    this.onSurface = false,
    this.destructive = false,
    this.danger = false,
    this.writes = false,
  });

  final String text;
  final VoidCallback onTap;
  final bool primary;
  final bool enabled;
  final Glyph? glyph;
  final bool onSurface;
  final bool destructive;
  final bool danger;
  final bool writes;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final primary = this.primary && enabled;
    final onSheet = RepsilonTheme.onSheetOf(context);
    final fill = destructive
        ? p.red
        : primary
        ? p.accent
        : onSurface || (!enabled && onSheet)
        ? p.fill
        : p.elevated;
    final fg = destructive
        ? p.onRed
        : primary
        ? p.onAccent
        : danger
        ? p.red
        : p.fg;
    return Pressable(
      onTap: onTap,
      shape: _stadium,
      fill: fill,
      pressedFill: primary || destructive ? Shades.pressedTint : p.fillPressed,
      enabled: enabled,
      writes: writes,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (glyph case final g?) ...[
                GlyphIcon(g, color: fg, size: Sizes.smallGlyph),
                const SizedBox(width: Space.sm),
              ],
              Flexible(
                child: Txt(
                  text,
                  TextStyles.headline,
                  color: fg,
                  maxLines: 2,
                  align: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A 44 dp pill for in-place actions (Skip rest, Swap); [primary] fills it.
class SmallPill extends StatelessWidget {
  /// The width a pill reading [text] takes, at the text size the reader
  /// chose.
  static double widthOf(BuildContext context, String text) => math.max(
    textWidth(context, text, TextStyles.weighted(TextStyles.subhead, 600)) +
        2 * Space.lg,
    Sizes.tapTarget,
  );

  const SmallPill(
    this.text,
    this.onTap, {
    super.key,
    this.primary = false,
    this.label,
    this.writes = false,
  });

  final String text;
  final VoidCallback onTap;
  final bool primary;
  final String? label;
  final bool writes;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      shape: _stadium,
      fill: primary ? p.accent : p.fill,
      pressedFill: primary ? Shades.pressedTint : p.fillPressed,
      label: label,
      writes: writes,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.smallPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: Center(
            widthFactor: 1,
            child: Txt(
              text,
              TextStyles.weighted(TextStyles.subhead, 600),
              color: primary ? p.onAccent : p.fg,
              maxLines: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// A round 44 dp icon button, always with a spoken [label].
class IconButton extends StatelessWidget {
  const IconButton(
    this.glyph,
    this.label,
    this.onTap, {
    super.key,
    this.tint,
    this.hit = Sizes.tapTarget,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;
  final Color? tint;
  final double hit;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    shape: _circle,
    label: label,
    scale: Motion.smallPressScale,
    hit: hit,
    child: SizedBox.square(
      dimension: Sizes.iconButton,
      child: Center(
        child: GlyphIcon(
          glyph,
          color: tint ?? RepsilonTheme.of(context).fg,
          size: Sizes.buttonGlyph,
        ),
      ),
    ),
  );
}

/// A small round step button, for the minus and plus beside a value.
class MiniStep extends StatelessWidget {
  const MiniStep(
    this.glyph,
    this.label,
    this.onTap, {
    super.key,
    this.enabled = true,
    this.repeat = false,
  });

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final bool repeat;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      shape: _circle,
      fill: p.fill,
      enabled: enabled,
      repeat: repeat,
      label: label,
      scale: Motion.smallPressScale,
      child: SizedBox.square(
        dimension: Sizes.tapTarget,
        child: Center(
          child: GlyphIcon(glyph, color: p.fg, size: Sizes.smallGlyph),
        ),
      ),
    );
  }
}

/// A big value between 64 dp minus and plus buttons; [label] names what they
/// change ("Decrease squat weight"). The digits keep one size at any text
/// scale. A button dims and stops at its limit ([canMinus], [canPlus]).
class Stepper extends StatelessWidget {
  const Stepper(
    this.value,
    this.onMinus,
    this.onPlus, {
    super.key,
    this.unit,
    this.repeat = false,
    this.label,
    this.canMinus = true,
    this.canPlus = true,
  });

  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final String? unit;
  final bool repeat;
  final String? label;
  final bool canMinus;
  final bool canPlus;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    Widget step(Glyph g, String verb, VoidCallback f, bool enabled) {
      final spoken = [verb, ?label].join(' ');
      return Pressable(
        onTap: f,
        shape: _circle,
        fill: p.fill,
        label: spoken,
        repeat: repeat,
        enabled: enabled,
        child: SizedBox.square(
          dimension: Sizes.stepperButton,
          child: Center(
            child: GlyphIcon(g, color: p.fg, size: Sizes.stepperGlyph),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        step(Glyph.minus, 'Decrease', onMinus, canMinus),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Txt(value, TextStyles.display, fixed: true, maxLines: 1),
                if (unit case final u?)
                  Txt(' $u', TextStyles.title3, color: p.fg2, maxLines: 1),
              ],
            ),
          ),
        ),
        step(Glyph.plus, 'Increase', onPlus, canPlus),
      ],
    );
  }
}

/// An on/off switch, 51 by 31 dp: the accent track when on, the white knob
/// sliding across in 200 ms.
class Toggle extends StatelessWidget {
  const Toggle(this.on, this.label, this.onChange, {super.key});

  final bool on;
  final String label;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: () => onChange(!on),
      shape: _stadium,
      fill: on ? p.accent : p.fillPressed,
      label: label,
      role: PressRole.toggle,
      toggled: on,
      child: SizedBox.fromSize(
        size: Sizes.toggle,
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: Motion.of(context, Motion.toggle),
              curve: Motion.standard,
              left: on
                  ? Sizes.toggle.width - Sizes.knob - Sizes.knobInset
                  : Sizes.knobInset,
              top: Sizes.knobInset,
              width: Sizes.knob,
              height: Sizes.knob,
              child: const DecoratedBox(
                decoration: ShapeDecoration(
                  color: Shades.white,
                  shape: _circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 28 dp white slider knob; where white cannot clear 3:1, an fg3 ring.
class SliderThumb extends StatelessWidget {
  const SliderThumb({super.key});

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return PhysicalShape(
      clipper: const ShapeBorderClipper(shape: _circle),
      elevation: Elevation.knob,
      color: Shades.white,
      shadowColor: Shades.black,
      child: SizedBox.square(
        dimension: Sizes.sliderKnob,
        child: p.thumbRinged
            ? DecoratedBox(
                decoration: ShapeDecoration(
                  shape: CircleBorder(side: BorderSide(color: p.fg3)),
                ),
              )
            : null,
      ),
    );
  }
}

/// DESIGN rule 8: a filter chip is solid with a small radius, the accent when
/// [selected]; never a pill, never glass. A chip that opens a list ends in
/// [glyph]. A label too wide for the row wraps to two lines.
class FilterChip extends StatelessWidget {
  const FilterChip(
    this.text,
    this.selected,
    this.onTap, {
    super.key,
    this.glyph,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Glyph? glyph;

  /// The width a chip reading [text], with no glyph, takes, at the text
  /// size the reader chose.
  static double widthOf(BuildContext context, String text) => math.max(
    textWidth(context, text, TextStyles.subhead) + 2 * Space.sm,
    Sizes.tapTarget,
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fg = selected ? p.onAccent : p.fg;
    return Pressable(
      onTap: onTap,
      fill: selected ? p.accent : p.fill,
      pressedFill: selected ? Shades.pressedTint : p.fillPressed,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Sizes.chipPadding,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            Flexible(
              child: Txt(text, TextStyles.subhead, color: fg, maxLines: 2),
            ),
            if (glyph case final g?)
              GlyphIcon(g, color: fg, size: Sizes.chevron),
          ],
        ),
      ),
    );
  }
}

/// One [FilterChip] for each of [texts], the one at [selected] chosen, in
/// as few rows as fit without leaving one chip alone on the last row under
/// fuller ones; where no such rows fit, one chip a row.
class ChipRows extends StatelessWidget {
  const ChipRows(this.texts, this.selected, this.onPick, {super.key});

  final List<String> texts;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = texts.length;
      final widths = [for (final t in texts) FilterChip.widthOf(context, t)];
      bool fits(int per) =>
          [for (var i = 0; i < n; i += per) widths.skip(i).take(per)].every(
            (row) =>
                row.fold(-Space.sm, (a, w) => a + w + Space.sm) <= box.maxWidth,
          );
      final per = [
        for (var per = n; per > 1; per--)
          if (n % per != 1 && fits(per)) per,
        1,
      ].first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: [
          for (var i = 0; i < n; i += per)
            Row(
              spacing: Space.sm,
              children: [
                for (var j = i; j < math.min(i + per, n); j++)
                  FilterChip(texts[j], j == selected, () => onPick(j)),
              ],
            ),
        ],
      );
    },
  );
}

/// DESIGN rule 12: a dropdown. A [FilterChip] reading [text] with a chevron
/// opens a menu of [options] dropped from the chip itself, below it or above
/// where there is no room below, the [selected] one checked. A pick or a tap
/// outside closes it. The menu is solid like the Track menu: the elevated
/// surface, [Radii.lg] corners and a callout shadow. A screen reader hears
/// the chip as "[label]: OPTION", collapsed or expanded, and the list as a
/// menu named [label] of menu items.
class Dropdown<T> extends StatefulWidget {
  const Dropdown({
    super.key,
    required this.label,
    required this.text,
    required this.options,
    required this.selected,
    required this.onPick,
    this.active = false,
  });

  final String label;
  final String text;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onPick;

  /// The chip in the accent, for a choice away from the default.
  final bool active;

  @override
  State<Dropdown<T>> createState() => _DropdownState<T>();
}

class _DropdownState<T> extends State<Dropdown<T>> {
  final _menu = OverlayPortalController();

  void _open() => setState(_menu.show);

  void _close() {
    if (_menu.isShowing) setState(_menu.hide);
  }

  void _pick(T value) {
    _close();
    widget.onPick(value);
  }

  Rect _anchor(BuildContext overlay) {
    final chip = context.findRenderObject()! as RenderBox;
    final over = overlay.findRenderObject()! as RenderBox;
    return chip.localToGlobal(Offset.zero, ancestor: over) & chip.size;
  }

  @override
  Widget build(BuildContext context) {
    final Dropdown(:label, :options, :selected) = widget;
    final current = [
      for (final (v, l) in options)
        if (v == selected) l,
    ].firstOrNull;
    return OverlayPortal(
      controller: _menu,
      overlayChildBuilder: (overlay) => _DropMenu(
        anchor: _anchor(Overlay.of(context).context),
        label: label,
        options: options,
        selected: selected,
        onPick: _pick,
        onClose: _close,
      ),
      child: Semantics(
        label: current == null ? label : '$label: $current',
        button: true,
        expanded: _menu.isShowing,
        excludeSemantics: true,
        onTap: _open,
        child: FilterChip(
          widget.text,
          widget.active,
          _open,
          glyph: Glyph.chevronDown,
        ),
      ),
    );
  }
}

class _DropMenu<T> extends StatelessWidget {
  const _DropMenu({
    required this.anchor,
    required this.label,
    required this.options,
    required this.selected,
    required this.onPick,
    required this.onClose,
  });

  final Rect anchor;
  final String label;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
    );
    final menu = Semantics(
      role: SemanticsRole.menu,
      label: label,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      child: PhysicalShape(
        clipper: const ShapeBorderClipper(shape: shape),
        elevation: Elevation.callout,
        color: p.elevated,
        shadowColor: Shades.black,
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (value, text)) in options.indexed) ...[
                if (i > 0) const Hairline(start: Space.lg),
                Pressable(
                  onTap: () => onPick(value),
                  shape: const RoundedRectangleBorder(),
                  scale: 1,
                  pressedFill: p.fillPressed,
                  role: PressRole.menuItem,
                  selected: value == selected,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Sizes.tapTarget,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.lg,
                        vertical: Space.sm,
                      ),
                      child: Row(
                        spacing: Space.lg,
                        children: [
                          Expanded(child: Txt(text, TextStyles.body)),
                          SizedBox.square(
                            dimension: Sizes.icon,
                            child: value == selected
                                ? GlyphIcon(Glyph.check, color: p.accent)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: onClose,
          ),
        ),
        CustomSingleChildLayout(
          delegate: _DropPlace(anchor, MediaQuery.paddingOf(context)),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Motion.of(context, Motion.fadeIn),
            builder: (context, t, child) => Opacity(opacity: t, child: child),
            child: menu,
          ),
        ),
      ],
    );
  }
}

/// Where a dropdown's menu goes: [Space.xs] under [anchor], or over it when
/// it would not fit below; its edge on the anchor's nearer side, kept
/// [Space.lg] inside the screen.
class _DropPlace extends SingleChildLayoutDelegate {
  _DropPlace(this.anchor, this.pad);

  final Rect anchor;
  final EdgeInsets pad;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    minWidth: math.min(math.max(anchor.width, 180), c.maxWidth - 2 * Space.lg),
    maxWidth: c.maxWidth - 2 * Space.lg,
    maxHeight: c.maxHeight - pad.vertical - 2 * Space.lg,
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = anchor.bottom + Space.xs;
    final fits = below + child.height <= size.height - pad.bottom - Space.lg;
    final y = fits
        ? below
        : math.max(anchor.top - Space.xs - child.height, pad.top + Space.lg);
    final x = anchor.center.dx > size.width / 2
        ? anchor.right - child.width
        : anchor.left;
    return Offset(
      x.clamp(
        Space.lg,
        math.max(Space.lg, size.width - Space.lg - child.width),
      ),
      y,
    );
  }

  @override
  bool shouldRelayout(_DropPlace old) => old.anchor != anchor || old.pad != pad;
}

class Hairline extends StatelessWidget {
  const Hairline({super.key, this.start = 0, this.end = 0});

  final double start;
  final double end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: start, end: end),
    child: SizedBox(
      height: Sizes.hairline,
      width: double.infinity,
      child: ColoredBox(color: RepsilonTheme.of(context).separator),
    ),
  );
}

Color _groupFill(BuildContext context) {
  final p = RepsilonTheme.of(context);
  return RepsilonTheme.onSheetOf(context)
      ? over(p.fill, p.elevated)
      : p.elevated;
}

/// Grouped rows on a rounded card; on a sheet, one step above the sheet.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.lg),
    child: ColoredBox(
      color: _groupFill(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Row [index] of [count] in a [Group] split across lazy-list items: the
/// first and last keep its rounded corners.
class GroupSlice extends StatelessWidget {
  const GroupSlice(this.index, this.count, {super.key, required this.child});

  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = Radius.circular(index == 0 ? Radii.lg : 0);
    final bottom = Radius.circular(index == count - 1 ? Radii.lg : 0);
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: top, bottom: bottom),
      child: ColoredBox(color: _groupFill(context), child: child),
    );
  }
}

class GroupHeader extends StatelessWidget {
  const GroupHeader(this.text, {super.key, this.inset = Space.lg});

  final String text;
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(
      start: inset,
      top: Space.xxl,
      bottom: Space.sm,
    ),
    child: Txt(text, TextStyles.footnote, color: RepsilonTheme.of(context).fg2),
  );
}

class GroupFooter extends StatelessWidget {
  const GroupFooter(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
    child: Txt(
      text,
      TextStyles.footnote,
      color: color ?? RepsilonTheme.of(context).fg2,
    ),
  );
}

/// A row inside a [Group], at least 52 dp tall; rows below the first get a
/// hairline under the text column. With [onTap] it is a button. A [glyph]
/// leads it in the accent, and the text column starts after it.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.first,
    required this.children,
    this.onTap,
    this.glyph,
    this.inset,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.sm,
    ),
  });

  final bool first;
  final List<Widget> children;
  final VoidCallback? onTap;
  final Glyph? glyph;
  final double? inset;
  final EdgeInsetsGeometry padding;

  /// Where the text column starts in a row led by a glyph.
  static const glyphInset = Space.lg + Sizes.icon + Space.sm;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (glyph case final g?) ...[
              GlyphIcon(g, color: RepsilonTheme.of(context).accent),
              const SizedBox(width: Space.sm),
            ],
            ...children,
          ],
        ),
      ),
    );
    final start = inset ?? (glyph == null ? Space.lg : glyphInset);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Hairline(start: start, end: Space.lg),
        if (onTap case final tap?)
          Pressable(
            onTap: tap,
            shape: const RoundedRectangleBorder(),
            scale: 1,
            child: row,
          )
        else
          row,
      ],
    );
  }
}

/// A picture that opens a page, on a card: [picture] rounded 8 dp inside
/// it over a short [label] and its [detail]. A screen reader hears [said],
/// or the label and detail, and offers [onLongPress] as [longPressLabel]. A
/// tile that is one of a choice has [selected]: when true it is ringed and
/// tinted in the accent, checked, and its picture springs forward. A
/// [beside] tile shows its picture as a square beside the text while the
/// label fits there on one line and no word of the detail breaks.
class VisualTile extends StatelessWidget {
  const VisualTile({
    super.key,
    required this.label,
    required this.picture,
    required this.onTap,
    this.detail,
    this.said,
    this.onLongPress,
    this.longPressLabel,
    this.selected,
    this.beside = false,
  });

  final String label;
  final Widget picture;
  final VoidCallback onTap;
  final String? detail;
  final String? said;
  final VoidCallback? onLongPress;
  final String? longPressLabel;
  final bool? selected;
  final bool beside;

  static const pictureHeight = 96.0;
  static const besideSide = 112.0;

  bool _fitsBeside(BuildContext context, double width) {
    final room = width - Space.sm * 4 - besideSide - Space.md;
    return textWidth(context, label, TextStyles.headline) <= room &&
        (detail == null ||
            widestWord(context, detail!, TextStyles.footnote) <= room);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final on = selected == true;
    final spring = Motion.of(context, Motion.highlightSettle);
    final text = ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(label, TextStyles.headline),
          if (detail case final d?) Txt(d, TextStyles.footnote, color: p.fg2),
        ],
      ),
    );
    Widget shown(double? side) => Stack(
      fit: StackFit.passthrough,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: SizedBox(
            width: side,
            height: side ?? pictureHeight,
            child: AnimatedScale(
              scale: on ? Motion.swellScale : 1,
              duration: spring,
              curve: Motion.highlightCurve,
              child: ExcludeSemantics(child: picture),
            ),
          ),
        ),
        if (selected != null)
          PositionedDirectional(
            top: Space.xs,
            end: Space.xs,
            child: AnimatedScale(
              scale: on ? 1 : 0,
              duration: spring,
              curve: Motion.highlightCurve,
              child: Container(
                width: Sizes.buttonGlyph,
                height: Sizes.buttonGlyph,
                decoration: ShapeDecoration(
                  color: p.accent,
                  shape: const CircleBorder(),
                ),
                child: GlyphIcon(
                  Glyph.check,
                  color: p.onAccent,
                  size: Sizes.chevron,
                ),
              ),
            ),
          ),
      ],
    );
    final under = Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shown(null),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.sm,
              Space.sm,
              Space.sm,
              Space.xs,
            ),
            child: text,
          ),
        ],
      ),
    );
    return Pressable(
      onTap: () {
        if (selected == false) Haptics.selectionClick();
        onTap();
      },
      onLongPress: onLongPress,
      fill: on ? over(p.stepPill, _groupFill(context)) : _groupFill(context),
      border: on ? p.accent : null,
      selected: selected,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
      ),
      label: said ?? [label, ?detail].join('\n'),
      actions: {
        if ((onLongPress, longPressLabel) case (final f?, final l?))
          CustomSemanticsAction(label: l): f,
      },
      child: !beside
          ? under
          : LayoutBuilder(
              builder: (context, c) => !_fitsBeside(context, c.maxWidth)
                  ? under
                  : Padding(
                      padding: const EdgeInsets.all(Space.sm),
                      child: Row(
                        children: [
                          shown(besideSide),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: Space.sm,
                              ),
                              child: text,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
    );
  }
}

/// [tiles] side by side, as tall as the tallest, while no word of a label
/// breaks; else one under another in the same order.
class TileRow extends StatelessWidget {
  const TileRow(this.tiles, {super.key});

  final List<VisualTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final room =
          (c.maxWidth - Space.md * (tiles.length - 1)) / tiles.length -
          Space.sm * 4;
      final beside = tiles.every(
        (t) => widestWord(context, t.label, TextStyles.headline) <= room,
      );
      return beside
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.md,
                children: [for (final t in tiles) Expanded(child: t)],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: tiles,
            );
    },
  );
}

/// [lead] with [trail] at the end beside it when [lead] fits whole on that
/// line, else [trail] on a line of its own under [lead], at the end.
class BesideOrUnder extends StatelessWidget {
  const BesideOrUnder({super.key, required this.lead, required this.trail});

  final Widget lead;
  final Widget trail;

  @override
  Widget build(BuildContext context) => TwoUp(
    fit: TwoUpFit.besideOrUnder,
    gap: Space.xs,
    children: [lead, trail],
  );
}

/// How a [TwoUp] lays out its two children.
enum TwoUpFit { besideOrUnder, halvesOrStacked }

/// Two children side by side while they fit, else stacked: [TwoUpFit.besideOrUnder]
/// for a label and its value, [TwoUpFit.halvesOrStacked] for two equal pills
/// (the second, the primary, goes on top when stacked).
class TwoUp extends MultiChildRenderObjectWidget {
  const TwoUp({
    super.key,
    required this.fit,
    required this.gap,
    required super.children,
  });

  final TwoUpFit fit;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTwoUp(fit, gap);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTwoUp)
        ..fit = fit
        ..gap = gap;
}

class _TwoUpData extends ContainerBoxParentData<RenderBox> {}

class _RenderTwoUp extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TwoUpData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TwoUpData> {
  _RenderTwoUp(this._fit, this._gap);

  TwoUpFit _fit;
  set fit(TwoUpFit v) {
    if (v == _fit) return;
    _fit = v;
    markNeedsLayout();
  }

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TwoUpData) child.parentData = _TwoUpData();
  }

  void _at(RenderBox c, double x, double y) =>
      (c.parentData! as _TwoUpData).offset = Offset(x, y);

  @override
  void performLayout() {
    final w = constraints.maxWidth;
    final a = firstChild!;
    final b = childAfter(a)!;
    if (_fit == TwoUpFit.halvesOrStacked) {
      final half = (w - _gap) / 2;
      if (a.getMaxIntrinsicWidth(double.infinity) <= half &&
          b.getMaxIntrinsicWidth(double.infinity) <= half) {
        a.layout(BoxConstraints.tightFor(width: half), parentUsesSize: true);
        b.layout(
          BoxConstraints.tightFor(width: w - _gap - half),
          parentUsesSize: true,
        );
        _at(a, 0, 0);
        _at(b, half + _gap, 0);
        size = constraints.constrain(
          Size(w, math.max(a.size.height, b.size.height)),
        );
      } else {
        b.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        a.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        _at(b, 0, 0);
        _at(a, 0, b.size.height + _gap);
        size = constraints.constrain(
          Size(w, b.size.height + _gap + a.size.height),
        );
      }
      return;
    }
    b.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
    if (a.getMaxIntrinsicWidth(double.infinity) + b.size.width <= w) {
      a.layout(
        BoxConstraints(maxWidth: w - b.size.width),
        parentUsesSize: true,
      );
      final h = [
        a.size.height,
        b.size.height,
        constraints.minHeight,
      ].reduce(math.max);
      _at(a, 0, (h - a.size.height) / 2);
      _at(b, w - b.size.width, (h - b.size.height) / 2);
      size = constraints.constrain(Size(w, h));
    } else {
      a.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
      final under = a.size.height + (b.size.height == 0 ? 0 : _gap);
      _at(a, 0, 0);
      _at(b, w - b.size.width, under);
      size = constraints.constrain(
        Size(w, math.max(under + b.size.height, constraints.minHeight)),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// [child] opening and closing in place, the rows below moving with it:
/// 260 ms to open, 180 ms to close with its fade done in 120 ms.
class Disclosed extends StatefulWidget {
  const Disclosed({super.key, required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  State<Disclosed> createState() => _DisclosedState();
}

class _DisclosedState extends State<Disclosed>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Motion.discloseIn,
    reverseDuration: Motion.discloseOut,
    value: widget.open ? 1 : 0,
  );

  @override
  void didUpdateWidget(Disclosed old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    if (!Motion.on(context)) {
      _c.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: CurvedAnimation(
      parent: _c,
      curve: Motion.easeOutQuart,
      reverseCurve: Motion.easeOutQuart.flipped,
    ),
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: CurvedAnimation(
        parent: _c,
        curve: Motion.standard,
        reverseCurve: Interval(
          1 -
              Motion.discloseFadeOut.inMicroseconds /
                  Motion.discloseOut.inMicroseconds,
          1,
          curve: Motion.standard.flipped,
        ),
      ),
      child: widget.child,
    ),
  );
}

/// A Show more row in a [Group], its chevron turning down while [open].
class ShowMoreRow extends StatelessWidget {
  const ShowMoreRow(this.open, this.onTap, {super.key, this.lead = 0});

  final bool open;
  final VoidCallback onTap;
  final double lead;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: false,
      onTap: onTap,
      inset: Space.lg + lead,
      children: [
        SizedBox(width: lead),
        Expanded(
          child: Txt(
            open ? 'Show less' : 'Show more',
            TextStyles.body,
            color: p.accent,
          ),
        ),
        AnimatedRotation(
          turns: open ? 0.25 : 0,
          duration: Motion.of(context, Motion.chevron),
          curve: Motion.easeOutQuart,
          child: GlyphIcon(Glyph.chevronRight, color: p.accent),
        ),
      ],
    );
  }
}

/// DESIGN rule 4: two controls swapping in one place fade, the new one in
/// over 120 ms and the old one out over 80 ms. Give each its own key.
class SwapFade extends StatelessWidget {
  const SwapFade({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, Motion.fadeIn),
    reverseDuration: Motion.of(context, Motion.fadeOut),
    switchInCurve: Motion.standard,
    switchOutCurve: Motion.standard.flipped,
    child: child,
  );
}

/// One view swapping for another in place, with a blur: the new one fades
/// in and sharpens over [Motion.blurIn], and the old one fades out over
/// [Motion.blurOut] while it blurs at the new one's pace.
class BlurSwap extends StatelessWidget {
  const BlurSwap({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, Motion.blurIn),
    reverseDuration: Motion.of(context, Motion.blurOut),
    transitionBuilder: (child, a) => AnimatedBuilder(
      animation: a,
      child: child,
      builder: (context, child) {
        final out = a.status == AnimationStatus.reverse;
        final t = Motion.standard.transform(out ? 1 - a.value : a.value);
        final blur = out
            ? Motion.standard.transform(
                (1 - a.value) *
                    Motion.blurOut.inMicroseconds /
                    Motion.blurIn.inMicroseconds,
              )
            : 1 - t;
        final sigma = Motion.blurRadius * blur * 0.57735 + 0.5;
        return ImageFiltered(
          enabled: blur > 0,
          imageFilter: ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.decal,
          ),
          child: Opacity(opacity: out ? 1 - t : t, child: child),
        );
      },
    ),
    child: child,
  );
}

/// An empty list's message: "No X yet" in headline, a [body] line under it
/// only where that shows a value, and an optional [action] under them.
class EmptyState extends StatelessWidget {
  const EmptyState(this.title, {super.key, this.body, this.action});

  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt(title, TextStyles.headline),
      if (body case final b?)
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Txt(
            b,
            TextStyles.subhead,
            color: RepsilonTheme.of(context).fg2,
          ),
        ),
      if (action case final a?) ...[const SizedBox(height: Space.lg), a],
    ],
  );
}

/// [base] at the largest size at which every one of [labels], set in 600 as a
/// selected one is, fits [width]; never below its size at 100% text.
TextStyle fitLabels(
  BuildContext context,
  List<String> labels,
  TextStyle base,
  double width,
) {
  final scaler = MediaQuery.textScalerOf(context);
  final bold = TextStyles.weighted(base, 600);
  final widest = labels
      .map(
        (l) => (TextPainter(
          text: TextSpan(text: l, style: bold),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout()).width,
      )
      .reduce(math.max);
  if (widest <= width) return base;
  final size = base.fontSize!;
  final floor = size / scaler.scale(size);
  return base.copyWith(fontSize: size * math.max(width / widest * 0.98, floor));
}

/// A segmented control: one neutral thumb with a 3:1 ring slides under the
/// labels, which shrink together to fit, and follows a swipe of [pager]'s
/// pages. A screen reader hears [said], or the [options].
/// Each of [glyphs] leads its label, or stands alone where a label would not
/// fit beside it.
class Segmented extends StatelessWidget {
  const Segmented(
    this.options,
    this.selected,
    this.onSelect, {
    super.key,
    this.pager,
    this.said,
    this.glyphs,
  });

  final List<String> options;
  final int selected;
  final ValueChanged<int> onSelect;
  final PageController? pager;
  final List<String>? said;
  final List<Glyph>? glyphs;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cell =
            (box.maxWidth - Space.xs * 2) / options.length - Space.md * 2;
        final room = glyphs == null ? cell : cell - Sizes.smallGlyph - Space.xs;
        final edge = cell + (Space.md - Space.xs) * 2;
        final one = fitLabels(context, options, TextStyles.subhead, room);
        final lines = glyphs == null
            ? [
                for (final o in options)
                  textWidth(context, o, TextStyles.weighted(one, 600)) <= edge
                      ? o
                      : twoLines(context, o, TextStyles.weighted(one, 600)),
              ]
            : options;
        final label = lines.any((l) => l.contains('\n'))
            ? fitLabels(
                context,
                [for (final l in lines) ...l.split('\n')],
                TextStyles.subhead,
                room,
              )
            : one;
        final worded = options.every(
          (o) => textWidth(context, o, TextStyles.weighted(label, 600)) <= room,
        );
        final wraps = lines.any((l) => l.contains('\n'));
        final tall = [
          for (final l in lines)
            textHeight(context, l, TextStyles.weighted(label, 600)),
        ].reduce(math.max);
        return ThumbRow(
          count: options.length,
          selected: selected,
          onSelect: onSelect,
          thumb: p.pill,
          ring: p.thumbRing,
          pager: pager,
          frame: DecoratedBox(
            decoration: ShapeDecoration(color: p.fill, shape: _stadium),
          ),
          cellHeight: wraps
              ? math.max(Sizes.segment, tall + Space.sm * 2)
              : Sizes.segment,
          labels: said ?? options,
          segment: (i, thumb) {
            final text = Txt(
              lines[i],
              thumb ? TextStyles.weighted(label, 600) : label,
              maxLines: wraps ? 2 : 1,
              align: TextAlign.center,
            );
            return switch (glyphs) {
              null => text,
              final g => Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.xs,
                children: [
                  GlyphIcon(g[i], color: p.fg, size: Sizes.smallGlyph),
                  if (worded) text,
                ],
              ),
            };
          },
        );
      },
    );
  }
}

/// The tabs in bar order.
enum Tab {
  home('Home', Glyph.house),
  progress('Progress', Glyph.chartLine),
  exercises('Exercises', Glyph.dumbbell),
  account('Account', Glyph.user);

  const Tab(this.label, this.glyph);
  final String label;
  final Glyph glyph;
}

/// A soft glow of the page's color under [child], so a label on the
/// see-through tab bar holds over brighter content passing under it.
class Halo extends StatelessWidget {
  const Halo({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Stack(
      children: [
        ExcludeSemantics(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: Glass.haloSigma,
              sigmaY: Glass.haloSigma,
              tileMode: TileMode.decal,
            ),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                withAlpha(p.bg, Glass.haloAlpha),
                BlendMode.srcIn,
              ),
              child: child,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// The floating tab bar's pane: a shadowed capsule of blurred page under
/// [Palette.bar], edged by a hairline (ADR 42).
class GlassBar extends StatelessWidget {
  const GlassBar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return PhysicalShape(
      clipper: const ShapeBorderClipper(shape: _stadium),
      clipBehavior: Clip.antiAlias,
      elevation: Elevation.bar,
      color: Shades.clear,
      shadowColor: Shades.black,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: Glass.barBlurSigma,
          sigmaY: Glass.barBlurSigma,
          tileMode: TileMode.clamp,
        ),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: p.bar,
            shape: StadiumBorder(
              side: BorderSide(
                color: p.separator,
                strokeAlign: BorderSide.strokeAlignInside,
              ),
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// The Track button's hold and the menu it opens: [onHold] runs once a
/// press has lasted [Motion.longPress], [onPointer] gets that finger's press,
/// moves and lift, [open] turns the plus into a close mark, and [TabFrame]
/// lays [layer] over the screen under the bar.
typedef TrackHold = ({
  VoidCallback onHold,
  ValueChanged<PointerEvent> onPointer,
  ValueNotifier<bool> open,
  GlobalKey page,
  Widget layer,
});

/// The app's floating tab bar: one destination per [Tab], the current one on
/// a neutral pill in fg, the rest in fg2, and the raised round Track button
/// in the middle. Labels shrink together to fit, never below 10 sp at 100%
/// text.
class TabBar extends StatelessWidget {
  const TabBar(
    this.selected,
    this.onSelect,
    this.onTrack, {
    super.key,
    this.hold,
  });

  final Tab selected;
  final ValueChanged<Tab> onSelect;
  final VoidCallback onTrack;
  final TrackHold? hold;

  static const _middle = 2;
  static const _cells = 5;

  Widget _trackButton(BuildContext context) {
    final p = RepsilonTheme.of(context);
    Widget opening(
      Widget Function(bool open, Duration d, Curve curve, Widget child) move,
      Widget child,
    ) => switch (hold) {
      final h? => ValueListenableBuilder(
        valueListenable: h.open,
        builder: (context, open, child) => move(
          open,
          Motion.of(context, open ? Motion.trackGrow : Motion.trackClose),
          open ? Motion.overshoot : Motion.standard,
          child!,
        ),
        child: child,
      ),
      null => child,
    };
    return Transform.translate(
      offset: const Offset(0, -Sizes.trackRise),
      child: opening(
        (open, d, curve, child) => AnimatedScale(
          scale: open ? Motion.trackScale : 1,
          duration: d,
          curve: curve,
          child: child,
        ),
        PhysicalShape(
          clipper: const ShapeBorderClipper(shape: _circle),
          elevation: Elevation.bar,
          color: p.accent,
          shadowColor: Shades.black,
          child: Pressable(
            onTap: onTrack,
            onLongPress: hold?.onHold,
            shape: _circle,
            fill: p.accent,
            pressedFill: Shades.pressedTint,
            label: 'Track',
            scale: Motion.smallPressScale,
            child: SizedBox.square(
              dimension: Sizes.trackButton,
              child: Center(
                child: opening(
                  (open, d, curve, child) => AnimatedRotation(
                    turns: open ? 1 / 8 : 0,
                    duration: d,
                    curve: curve,
                    child: child,
                  ),
                  GlyphIcon(Glyph.plus, color: p.onAccent, size: Sizes.tabIcon),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final window = MediaQuery.sizeOf(context).width;
    final room = (window - Space.lg * 2 - Space.xs * 2) / _cells - Space.xs * 2;
    final label = fitLabels(
      context,
      [for (final t in Tab.values) t.label],
      TextStyles.tabLabel,
      room,
    );
    Tab? tabAt(int i) =>
        i == _middle ? null : Tab.values[i < _middle ? i : i - 1];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        0,
        Space.lg,
        Space.xs + MediaQuery.paddingOf(context).bottom,
      ),
      child: SizedBox(
        height: Sizes.tabBar,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            ThumbRow(
              count: _cells,
              selected: selected.index < _middle
                  ? selected.index
                  : selected.index + 1,
              onSelect: (i) {
                if (tabAt(i) case final t?) onSelect(t);
              },
              onDown: true,
              thumb: p.pill,
              frame: const GlassBar(),
              cellHeight: Sizes.tabBar - Space.xs * 2,
              labels: [for (var i = 0; i < _cells; i++) tabAt(i)?.label ?? ''],
              segment: (i, thumb) {
                final t = tabAt(i);
                if (t == null) return const SizedBox.shrink();
                final c = thumb ? p.fg : p.fg2;
                return Halo(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: Sizes.tabGap,
                    children: [
                      GlyphIcon(t.glyph, color: c, size: Sizes.tabIcon),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: room),
                        child: Txt(
                          t.label,
                          thumb ? TextStyles.weighted(label, 600) : label,
                          color: c,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            Listener(
              onPointerDown: hold?.onPointer,
              onPointerMove: hold?.onPointer,
              onPointerUp: hold?.onPointer,
              onPointerCancel: hold?.onPointer,
              child: RepaintBoundary(child: _trackButton(context)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tab's screen running under the floating [TabBar], with a scroll edge
/// fading what passes under the bar; the bar steps aside while the keyboard
/// is up. Screens pad their bottom by [TabFrame.space]. A [Sheet] in the
/// screen rises over the bar (ADR 23), and the Track menu's [TrackHold.layer]
/// lies between the screen and the bar.
class TabFrame extends StatelessWidget {
  const TabFrame({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.onTrack,
    this.hold,
    required this.child,
  });

  final Tab tab;
  final ValueChanged<Tab> onSelect;
  final VoidCallback onTrack;
  final TrackHold? hold;
  final Widget child;

  static double space(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom > 0
      ? 0
      : Sizes.tabBar + Space.xs + MediaQuery.paddingOf(context).bottom;

  /// The frame's own media when [context] is inside a tab's screen, whose
  /// sheets rise over the bar; null elsewhere.
  static MediaQueryData? around(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InTab>()?.media;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final bar = MediaQuery.viewInsetsOf(context).bottom == 0;
    final nav = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            key: hold?.page,
            child: _InTab(media: MediaQuery.of(context), child: child),
          ),
        ),
        if (bar)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: Sizes.tabBar / 2 + Space.xs + nav,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [withAlpha(p.bg, 0), p.bg],
                    stops: [
                      0,
                      (Sizes.tabBar / 2) / (Sizes.tabBar / 2 + Space.xs + nav),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (hold case final h?) Positioned.fill(child: h.layer),
        if (bar)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: TabBar(tab, onSelect, onTrack, hold: hold),
          ),
      ],
    );
  }
}

class _InTab extends InheritedWidget {
  const _InTab({required this.media, required super.child});

  final MediaQueryData media;

  @override
  bool updateShouldNotify(_InTab old) => old.media != media;
}

/// Two pills pinned to a screen's bottom over a hairline, in equal halves,
/// or sharing the width by each label and its padding where a label would
/// wrap in its half and both fit; above 130% text, or where a word of a
/// label would break in its half, they stack, one a row, labels whole.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: Glass.scrollEdge, child: ScrollEdge.fade(p, up: true)),
        ColoredBox(
          color: p.bg,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              0,
              Space.lg,
              Space.lg + MediaQuery.paddingOf(context).bottom,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final share =
                    (box.maxWidth - Space.md * (children.length - 1)) /
                        children.length -
                    Space.xl * 2;
                double widthOf(Widget c) => c is PillButton
                    ? textWidth(context, c.text, TextStyles.headline) +
                          (c.glyph == null ? 0 : Sizes.smallGlyph + Space.sm)
                    : share;
                final wraps =
                    children.any((c) => widthOf(c) > share) &&
                    children.fold(0.0, (w, c) => w + widthOf(c)) <=
                        share * children.length;
                final stack =
                    MediaQuery.textScalerOf(context).scale(10) > 13 ||
                    children.whereType<PillButton>().any(
                      (b) =>
                          widestWord(context, b.text, TextStyles.headline) +
                              (b.glyph == null
                                  ? 0
                                  : Sizes.smallGlyph + Space.sm) >
                          share,
                    );
                return stack
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: Space.sm,
                        children: children,
                      )
                    : Row(
                        spacing: Space.md,
                        children: [
                          for (final c in children)
                            Expanded(
                              flex: wraps
                                  ? ((widthOf(c) + Space.xl * 2) * 10).round()
                                  : 1,
                              child: c,
                            ),
                        ],
                      );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Pinned top controls on the page color, fading out below them over
/// [Space.lg] outside their own height, so rows scrolling under them leave
/// no seam (ADR 43).
class ScrollEdge extends StatelessWidget {
  const ScrollEdge({super.key, required this.child});

  final Widget child;

  /// The page color fading to clear downward, or upward when [up].
  static Widget fade(Palette p, {bool up = false}) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: up ? Alignment.bottomCenter : Alignment.topCenter,
          end: up ? Alignment.topCenter : Alignment.bottomCenter,
          colors: [p.bg, withAlpha(p.bg, 0)],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ColoredBox(color: p.bg, child: child),
        Positioned(
          left: 0,
          right: 0,
          bottom: -Space.lg,
          height: Space.lg,
          child: fade(p),
        ),
      ],
    );
  }
}

/// The page color under the status bar, fading out below it as a pinned
/// control does ([ScrollEdge]), so rows scrolling up pass under the clock
/// with no edge (DESIGN rule 11); for a [Stack] over a page that scrolls
/// to the top of the screen.
class StatusEdge extends StatelessWidget {
  const StatusEdge({super.key});

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: 0,
    child: IgnorePointer(
      child: ScrollEdge(
        child: SizedBox(
          width: double.infinity,
          height: MediaQuery.paddingOf(context).top,
        ),
      ),
    ),
  );
}

/// Reports its child's height to [onHeight] after each layout that changes
/// it, the first included.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMeasured).onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(h);
    });
  }
}

/// A screen's [body] filling it, with [bottom] floating over the body's end,
/// so the page runs under its bottom controls (ADR 43). [body] gets the
/// height [bottom] takes, to pad its end by so its last row scrolls clear.
class OverBottom extends StatefulWidget {
  const OverBottom({super.key, required this.body, this.bottom});

  final Widget Function(double room) body;
  final Widget? bottom;

  @override
  State<OverBottom> createState() => _OverBottomState();
}

class _OverBottomState extends State<OverBottom> {
  double _room = 0;

  @override
  Widget build(BuildContext context) {
    final bottom = widget.bottom;
    return Stack(
      children: [
        Positioned.fill(child: widget.body(bottom == null ? 0 : _room)),
        if (bottom != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Measured(
              onHeight: (h) {
                if (mounted && h != _room) setState(() => _room = h);
              },
              child: bottom,
            ),
          ),
      ],
    );
  }
}

/// A "[text] · Undo" bar that rises while [text] is set and keeps its last
/// text while it leaves. It takes its own height as it rises, so laid in a
/// column above a screen's bottom controls it never covers them. Above 130%
/// text its buttons go under the text, so the text keeps its words. A tap
/// anywhere on it stays on it. Swiping it down or its close button calls
/// [onDismiss], which hides it and keeps what was done.
class UndoBar extends StatefulWidget {
  const UndoBar(this.text, this.onUndo, {super.key, required this.onDismiss});

  final String? text;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  @override
  State<UndoBar> createState() => _UndoBarState();
}

class _UndoBarState extends State<UndoBar> with TickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Motion.sheetIn,
    reverseDuration: Motion.sheetOut,
    value: widget.text == null ? 0 : 1,
  );
  late final _drag = AnimationController.unbounded(vsync: this, value: 0);
  late String _last = widget.text ?? '';
  final _bar = GlobalKey();

  double get _height =>
      (_bar.currentContext?.size?.height ?? 1).clamp(1, double.infinity);

  @override
  void didUpdateWidget(UndoBar old) {
    super.didUpdateWidget(old);
    if (widget.text case final t?) _last = t;
    if ((old.text == null) == (widget.text == null)) return;
    if (!Motion.on(context)) {
      _c.value = widget.text == null ? 0 : 1;
    } else if (widget.text == null) {
      _c.reverse();
    } else {
      _c.forward();
    }
    if (widget.text != null) _drag.value = 0;
  }

  void _dragged(DragUpdateDetails d) =>
      _drag.value = math.max(0, _drag.value + d.delta.dy);

  void _let(DragEndDetails d) {
    final h = _height;
    if (sheetCloses(_drag.value / h, d.velocity.pixelsPerSecond.dy / h)) {
      widget.onDismiss();
    } else if (Motion.on(context)) {
      _drag.animateWith(
        SpringSimulation(Motion.sheetSettle, _drag.value, 0, 0),
      );
    } else {
      _drag.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final inMs = Motion.sheetIn.inMicroseconds;
    final outMs = Motion.sheetOut.inMicroseconds;
    final rise = CurvedAnimation(
      parent: _c,
      curve: Motion.sheetEase,
      reverseCurve: Motion.sheetEase.flipped,
    );
    final stack = MediaQuery.textScalerOf(context).scale(10) > 13;
    final text = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Txt(
        _last,
        TextStyles.tabularOf(TextStyles.body),
        maxLines: stack ? 3 : 2,
      ),
    );
    final undo = Pressable(
      onTap: widget.onUndo,
      shape: _stadium,
      label: 'Undo',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        child: ExcludeSemantics(
          child: Txt('Undo', TextStyles.headline, color: p.accent),
        ),
      ),
    );
    final close = Pressable(
      onTap: widget.onDismiss,
      shape: _circle,
      label: 'Dismiss',
      child: SizedBox.square(
        dimension: Sizes.tapTarget,
        child: Center(
          child: GlyphIcon(Glyph.x, color: p.fg2, size: Sizes.icon),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => _c.isDismissed
          ? const SizedBox.shrink()
          : Align(
              alignment: Alignment.bottomCenter,
              heightFactor: rise.value,
              child: child,
            ),
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(rise),
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: _c,
            curve: Interval(
              0,
              Motion.undoFadeIn.inMicroseconds / inMs,
              curve: Motion.standard,
            ),
            reverseCurve: Interval(
              1 - Motion.undoFadeOut.inMicroseconds / outMs,
              1,
              curve: Motion.standard.flipped,
            ),
          ),
          child: AnimatedBuilder(
            animation: _drag,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, _drag.value),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.sm,
              ),
              child: Semantics(
                liveRegion: true,
                child: PhysicalShape(
                  key: _bar,
                  clipper: ShapeBorderClipper(shape: stack ? _card : _stadium),
                  elevation: Elevation.bar,
                  color: p.dark ? over(p.fillPressed, p.elevated) : p.elevated,
                  shadowColor: Shades.black,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    onVerticalDragUpdate: _dragged,
                    onVerticalDragEnd: _let,
                    excludeFromSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: Sizes.row),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: Space.xl,
                          end: Space.xs,
                        ),
                        child: stack
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      top: Space.sm,
                                      end: Space.md,
                                    ),
                                    child: text,
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [undo, close],
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: text),
                                  undo,
                                  close,
                                ],
                              ),
                      ),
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
}

/// A pushed page's top row: Back at the start, [trailing] at the end.
class NavRow extends StatelessWidget {
  const NavRow({super.key, this.onBack, this.trailing});

  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xs),
    child: SizedBox(
      height: Sizes.row - Space.xs,
      child: Row(
        children: [
          if (onBack case final back?)
            IconButton(Glyph.chevronLeft, 'Back', back),
          const Spacer(),
          ?trailing,
        ],
      ),
    ),
  );
}

/// A page that scrolls under [bottom]: [children] padded to the screen's
/// edges, below the status bar.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.children, this.bottom});

  final List<Widget> children;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: OverBottom(
      bottom: bottom,
      body: (room) => ListView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          Space.x3 + room,
        ),
        children: children,
      ),
    ),
  );
}

/// An accent "+ [text]" row at the end of a group, or [glyph] in place of
/// the plus.
class AddRow extends StatelessWidget {
  const AddRow(
    this.text,
    this.onTap, {
    super.key,
    required this.first,
    this.glyph = Glyph.plus,
    this.inset,
  });

  final String text;
  final VoidCallback onTap;
  final bool first;
  final Glyph glyph;
  final double? inset;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      inset: inset,
      children: [
        GlyphIcon(glyph, color: p.accent),
        const SizedBox(width: Space.sm),
        Expanded(child: Txt(text, TextStyles.body, color: p.accent)),
      ],
    );
  }
}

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

/// A number in a filled field, right-aligned, [width] wide or as wide as its
/// text needs; [mark] (L or R) sits at its start. Losing focus calls
/// [onCommit].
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

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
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
    return Semantics(
      label: widget.label,
      hint: widget.value.isEmpty && widget.placeholder.isNotEmpty
          ? widget.placeholder
          : null,
      textField: true,
      readOnly: !widget.enabled,
      child: ExcludeFocus(
        excluding: !widget.enabled,
        child: Opacity(
          opacity: widget.enabled ? 1 : Motion.disabledOpacity,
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
                      onChanged: widget.onChanged,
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
              child: Semantics(
                label: widget.label,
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
                        onChanged: widget.onChanged,
                        onTapOutside: (_) => _focus.unfocus(),
                      ),
                    ],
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

/// A list in edit mode: each row has a red remove button, its [names] entry
/// with its [trailing] text, and a grip to drag it to a new place. Remove
/// asks once more with a red Delete in place of the grip; a screen reader
/// moves a row with the grip's Move up and Move down. [keys] name the rows
/// in the same order. A null [onMove] shows no grip, for a fixed order.
/// With [onTap] a tap on a row's name opens it, spoken as [tapLabel].
class EditRows extends StatefulWidget {
  const EditRows({
    super.key,
    required this.names,
    required this.keys,
    required this.onRemove,
    this.trailing,
    this.removable = true,
    this.onMove,
    this.onTap,
    this.tapLabel,
  });

  final List<String> names;
  final List<String> keys;
  final String? Function(int index)? trailing;
  final bool removable;
  final void Function(int from, int to)? onMove;
  final ValueChanged<int> onRemove;
  final ValueChanged<int>? onTap;
  final String Function(String name)? tapLabel;

  @override
  State<EditRows> createState() => _EditRowsState();
}

const _snug = (Sizes.tapTarget - Sizes.buttonGlyph) / 2;
const _rise = (Sizes.row - Sizes.tapTarget) / 2;

class _EditRowsState extends State<EditRows> {
  var _from = -1;
  var _dy = 0.0;
  var _rowPx = 1.0;
  String? _armed;

  int get _to => _from < 0
      ? -1
      : (_from + (_dy / _rowPx).round()).clamp(0, widget.keys.length - 1);

  Widget _tappable(int i, String name, Widget child) => switch (widget.onTap) {
    final tap? => Pressable(
      onTap: () => tap(i),
      label: widget.tapLabel?.call(name),
      shape: const RoundedRectangleBorder(),
      scale: 1,
      child: child,
    ),
    null => child,
  };

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final EditRows(:names, :keys, :onMove) = widget;
    final count = keys.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, name) in names.indexed)
          Builder(
            key: ValueKey(keys[i]),
            builder: (context) {
              final to = _to;
              final shift = _from < 0
                  ? 0.0
                  : i == _from
                  ? _dy
                  : i > _from && i <= to
                  ? -_rowPx
                  : i >= to && i < _from
                  ? _rowPx
                  : 0.0;
              final armed = _armed == keys[i];
              final trail = widget.trailing?.call(i);
              return Transform.translate(
                offset: Offset(0, shift),
                child: ColoredBox(
                  color: i == _from ? p.elevated : Shades.clear,
                  child: GroupRow(
                    first: i == 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg - _snug,
                      vertical: _rise,
                    ),
                    children: [
                      Pressable(
                        onTap: () =>
                            setState(() => _armed = armed ? null : keys[i]),
                        shape: _circle,
                        enabled: widget.removable,
                        label: 'Remove $name',
                        scale: Motion.smallPressScale,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: p.red,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: GlyphIcon(
                              Glyph.minus,
                              color: p.onRed,
                              size: Sizes.chevron,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md - _snug),
                      Expanded(
                        child: _tappable(
                          i,
                          name,
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: Space.sm - _rise,
                            ),
                            child: trail == null
                                ? Txt(name, TextStyles.body)
                                : BesideOrUnder(
                                    lead: Txt(name, TextStyles.body),
                                    trail: Txt(
                                      trail,
                                      TextStyles.tabularOf(TextStyles.body),
                                      color: p.fg2,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      if (armed) ...[
                        const SizedBox(width: Space.sm),
                        Pressable(
                          onTap: () {
                            setState(() => _armed = null);
                            widget.onRemove(i);
                          },
                          shape: _stadium,
                          fill: p.red,
                          label: 'Delete $name',
                          writes: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.lg,
                              vertical: Space.sm,
                            ),
                            child: ExcludeSemantics(
                              child: Txt(
                                'Delete',
                                TextStyles.weighted(TextStyles.subhead, 600),
                                color: p.onRed,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: _snug),
                      ] else if (onMove != null) ...[
                        const SizedBox(width: Space.lg - _snug),
                        Semantics(
                          label: 'Reorder $name',
                          customSemanticsActions: {
                            if (i > 0)
                              const CustomSemanticsAction(
                                label: 'Move up',
                              ): () =>
                                  onMove(i, i - 1),
                            if (i < count - 1)
                              const CustomSemanticsAction(
                                label: 'Move down',
                              ): () =>
                                  onMove(i, i + 1),
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => setState(() {
                              _rowPx = context.size?.height ?? 1;
                              _from = i;
                              _dy = 0;
                              _armed = null;
                            }),
                            onVerticalDragUpdate: (d) =>
                                setState(() => _dy += d.delta.dy),
                            onVerticalDragEnd: (_) {
                              final f = _from;
                              final t = _to;
                              setState(() {
                                _from = -1;
                                _dy = 0;
                              });
                              if (t != f) onMove(f, t);
                            },
                            onVerticalDragCancel: () => setState(() {
                              _from = -1;
                              _dy = 0;
                            }),
                            child: SizedBox.square(
                              dimension: Sizes.tapTarget,
                              child: Center(
                                child: GlyphIcon(
                                  Glyph.grip,
                                  color: p.fg3,
                                  size: Sizes.buttonGlyph,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ] else
                        const SizedBox(width: _snug),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// How many overlays hold the swipeable pages around them still; while any
/// does, a drag never slides the page away beneath it.
class PageHolds extends InheritedNotifier<ValueNotifier<int>> {
  const PageHolds({super.key, required super.notifier, required super.child});

  static ValueNotifier<int>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageHolds>()?.notifier;
}

/// A pushed screen: it slides in from the right while the screen under it
/// fades out over the first two thirds, and Back reverses both. [cut] shows
/// it at once, for a screen swapped at its own depth.
class PushRoute<T> extends PageRouteBuilder<T> {
  PushRoute({
    required super.pageBuilder,
    required Duration forward,
    required Duration reverse,
    bool cut = false,
    super.settings,
  }) : super(
         transitionDuration: cut ? Duration.zero : forward,
         reverseTransitionDuration: reverse,
         transitionsBuilder: (context, animation, secondary, child) => _under(
           secondary,
           SlideTransition(
             position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                 .animate(
                   CurvedAnimation(
                     parent: animation,
                     curve: Motion.sheetEase,
                     reverseCurve: Motion.sheetEase.flipped,
                   ),
                 ),
             child: child,
           ),
         ),
       );

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _delegate;

  static Widget? _delegate(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool snapshot,
    Widget? child,
  ) => _under(secondary, child ?? const SizedBox.shrink());

  static Widget _under(Animation<double> secondary, Widget child) =>
      FadeTransition(
        opacity: ReverseAnimation(
          CurvedAnimation(
            parent: secondary,
            curve: const Interval(0, 2 / 3, curve: Curves.fastOutSlowIn),
            reverseCurve: Curves.fastOutSlowIn.flipped,
          ),
        ),
        child: child,
      );
}

/// Page physics that settle a swipe on [Motion.pages].
class SpringPages extends PageScrollPhysics {
  const SpringPages({super.parent});

  @override
  SpringPages applyTo(ScrollPhysics? ancestor) =>
      SpringPages(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Motion.pages;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final sim = super.createBallisticSimulation(position, velocity);
    if (sim is! ScrollSpringSimulation ||
        (velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return sim;
    }
    final tolerance = toleranceFor(position);
    final page =
        position.pixels / position.viewportDimension +
        (velocity < -tolerance.velocity
            ? -0.5
            : velocity > tolerance.velocity
            ? 0.5
            : 0);
    final target = page.roundToDouble() * position.viewportDimension;
    if (target > position.minScrollExtent &&
        target < position.maxScrollExtent) {
      return sim;
    }
    return ScrollSpringSimulation(
      Motion.pagesEdge,
      position.pixels,
      target,
      landingSpeed(Motion.pagesEdge, position.pixels - target, velocity),
      tolerance: tolerance,
    );
  }
}

/// A horizontal drag that a closed row claims only when it heads left, so a
/// rightward drag stays with the pages around it.
class _LeftDrag extends HorizontalDragGestureRecognizer {
  _LeftDrag(this.open);

  final bool Function() open;
  double _dx = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _dx = 0;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _dx += event.delta.dx;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      (open() || _dx < 0) &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}

/// A row that slides left to show a red trash action on its trailing edge.
/// Tapping the action, or dragging past half the row and letting go, calls
/// [onDelete], which asks first. While [confirming] the row stays open; when
/// the question goes away it springs closed. A rightward drag on a closed
/// row is left to the pages around it, which hold still while it is open.
class SwipeToDelete extends StatefulWidget {
  const SwipeToDelete({
    super.key,
    required this.label,
    required this.confirming,
    required this.onDelete,
    required this.child,
    this.radius = 0,
  });

  final String label;
  final bool confirming;
  final VoidCallback onDelete;
  final Widget child;
  final double radius;

  static const action = 76.0;
  static const full = 0.5;
  static final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
  );

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with SingleTickerProviderStateMixin {
  late final _x = AnimationController.unbounded(vsync: this, value: 0);
  double _width = 0;
  double _raw = 0;
  bool _past = false;
  bool _asked = false;
  ValueNotifier<int>? _holds;
  bool _holding = false;

  bool get _open => _x.value < 0;

  @override
  void initState() {
    super.initState();
    _x.addListener(_hold);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final holds = PageHolds.of(context);
    if (holds != _holds) {
      _release();
      _holds = holds;
      _hold();
    }
  }

  @override
  void didUpdateWidget(SwipeToDelete old) {
    super.didUpdateWidget(old);
    if (widget.confirming) {
      _asked = true;
    } else if (_asked) {
      _asked = false;
      _settle(0, 0);
    }
    _hold();
  }

  void _hold() {
    final on = _open || widget.confirming;
    if (on == _holding || _holds == null) return;
    _holding = on;
    final holds = _holds!;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => holds.value += on ? 1 : -1,
    );
  }

  void _release() {
    if (!_holding || _holds == null) return;
    _holding = false;
    final holds = _holds!;
    WidgetsBinding.instance.addPostFrameCallback((_) => holds.value -= 1);
  }

  @override
  void dispose() {
    _release();
    _x.dispose();
    super.dispose();
  }

  void _settle(double to, double velocity) {
    if (!Motion.on(context)) {
      _x.value = to;
      return;
    }
    _x
        .animateWith(
          SpringSimulation(SwipeToDelete.spring, _x.value, to, velocity),
        )
        .then((_) => _x.value = to);
  }

  void _ask() {
    Haptics.mediumImpact();
    widget.onDelete();
  }

  void _start(DragStartDetails _) {
    _x.stop();
    _raw = _x.value;
    _past = -_raw > _width * SwipeToDelete.full;
  }

  void _update(DragUpdateDetails d) {
    _raw = math.max(_raw + d.delta.dx, -_width);
    _x.value = _raw > 0 ? _raw / 3 : _raw;
    final now = -_raw > _width * SwipeToDelete.full;
    if (now != _past) {
      _past = now;
      Haptics.selectionClick();
    }
  }

  void _end(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond.dx;
    final projected = _x.value + v * 0.499;
    if (-_x.value > _width * SwipeToDelete.full) {
      _settle(-_width, v);
      _ask();
    } else if (-projected > SwipeToDelete.action / 2) {
      _settle(-SwipeToDelete.action, v);
    } else {
      _settle(0, v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.label): widget.onDelete,
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: LayoutBuilder(
          builder: (context, box) {
            _width = box.maxWidth;
            return RawGestureDetector(
              gestures: {
                _LeftDrag: GestureRecognizerFactoryWithHandlers<_LeftDrag>(
                  () => _LeftDrag(() => _open),
                  (r) => r
                    ..onStart = _start
                    ..onUpdate = _update
                    ..onEnd = _end,
                ),
              },
              child: AnimatedBuilder(
                animation: _x,
                child: widget.child,
                builder: (context, child) {
                  final shown = -_x.value;
                  return Stack(
                    children: [
                      if (shown > 0)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              if (d.localPosition.dx >= _width - shown) _ask();
                            },
                            child: CustomPaint(
                              painter: _Reveal(p.red, shown),
                              child: Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Transform.translate(
                                  offset: Offset(
                                    (Sizes.buttonGlyph -
                                            math.min(
                                              shown,
                                              SwipeToDelete.action,
                                            )) /
                                        2,
                                    0,
                                  ),
                                  child: GlyphIcon(
                                    Glyph.trash,
                                    color: p.onRed,
                                    size: Sizes.buttonGlyph,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(_x.value, 0),
                        child: Stack(
                          children: [
                            child!,
                            if (shown > 0 && !widget.confirming)
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _settle(0, 0),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Reveal extends CustomPainter {
  _Reveal(this.color, this.shown);

  final Color color;
  final double shown;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTWH(size.width - shown, 0, shown, size.height),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Reveal old) => old.color != color || old.shown != shown;
}

/// A solid small-radius label that is not a control (DESIGN rule 8's shape).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.xs,
        ),
        child: Txt(text, TextStyles.footnote, color: p.fg2),
      ),
    );
  }
}
