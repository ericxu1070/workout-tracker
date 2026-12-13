import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'format.dart';

/// Whether text is set above 130%, where rows stack.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// A workout screen: [children] scrolling under the status bar, [bottom]
/// pinned under them, and [overlay] floating just above it.
class WorkoutPage extends StatelessWidget {
  const WorkoutPage({
    super.key,
    required this.children,
    this.bottom,
    this.overlay,
  });

  final List<Widget> children;
  final Widget? bottom;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      Space.lg,
                      MediaQuery.paddingOf(context).top,
                      Space.lg,
                      Space.x3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
                if (overlay case final o?)
                  Positioned(left: 0, right: 0, bottom: Space.sm, child: o),
              ],
            ),
          ),
          ?bottom,
        ],
      ),
    ),
  );
}

/// A heavier weight the recent sets support than the plan: a sentence and a
/// button that takes it, under the sentence above 130% text.
class Suggestion extends StatelessWidget {
  const Suggestion(this.weight, this.onUse, {super.key});

  final int weight;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    const text = 'Recent sets were easy.';
    final use = SmallPill('Use ${lb(weight)}', onUse);
    if (largeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: [
          Txt(text, TextStyles.footnote, color: p.fg2),
          use,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: Txt(text, TextStyles.footnote, color: p.fg2)),
        const SizedBox(width: Space.sm),
        use,
      ],
    );
  }
}
