part of '../components.dart';

/// A button. The main one is 52 dp high and bold: [primary] on the accent or
/// [destructive] on red. Any other is medium, 48 dp on Android and 44 on
/// iPhone: [danger] a red label on gray, otherwise the card's fill
/// ([onSurface] for one on a sheet or card). Its label takes up to two lines.
/// [PillButton.round] is a circle showing only its glyph, [text] its spoken
/// label.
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
  }) : round = false;

  const PillButton.round(
    this.text,
    this.onTap, {
    super.key,
    required Glyph this.glyph,
    this.onSurface = false,
    this.danger = false,
  }) : round = true,
       primary = false,
       enabled = true,
       destructive = false,
       writes = false;

  final bool round;
  final String text;
  final VoidCallback onTap;
  final bool primary;
  final bool enabled;
  final Glyph? glyph;
  final bool onSurface;
  final bool destructive;
  final bool danger;
  final bool writes;

  bool get _main => primary || destructive;

  /// The label's style, which [BottomBar] also measures by; [mainStyle] on a
  /// main button.
  TextStyle get style =>
      _main ? mainStyle : TextStyles.weighted(TextStyles.headline, 500);
  static final mainStyle = TextStyles.weighted(TextStyles.headline, 700);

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
      shape: round ? _circle : Radii.control,
      fill: fill,
      pressedFill: primary || destructive ? Shades.pressedTint : p.fillPressed,
      enabled: enabled,
      writes: writes,
      label: round ? text : null,
      child: round
          ? SizedBox.square(
              dimension: Sizes.pill,
              child: Center(
                child: GlyphIcon(glyph!, color: fg, size: Sizes.buttonGlyph),
              ),
            )
          : ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: _main ? Sizes.pill : Sizes.plainPill,
              ),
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
                        style,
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

/// A small button for in-place actions (Swap): 36 dp high with a 44 dp tap;
/// [primary] fills it.
class SmallPill extends StatelessWidget {
  /// The width a pill reading [text] takes, at the text size the reader
  /// chose.
  static double widthOf(BuildContext context, String text) => math.max(
    textWidth(context, text, TextStyles.weighted(TextStyles.subhead, 600)) +
        2 * Space.md,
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
      fill: primary ? p.accent : p.fill,
      pressedFill: primary ? Shades.pressedTint : p.fillPressed,
      label: label,
      writes: writes,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.smallPill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Center(
            widthFactor: 1,
            child: Txt(
              text,
              TextStyles.weighted(TextStyles.subhead, primary ? 600 : 500),
              color: primary ? p.onAccent : p.fg,
              maxLines: 2,
              align: TextAlign.center,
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

/// A small step button, for the minus and plus beside a value.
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
/// sliding across and the track taking its color in the same 200 ms.
class Toggle extends StatelessWidget {
  const Toggle(this.on, this.label, this.onChange, {super.key});

  final bool on;
  final String label;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final knobOn = contrast(Shades.white, p.accent) < 2
        ? p.onAccent
        : Shades.white;
    return TweenAnimationBuilder(
      tween: Tween<double>(end: on ? 1 : 0),
      duration: Motion.of(context, Motion.toggle),
      curve: Motion.standard,
      builder: (context, t, _) => Pressable(
        onTap: () => onChange(!on),
        shape: _stadium,
        fill: Color.lerp(p.fillPressed, p.accent, t)!,
        label: label,
        role: PressRole.toggle,
        toggled: on,
        child: SizedBox.fromSize(
          size: Sizes.toggle,
          child: Stack(
            children: [
              Positioned(
                left: lerpDouble(
                  Sizes.knobInset,
                  Sizes.toggle.width - Sizes.knob - Sizes.knobInset,
                  t,
                ),
                top: Sizes.knobInset,
                width: Sizes.knob,
                height: Sizes.knob,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: Color.lerp(Shades.white, knobOn, t),
                    shape: _circle,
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
