import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, SemanticsRole;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'haptics.dart';
import 'icons.dart';
import 'sheets.dart' show sheetCloses;
import 'theme.dart';
import 'thumb.dart';

part 'components/pressable.dart';
part 'components/buttons.dart';
part 'components/chips.dart';
part 'components/groups.dart';
part 'components/tiles.dart';
part 'components/disclosure.dart';
part 'components/tab_bar.dart';
part 'components/bottom_bar.dart';
part 'components/undo_bar.dart';
part 'components/page_frame.dart';
part 'components/fields.dart';
part 'components/edit_rows.dart';
part 'components/routes.dart';
part 'components/swipe_to_delete.dart';
part 'components/tag.dart';

/// Text in a [TextStyles] style, in [color] or the palette's fg; [fixed]
/// keeps it at its 100% size whatever the text scale, for big display digits.
class Txt extends StatelessWidget {
  const Txt(
    this.text,
    this.style, {
    super.key,
    this.color,
    this.maxLines,
    this.align,
    this.fixed = false,
  });

  final String text;
  final TextStyle style;
  final Color? color;
  final int? maxLines;
  final TextAlign? align;
  final bool fixed;

  @override
  Widget build(BuildContext context) {
    if (style == TextStyles.largeTitle) _reportTitle(context, text);
    return Text(
      text,
      style: style.copyWith(color: color ?? RepsilonTheme.of(context).fg),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: align,
      textScaler: fixed ? TextScaler.noScaling : null,
      textHeightBehavior: TextStyles.trim,
    );
  }
}

const _stadium = StadiumBorder();
const _circle = CircleBorder();
const _rounded = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(Radii.md)),
);
const _card = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(Radii.xl)),
);
