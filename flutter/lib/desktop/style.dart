import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../ui/theme.dart' show Space, TextStyles, withAlpha;
import 'palette.dart';

/// The desktop's type ladder, sized for a pointer at arm's length.
enum Role {
  largeTitle(30, FontWeight.w700, -0.66),
  title1(24, FontWeight.w700, -0.46),
  title2(20, FontWeight.w600, -0.3),
  title3(17, FontWeight.w600, -0.17),
  headline(14, FontWeight.w600, -0.07),
  body(14, FontWeight.w400, 0),
  callout(13, FontWeight.w400, 0),
  footnote(12, FontWeight.w400, 0.06),
  caption(11, FontWeight.w400, 0.11);

  const Role(this.size, this.weight, this.spacing);
  final double size;
  final FontWeight weight;
  final double spacing;

  TextStyle style(Color color, {bool tabular = false, FontWeight? weight}) =>
      TextStyle(
        fontFamily: TextStyles.family,
        fontSize: size,
        fontWeight: weight ?? this.weight,
        letterSpacing: spacing,
        color: color,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      );
}

Color? _hex(String? v) => v == null || v.length != 7
    ? null
    : Color(0xFF000000 | int.parse(v.substring(1), radix: 16));

double _dist(Color a, Color b) => math.sqrt(
  math.pow(a.r - b.r, 2) + math.pow(a.g - b.g, 2) + math.pow(a.b - b.b, 2),
);

/// The palette in use, flat or glass, and the colors charts draw with.
final class Roles {
  Roles(this.theme, {required this.glass})
    : p = glass ? theme.glass : theme.flat;

  final DeskTheme theme;
  final bool glass;
  final DeskPalette p;

  Color get warning => _hex(theme.colors['yellow']) ?? const Color(0xFFFFD60A);
  Color get neutralMark => withAlpha(p.fg, 0.24);

  late final List<Color> liftHues = () {
    final pool = [
      for (final k in [
        'blue',
        'magenta',
        'cyan',
        'orange',
        'green',
        'yellow',
        'red',
      ])
        _hex(theme.colors[k]) ?? const Color(0xFF8E8E93),
    ];
    for (var gap = 0.3; gap >= 0; gap -= 0.05) {
      final picked = <Color>[];
      for (final h in pool) {
        if (_dist(h, p.bg) > gap &&
            _dist(h, p.accent) > gap / 2 &&
            picked.every((q) => _dist(q, h) > gap)) {
          picked.add(h);
        }
      }
      if (picked.length >= 4) return picked;
    }
    return pool;
  }();

  Color lift(String id) => switch (id) {
    'squat' || 'pull_up' || 'pistol_squat' => liftHues[0],
    'bench' || 'chin_up' || 'inverted_row' => liftHues[1],
    'deadlift' || 'dip' || 'muscle_up' => liftHues[2],
    'ohp' || 'push_up' => liftHues[3],
    _ => p.fg2,
  };

  TextStyle text(
    Role role, {
    Color? color,
    bool tabular = false,
    FontWeight? weight,
  }) => role.style(color ?? p.fg, tabular: tabular, weight: weight);
}

class Desk extends InheritedWidget {
  const Desk({super.key, required this.roles, required super.child});

  final Roles roles;

  static Roles of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Desk>()!.roles;

  @override
  bool updateShouldNotify(Desk old) => old.roles != roles;
}

/// One line of text in a [Role], cut with an ellipsis when it does not fit.
class DText extends StatelessWidget {
  const DText(
    this.text, {
    super.key,
    this.role = Role.body,
    this.color,
    this.tabular = false,
    this.weight,
    this.align,
    this.wrap = false,
  });

  final String text;
  final Role role;
  final Color? color;
  final bool tabular;
  final FontWeight? weight;
  final TextAlign? align;
  final bool wrap;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Desk.of(context)
        .text(role, color: color, tabular: tabular, weight: weight),
    textAlign: align,
    maxLines: wrap ? null : 1,
    softWrap: wrap,
    overflow: wrap ? null : TextOverflow.ellipsis,
  );
}

TextPainter paintText(String text, TextStyle style) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
  maxLines: 1,
)..layout();

const pageMargin = Space.x3;
const headerHeight = 16 + 36 + Space.x3;
