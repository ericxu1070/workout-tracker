import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'components.dart';
import 'icons.dart';
import 'theme.dart';

/// Whether a sheet let go [down] sheet heights below open, moving [speed]
/// heights a second, closes: where its momentum would carry it is past
/// halfway.
bool sheetCloses(double down, double speed) => down + speed * 0.499 > 0.5;

/// Where a sheet pulled [pulled] heights below open sits: 1:1 downward, a
/// third as much above open.
double sheetBand(double pulled) => pulled < 0 ? pulled / 3 : pulled;

/// A bottom sheet over a scrim, for a [Stack] over the whole screen;
/// in a tab's screen it rises over the tab bar, and leaves while that tab is
/// out of sight.
/// It rises in 300 ms and leaves in 200 ms; a finger drags it 1:1, and let go
/// it closes when its momentum would carry it past halfway, else springs
/// back critically damped. A tap on the scrim or Back closes it. Content
/// taller than the room above the keyboard scrolls, unless a [Flexible]
/// child already shrinks to fit it.
class Sheet extends StatefulWidget {
  const Sheet({
    super.key,
    required this.visible,
    required this.onDismiss,
    required this.children,
    this.onClosed,
  });

  final bool visible;
  final VoidCallback onDismiss;
  final List<Widget> children;

  /// Called once a sheet that leaves is out of sight, however long a drag's
  /// spring took, for the page it stands on to go too.
  final VoidCallback? onClosed;

  static final _sheets = <_SheetState>{};

  /// Whether a sheet is open where the user sees it, a tab's own included.
  static bool get anyOpen => _sheets.any(
    (s) => s.widget.visible && TickerMode.valuesOf(s.context).enabled,
  );

  @override
  State<Sheet> createState() => _SheetState();
}

class _SheetState extends State<Sheet> with TickerProviderStateMixin {
  late final _down = AnimationController.unbounded(vsync: this, value: 1)
    ..addListener(_redraw);
  late final _scrim = AnimationController(
    vsync: this,
    duration: Motion.scrimIn,
    reverseDuration: Motion.scrimOut,
  )..addListener(_redraw);
  final _pane = GlobalKey();
  final _portal = OverlayPortalController();
  double? _pulled;
  bool _leaving = false;
  bool _shown = false;

