part of '../components.dart';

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

/// The screens of a guide: the next slides in over the one before, from the
/// right when [forward]. Give each screen its own key. [child] keeps its state,
/// such as an open sheet, when Remove animations is switched under it.
class StepSlide extends StatelessWidget {
  const StepSlide({super.key, required this.forward, required this.child});

  final bool forward;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final on = Motion.on(context);
    final sign = forward ? 1.0 : -1.0;
    return AnimatedSwitcher(
      duration: Motion.of(context, const Duration(milliseconds: 300)),
      // A screen that came in with motion on would still slide out.
      layoutBuilder: (now, before) => Stack(
        alignment: Alignment.center,
        children: [if (on) ...before, ?now],
      ),
      transitionBuilder: (screen, animation) => SlideTransition(
        position:
            Tween(
              begin: Offset(screen.key == child.key ? sign : -sign / 3, 0),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(
                parent: animation,
                curve: Motion.sheetEase,
                reverseCurve: Motion.sheetEase.flipped,
              ),
            ),
        child: screen,
      ),
      child: child,
    );
  }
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
  return _shrunk(context, base, width / widest * 0.98);
}
