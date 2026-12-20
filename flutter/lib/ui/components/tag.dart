part of '../components.dart';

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