  void _redraw() {
    setState(() {});
    if (widget.visible) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_shown || !_gone) return;
      _shown = false;
      widget.onClosed?.call();
    });
  }

  bool get _gone => !widget.visible && _down.value >= 1 && _scrim.isDismissed;

  double get _position => _pulled == null ? _down.value : sheetBand(_pulled!);
  double get _height =>
      (_pane.currentContext?.size?.height ?? 1).clamp(1, double.infinity);

  @override
  void initState() {
    super.initState();
    Sheet._sheets.add(this);
    if (widget.visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  @override
  void didUpdateWidget(Sheet old) {
    super.didUpdateWidget(old);
    if (old.visible == widget.visible) return;
    if (widget.visible) {
      _open();
    } else {
      _close();
    }
  }

  void _open() {
    if (!mounted) return;
    _leaving = false;
    _shown = true;
    final on = Motion.on(context);
    if (!on) {
      _down.value = 0;
      _scrim.value = 1;
      return;
    }
    _scrim.forward();
    _down.animateTo(0, duration: Motion.sheetIn, curve: Motion.sheetEase);
  }

  void _close() {
    if (!Motion.on(context)) {
      _down.value = 1;
      _scrim.value = 0;
      return;
    }
    _scrim.reverse();
    if (!_leaving) {
      _down.animateTo(1, duration: Motion.sheetOut, curve: Motion.sheetEase);
    }
  }

  void _dragStart(DragStartDetails _) {
    _down.stop();
    _pulled = _down.value;
  }

  void _dragUpdate(DragUpdateDetails d) =>
      setState(() => _pulled = (_pulled ?? _down.value) + d.delta.dy / _height);

  void _dragEnd(DragEndDetails d) {
    _down.value = sheetBand(_pulled ?? _down.value);
    _pulled = null;
    final speed = d.velocity.pixelsPerSecond.dy / _height;
    final closes = !widget.visible || sheetCloses(_down.value, speed);
    final to = closes ? 1.0 : 0.0;
    if (Motion.on(context)) {
      _down.animateWith(
        SpringSimulation(
          Motion.sheetSettle,
          _down.value,
          to,
          closes ? speed : landingSpeed(Motion.sheetSettle, _down.value, speed),
          snapToEnd: true,
        ),
      );
    } else {
      _down.value = to;
    }
    if (closes) {
      _leaving = true;
      if (!widget.visible) return;
      widget.onDismiss();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.visible) _open();
      });
    }
  }

  Widget _fitted(Widget column) => widget.children.any((c) => c is Flexible)
      ? column
      : SingleChildScrollView(child: column);

  @override
  void dispose() {
    Sheet._sheets.remove(this);
    _down.dispose();
    _scrim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final frame = TabFrame.around(context);
    if (_gone || frame != null && !TickerMode.valuesOf(context).enabled) {
      return const SizedBox.shrink();
    }
    // A portal that left the tree, as when the tab goes out of sight, forgets
    // that it was shown.
    if (!_portal.isShowing) _portal.show();
    final pos = _position;
    final media = frame ?? MediaQuery.of(context);
    final sheet = PopScope(
      canPop: !widget.visible,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onDismiss();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: widget.onDismiss,
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              child: Opacity(
                opacity: _scrim.value * (1 - pos.clamp(0.0, 1.0)),
                child: ColoredBox(color: p.scrim),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(top: media.padding.top + Space.sm),
              child: FractionalTranslation(
                translation: Offset(0, pos),
                child: GestureDetector(
                  key: _pane,
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: () {},
                  onVerticalDragStart: _dragStart,
                  onVerticalDragUpdate: _dragUpdate,
                  onVerticalDragEnd: _dragEnd,
                  child: CustomPaint(
                    painter: _Below(p.elevated, pos),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(Radii.xl),
                      ),
                      child: ColoredBox(
                        color: p.elevated,
                        child: RepsilonTheme(
                          palette: p,
                          onSheet: true,
                          child: Stack(
                            children: [
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  Space.xl,
                                  Space.xl,
                                  Space.xl,
                                  Space.xl +
                                      media.padding.bottom +
                                      media.viewInsets.bottom,
                                ),
                                child: _fitted(
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: Space.lg,
                                    children: widget.children,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: Space.sm,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: SizedBox.fromSize(
                                    size: Sizes.grabber,
                                    child: DecoratedBox(
                                      decoration: ShapeDecoration(
                                        color: p.fg3,
                                        shape: const StadiumBorder(),
                                      ),
                                    ),
                                  ),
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
            ),
          ),
        ],
      ),
    );
    return frame == null
        ? BlockSemantics(blocking: widget.visible, child: sheet)
        : OverlayPortal(
            controller: _portal,
            overlayChildBuilder: (_) => MediaQuery(data: frame, child: sheet),
            child: SheetPlace(open: widget.visible),
          );
  }
}

class _Below extends CustomPainter {
  _Below(this.color, this.position);
  final Color color;
  final double position;

  @override
  void paint(Canvas canvas, Size size) {
    if (position >= 0) return;
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        size.height - 1,
        size.width,
        -position * size.height + 1,
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Below old) =>
      old.color != color || old.position != position;
}

/// A sheet's title in title 2, with an optional line under it in fg2.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.body});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.xs,
    children: [
      Txt(title, TextStyles.title2),
      if (body case final b?)
        Txt(b, TextStyles.subhead, color: RepsilonTheme.of(context).fg2),
    ],
  );
}

/// A one-line text field on a filled 52 dp box, an exercise name by default:
/// sentence capitals, cut at [max] characters, the count against [max]
/// showing from ten short of it. With [selectAll], focus selects the whole
/// name, so typing replaces it.
class NameField extends StatefulWidget {
  const NameField(
    this.value,
    this.onChanged, {
    super.key,
    this.placeholder = 'Name, e.g. Face pull',
    this.max = 40,
    this.selectAll = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final int max;
  final bool selectAll;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus && widget.selectAll) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      }
    });
  }

  @override
  void didUpdateWidget(NameField old) {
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
    return Semantics(
      label: widget.value.isEmpty ? widget.placeholder : null,
      textField: true,
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: Sizes.row),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          alignment: AlignmentDirectional.centerStart,
          foregroundDecoration: fieldEdge(p),
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  alignment: AlignmentDirectional.centerStart,
                  children: [
                    if (widget.value.isEmpty)
                      ExcludeSemantics(
                        child: Txt(
                          widget.placeholder,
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
                      textCapitalization: TextCapitalization.sentences,
                      keyboardAppearance: p.brightness,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(widget.max),
                      ],
                      onChanged: widget.onChanged,
                    ),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: _text,
                builder: (context, _) => _text.text.length < widget.max - 10
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: Space.sm,
                        ),
                        child: Txt(
                          '${_text.text.length}/${widget.max}',
                          TextStyles.tabularOf(TextStyles.footnote),
                          color: p.fg2,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tappable (label, name) rows under a name or search field, each with a
/// chevron and any of [tags] beside its label, or under it when there is no
/// room.
class Suggestions extends StatelessWidget {
  const Suggestions(this.items, this.onPick, {super.key, this.tags = const {}});

  final List<(String label, String name)> items;
  final ValueChanged<String> onPick;

  /// A fact shown as a [Tag] beside a row, by the row's label.
  final Map<String, String> tags;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        for (final (i, (label, name)) in items.indexed)
          GroupRow(
            first: i == 0,
            onTap: () => onPick(name),
            children: [
              Expanded(
                child: switch (tags[label]) {
                  final tag? => BesideOrUnder(
                    lead: Txt(label, TextStyles.body, maxLines: 2),
                    trail: Tag(tag),
                  ),
                  null => Txt(label, TextStyles.body, maxLines: 2),
                },
              ),
              GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.chevron),
            ],
          ),
      ],
    );
  }
}

