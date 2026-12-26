part of '../components.dart';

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
          corner: Radii.md - Space.xs,
          pager: pager,
          frame: DecoratedBox(
            decoration: ShapeDecoration(color: p.fill, shape: Radii.control),
          ),
          cellHeight: glyphs != null && !worded
              ? Sizes.segment
              : math.max(
                  Sizes.segment,
                  tall + (wraps ? Space.sm * 2 : Space.xs),
                ),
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

/// The floating tab bar's pane: a shadowed [shape] of blurred page under
/// [Palette.bar], edged by a hairline.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, this.shape = _stadium});

  final OutlinedBorder shape;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return PhysicalShape(
      clipper: ShapeBorderClipper(shape: shape),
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
            shape: shape.copyWith(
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

/// Whether the system draws Liquid Glass: iOS 26 and later.
final bool _systemGlass =
    Platform.isIOS &&
    (int.tryParse(
              RegExp(r'\d+').stringMatch(Platform.operatingSystemVersion) ?? '',
            ) ??
            0) >=
        26;

/// The iPhone's own tab bar (`GlassBar.swift`) with [labels] over the page,
/// one with an empty label a gap for the Track button.
class _SystemTabs extends StatefulWidget {
  const _SystemTabs(this.labels, this.selected, this.onSelect, this.hold);

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final SegmentHold? hold;

  @override
  State<_SystemTabs> createState() => _SystemTabsState();
}

class _SystemTabsState extends State<_SystemTabs> {
  static const _type = 'dev.gzclp.tracker/tab_bar';
  MethodChannel? _channel;

  Map<String, Object> _look(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return {'selected': widget.selected, 'dark': p.dark, 'fg': p.fg.toARGB32()};
  }

  void _show() => _channel?.invokeMethod<void>('show', _look(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(_SystemTabs old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _show();
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: _type,
    creationParams: {
      ..._look(context),
      'tabs': widget.labels,
      'top': Glass.shadowRoom,
      'holdSeconds': Motion.longPress.inMilliseconds / 1000,
      'holdLabel': ?widget.hold?.label,
    },
    creationParamsCodec: const StandardMessageCodec(),
    gestureBlockingPolicy: UiKitViewGestureBlockingPolicy.doNotBlockGesture,
    onPlatformViewCreated: (id) {
      _channel = MethodChannel('$_type/$id')
        ..setMethodCallHandler((call) async {
          if (!mounted) return;
          switch (call.method) {
            case 'hold':
              widget.hold?.onHold();
            case _:
              widget.onSelect(call.arguments as int);
          }
        });
      _show();
    },
  );
}

/// The Track button's hold and the menu it opens: [onHold] runs once a
/// press has lasted [Motion.longPress], [onPointer] gets that finger's press,
/// moves and lift, [open] turns the plus into a close mark, and [TabFrame]
/// puts the screen in [page] and lays [layer] over it under the bar.
typedef TrackHold = ({
  VoidCallback onHold,
  ValueChanged<PointerEvent> onPointer,
  ValueNotifier<bool> open,
  Widget Function(Widget screen) page,
  Widget layer,
});

/// The app's floating tab bar: one destination per [Tab], the current one on
/// a neutral pill in fg, the rest in fg2, and the raised round Track button
/// in the middle. Holding Account opens [onSettings]. Labels shrink together to
/// fit, never below 10 sp at 100% text.
class TabBar extends StatelessWidget {
  const TabBar(
    this.selected,
    this.onSelect,
    this.onTrack, {
    super.key,
    this.hold,
    this.onSettings,
  });

  final Tab selected;
  final ValueChanged<Tab> onSelect;
  final VoidCallback onTrack;
  final TrackHold? hold;
  final VoidCallback? onSettings;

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
    final labels = [for (var i = 0; i < _cells; i++) tabAt(i)?.label ?? ''];
    final at = selected.index < _middle ? selected.index : selected.index + 1;
    void pick(int i) {
      if (tabAt(i) case final t?) onSelect(t);
    }

    final account = labels.indexOf(Tab.account.label);
    final SegmentHold? toSettings = switch (onSettings) {
      null => null,
      final open => (
        at: account,
        label: 'Open settings',
        onHold: () {
          Haptics.mediumImpact();
          pick(account);
          open();
        },
      ),
    };
    final side = _systemGlass ? Space.sm : Space.lg;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        side,
        0,
        side,
        Space.xs + MediaQuery.paddingOf(context).bottom,
      ),
      child: SizedBox(
        height: Sizes.tabBar,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (_systemGlass)
              Positioned(
                left: -Glass.systemInset,
                right: -Glass.systemInset,
                top: -Glass.shadowRoom,
                bottom: -Glass.shadowRoom,
                child: _SystemTabs(labels, at, pick, toSettings),
              )
            else
              ThumbRow(
                count: _cells,
                selected: at,
                onSelect: pick,
                onDown: true,
                hold: toSettings,
                thumb: p.pill,
                frame: const GlassBar(),
                cellHeight: Sizes.tabBar - Space.xs * 2,
                labels: labels,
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
/// screen rises over the bar, and the Track menu's [TrackHold.layer]
/// lies between the screen and the bar.
class TabFrame extends StatelessWidget {
  const TabFrame({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.onTrack,
    this.hold,
    this.onSettings,
    required this.child,
  });

  final Tab tab;
  final ValueChanged<Tab> onSelect;
  final VoidCallback onTrack;
  final TrackHold? hold;
  final VoidCallback? onSettings;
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
    final under = _systemGlass ? 0.0 : Sizes.tabBar / 2;
    final screen = Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: _InTab(media: MediaQuery.of(context), child: child),
          ),
        ),
        if (bar)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: under + Space.xs + nav,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [withAlpha(p.bg, 0), p.bg],
                    stops: [
                      0,
                      _systemGlass ? 1 : under / (under + Space.xs + nav),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return SheetGate(
      child: Stack(
        children: [
          Positioned.fill(child: hold?.page(screen) ?? screen),
          if (hold case final h?) Positioned.fill(child: h.layer),
          if (bar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: TabBar(
                tab,
                onSelect,
                onTrack,
                hold: hold,
                onSettings: onSettings,
              ),
            ),
        ],
      ),
    );
  }
}

/// Hides [child], a tab's page and its bar, from a screen reader while a
/// [Sheet] is open over it.
class SheetGate extends SingleChildRenderObjectWidget {
  const SheetGate({super.key, required super.child});

  @override
  RenderSheetGate createRenderObject(BuildContext context) => RenderSheetGate();
}

class RenderSheetGate extends RenderProxyBox {
  final _open = <RenderSheetPlace>[];

  /// A screen reader finds an overlay's child through its portal's node, which
  /// is hidden with the page, so the gate stands in for it.
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (_open.isEmpty) return;
    config
      ..isSemanticBoundary = true
      ..traversalParentIdentifier = _open.last.portal.currentState;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_open.isEmpty) super.visitChildrenForSemantics(visitor);
  }
}

/// Tells the [SheetGate] above it that the [Sheet] in [portal] is [open].
class SheetPlace extends SingleChildRenderObjectWidget {
  const SheetPlace({
    super.key,
    required this.open,
    required this.portal,
    required super.child,
  });

  final bool open;
  final GlobalKey portal;

  @override
  RenderSheetPlace createRenderObject(BuildContext context) =>
      RenderSheetPlace(open, portal);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSheetPlace renderObject,
  ) => renderObject.open = open;
}

class RenderSheetPlace extends RenderProxyBox {
  RenderSheetPlace(this._open, this.portal);

  final GlobalKey portal;
  RenderSheetGate? _gate;
  bool _open;
  set open(bool open) {
    if (open == _open) return;
    _open = open;
    _tell(open);
  }

  void _tell(bool open) {
    if (open) {
      _gate?._open.add(this);
    } else {
      _gate?._open.remove(this);
    }
    _gate?.markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    var up = parent;
    while (up != null && up is! RenderSheetGate) {
      up = up.parent;
    }
    _gate = up as RenderSheetGate?;
    if (_open) _tell(true);
  }

  @override
  void detach() {
    if (_open) _tell(false);
    _gate = null;
    super.detach();
  }
}

class _InTab extends InheritedWidget {
  const _InTab({required this.media, required super.child});

  final MediaQueryData media;

  @override
  bool updateShouldNotify(_InTab old) => old.media != media;
}
