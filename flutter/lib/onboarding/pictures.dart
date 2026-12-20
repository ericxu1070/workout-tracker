import 'package:flutter/widgets.dart';

import '../form/worked.dart';
import '../form_ui/form_view.dart' show FormView;
import '../ui/theme.dart';
import 'onboarding.dart';

/// The setup's choice tiles' pictures (Eric 2026-12-17): a goal's figure,
/// a level's rising bars and a time's week, in the accent when [on].
abstract final class ChoicePicture {
  static Widget aim(Aim aim) => _Well(
    child: FormView(
      _moves[aim]!,
      still: 1,
      keep: true,
      focus: () => Worked.of(_moves[aim]!),
    ),
  );

  static const _moves = {
    Aim.stronger: 'squat',
    Aim.bigger: 'dumbbell_curl',
    Aim.leaner: 'jump_squat',
  };

  static Widget level(Level level, {required bool on}) => _Well(
    child: LayoutBuilder(
      builder: (context, box) {
        final p = RepsilonTheme.of(context);
        final step = box.maxHeight / 4;
        return Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: Space.sm,
            children: [
              for (final l in Level.values)
                _Mark(
                  width: Space.xl,
                  height: step * (l.index + 1),
                  color: l.index <= level.index
                      ? (on ? p.accent : p.fg2)
                      : p.fillPressed,
                ),
            ],
          ),
        );
      },
    ),
  );

  static Widget time(WeekTime time, {required bool on}) => _Well(
    child: Builder(
      builder: (context) {
        final p = RepsilonTheme.of(context);
        final ink = on ? p.accent : p.fg2;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: Space.xs,
          children: [
            for (var d = 0; d < 7; d++)
              _Mark(
                width: Space.md,
                height: Space.x4,
                color: d < time.fewest ? ink : p.fillPressed,
                edge: d >= time.fewest && d < time.most ? ink : null,
              ),
          ],
        );
      },
    ),
  );
}

class _Well extends StatelessWidget {
  const _Well({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: RepsilonTheme.of(context).fill, child: child);
}

class _Mark extends StatelessWidget {
  const _Mark({
    required this.width,
    required this.height,
    required this.color,
    this.edge,
  });

  final double width;
  final double height;
  final Color color;
  final Color? edge;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: ShapeDecoration(
      color: edge == null ? color : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xs),
        side: edge == null
            ? BorderSide.none
            : BorderSide(color: edge!, width: Sizes.glyphStroke),
      ),
    ),
  );
}