/// A [secondary] pill beside a [primary] one, half the width each while both
/// labels fit on one line there; otherwise stacked full width, the primary on
/// top. [destructive] makes the primary red, [danger] the secondary's label.
class PillPair extends StatelessWidget {
  const PillPair(
    this.secondary,
    this.onSecondary,
    this.primary,
    this.onPrimary, {
    super.key,
    this.destructive = false,
    this.danger = false,
    this.enabled = true,
    this.onSurface = true,
    this.gap = Space.md,
  });

  final String secondary;
  final VoidCallback onSecondary;
  final String primary;
  final VoidCallback onPrimary;
  final bool destructive;
  final bool danger;
  final bool enabled;
  final bool onSurface;
  final double gap;

  @override
  Widget build(BuildContext context) => TwoUp(
    fit: TwoUpFit.halvesOrStacked,
    gap: gap,
    children: [
      PillButton(secondary, onSecondary, onSurface: onSurface, danger: danger),
      PillButton(
        primary,
        onPrimary,
        primary: true,
        destructive: destructive,
        enabled: enabled,
      ),
    ],
  );
}

/// A [main] pill filling the row and a round button at its end, as high as it,
/// showing only [glyph]; for a choice where one side is rarely taken. A screen
/// reader hears [label].
class PillWithRound extends StatelessWidget {
  const PillWithRound(
    this.main, {
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.onSurface = true,
  });

  final PillButton main;
  final Glyph glyph;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool onSurface;

  @override
  Widget build(BuildContext context) => TwoUp(
    fit: TwoUpFit.mainAndRound,
    gap: Space.md,
    children: [
      main,
      PillButton.round(
        label,
        onTap,
        glyph: glyph,
        danger: danger,
        onSurface: onSurface,
      ),
    ],
  );
}

/// Why a program is too long to save, with [label] to go back to it, and
/// Discard to give its changes up where [onDiscard] is given.
class TooLongSheet extends StatelessWidget {
  const TooLongSheet(
    this.why,
    this.onBack, {
    super.key,
    this.label = 'Keep editing',
    this.onDiscard,
  });

  final String why;
  final VoidCallback onBack;
  final String label;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      SheetTitle('Too long to save', body: why),
      if (onDiscard case final discard?)
        PillButton('Discard', discard, danger: true),
      PillButton(label, onBack, onSurface: true),
    ],
  );
}

/// Cancel beside a primary [action], for a sheet's confirm step; red when
/// [destructive]. [afterCircle] is for a question a [PillWithRound] circle
/// opens: its action ignores taps for half a second, so a double tap on the
/// circle cannot also answer.
class CancelOr extends StatefulWidget {
  const CancelOr(
    this.action,
    this.onCancel,
    this.onAction, {
    super.key,
    this.destructive = false,
    this.afterCircle = false,
  });

  final String action;
  final VoidCallback onCancel;
  final VoidCallback onAction;
  final bool destructive;
  final bool afterCircle;

  @override
  State<CancelOr> createState() => _CancelOrState();
}

class _CancelOrState extends State<CancelOr> {
  late final _guard = widget.afterCircle
      ? Timer(const Duration(milliseconds: 500), () {})
      : null;

  @override
  void initState() {
    super.initState();
    _guard;
  }

  @override
  void dispose() {
    _guard?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PillPair('Cancel', widget.onCancel, widget.action, () {
        if (!(_guard?.isActive ?? false)) widget.onAction();
      }, destructive: widget.destructive);
}
