import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'format.dart';

/// Whether text is set above 130%, where rows stack.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// A workout screen's top: Back when it was pushed, else room above the
/// title.
Widget workoutTop(VoidCallback? onBack) => switch (onBack) {
  final back? => NavRow(onBack: back),
  null => const SizedBox(height: Space.xxl),
};

/// A workout screen: [children] scrolling under the status bar, which fades
/// them out ([StatusEdge]), [bottom] pinned under them, and [overlay] just
/// above it, taking its own room.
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
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: Padding(
        padding: EdgeInsets.only(
          left: inset.left,
          right: inset.right,
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: PageFrame(
            top: const StatusEdge(),
            eager: true,
            bottom: overlay == null && bottom == null
                ? null
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [?overlay, ?bottom],
                  ),
            children: children,
          ),
        ),
      ),
    );
  }
}

const recentEasy = 'Recent sets were easy.';

/// A weight offered instead of the planned one: [text] and a button that
/// takes it, under the text above 130% text.
class Suggestion extends StatelessWidget {
  const Suggestion(this.weight, this.onUse, {super.key, required this.text});

  final String text;
  final int weight;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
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
