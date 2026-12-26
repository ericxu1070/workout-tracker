part of '../components.dart';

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
            ExcludeSemantics(
              excluding:
                  context
                      .dependOnInheritedWidgetOfExactType<_BackInBar>()
                      ?.active ??
                  false,
              child: IconButton(Glyph.chevronLeft, 'Back', back),
            ),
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
  const PageFrame({
    super.key,
    required this.children,
    this.bottom,
    this.eager = false,
    this.top,
  });

  final List<Widget> children;
  final Widget? bottom;
  final bool eager;
  final Widget? top;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: OverBottom(
      bottom: bottom,
      body: (room) => _InlineTitle(
        top: top,
        title: children.whereType<PageTitle>().firstOrNull?.text,
        onBack: children.whereType<NavRow>().firstOrNull?.onBack,
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          Space.x3 + room,
        ),
        sliver: eager
            ? SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )
            : SliverList.list(children: children),
      ),
    ),
  );
}

class _BarObstruction extends LeafRenderObjectWidget {
  const _BarObstruction(this.height);
  final double height;

  @override
  _RenderBarObstruction createRenderObject(BuildContext context) =>
      _RenderBarObstruction(height);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBarObstruction renderObject,
  ) {
    if (height != renderObject.height) {
      renderObject.height = height;
      renderObject.markNeedsLayout();
    }
  }
}

class _RenderBarObstruction extends RenderSliver {
  _RenderBarObstruction(this.height);
  double height;

  @override
  void performLayout() {
    geometry = SliverGeometry(maxScrollObstructionExtent: height);
  }
}

class _BackInBar extends InheritedWidget {
  const _BackInBar(this.active, {required super.child});

  final bool active;

  @override
  bool updateShouldNotify(_BackInBar oldWidget) => active != oldWidget.active;
}

class PageTitle extends StatelessWidget {
  const PageTitle(
    this.text, {
    super.key,
    this.header = false,
    this.fit = false,
    this.maxLines,
    this.wrap,
  });

  final String text;
  final bool header;
  final bool fit;
  final int? maxLines;
  final Widget Function(Widget title)? wrap;

  @override
  Widget build(BuildContext context) {
    final title = fit
        ? FitTxt(text, TextStyles.largeTitle)
        : Txt(text, TextStyles.largeTitle, maxLines: maxLines);
    final measured = Builder(
      builder: (context) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final frame = context.findAncestorStateOfType<_InlineTitleState>();
          if (frame == null) return;
          final box = context.findRenderObject()! as RenderBox;
          final bottom = box
              .localToGlobal(
                Offset(0, box.size.height),
                ancestor: frame.context.findRenderObject(),
              )
              .dy;
          frame.measure(bottom);
        });
        return title;
      },
    );
    final child = header ? Semantics(header: true, child: measured) : measured;
    return wrap?.call(child) ?? child;
  }
}

/// The largest text whose line fits the [Sizes.tapTarget] bar.
const _titleScale = 2.0;

class _InlineTitle extends StatefulWidget {
  const _InlineTitle({
    required this.padding,
    required this.sliver,
    required this.top,
    required this.title,
    this.onBack,
  });

  final EdgeInsets padding;
  final Widget sliver;
  final String? title;
  final Widget? top;
  final VoidCallback? onBack;

  @override
  State<_InlineTitle> createState() => _InlineTitleState();
}

class _InlineTitleState extends State<_InlineTitle>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this);
  late final _scrollController = ScrollController()..addListener(_scroll);
  double _edge = double.infinity;
  bool _inline = false;
  PageStorageBucket? _thresholds;

  @override
  void initState() {
    super.initState();
    final storage = PageStorage.maybeOf(context);
    if (storage == null) return;
    _thresholds = storage.readState(
      context,
      identifier: _InlineTitle,
    ) as PageStorageBucket?;
    if (_thresholds == null) {
      _thresholds = PageStorageBucket();
      storage.writeState(context, _thresholds, identifier: _InlineTitle);
    }
    if (_thresholds?.readState(context) case final double edge) {
      _edge = edge;
      final offset = storage.readState(context);
      _inline = offset is double && offset > edge;
      _fade.value = _inline ? 1 : 0;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _fade.dispose();
    super.dispose();
  }

  void measure(double bottom) {
    final barBottom = widget.padding.top + Sizes.tapTarget;
    final edge = bottom + _scrollController.offset - barBottom;
    if (edge != _edge) {
      _edge = edge;
      _thresholds?.writeState(context, edge);
    }
    _scroll(animate: false);
  }

  void _scroll({bool animate = true}) {
    final show = _scrollController.offset > _edge;
    if (show == _inline) return;
    setState(() => _inline = show);
    final target = show ? 1.0 : 0.0;
    if (!animate || !Motion.on(context)) {
      _fade.value = target;
    } else {
      _fade
          .animateWith(
            SpringSimulation(
              Motion.lift,
              _fade.value,
              target,
              _fade.velocity,
              tolerance: const Tolerance(
                distance: .01,
                velocity: double.infinity,
              ),
              snapToEnd: true,
            ),
          )
          .whenComplete(() {
            if (mounted && !_inline) setState(() {});
          });
    }
  }

  @override
  Widget build(BuildContext context) {
    final back = widget.onBack;
    final title = widget.title;
    return Stack(
      children: [
        Positioned.fill(
          child: _BackInBar(
            _inline && title != null && back != null,
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (metrics) {
                if (metrics.depth == 0) _scroll(animate: false);
                return false;
              },
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  _BarObstruction(widget.padding.top + Sizes.tapTarget),
                  SliverPadding(padding: widget.padding, sliver: widget.sliver),
                ],
              ),
            ),
          ),
        ),
        ?widget.top,
        if (title != null && (_inline || _fade.isAnimating))
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_inline,
              child: ExcludeSemantics(
                excluding: !_inline,
                child: FadeTransition(
                  opacity: _fade,
                  alwaysIncludeSemantics: true,
                  child: _bar(context, title),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _bar(BuildContext context, String title) {
    final back = widget.onBack;
    final inset = back == null
        ? Space.x4
        : Space.lg + Sizes.tapTarget + Space.xs;
    return ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          SizedBox(
            height: Sizes.tapTarget,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Center(
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: _titleScale,
                      child: Txt(title, TextStyles.headline, maxLines: 1),
                    ),
                  ),
                ),
                if (back != null)
                  PositionedDirectional(
                    start: Space.lg,
                    child: IconButton(Glyph.chevronLeft, 'Back', back),
                  ),
              ],
            ),
          ),
          const Hairline(),
        ],
      ),
    );
  }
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
