import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// Opens [content] in the page's sheet, or closes it for null.
typedef ShowSheet = void Function(WidgetBuilder? content);

/// A page under one [Sheet]: [builder] lays the page out and opens sheets
/// through its [ShowSheet]. The sheet keeps its last content while it
/// leaves.
class SheetHost extends StatefulWidget {
  const SheetHost({super.key, required this.builder});

  final Widget Function(BuildContext context, ShowSheet show) builder;

  @override
  State<SheetHost> createState() => _SheetHostState();
}

class _SheetHostState extends State<SheetHost> {
  WidgetBuilder? _open;
  WidgetBuilder? _shown;

  void _show(WidgetBuilder? content) => setState(() {
    _open = content;
    if (content != null) _shown = content;
  });

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: widget.builder(context, _show)),
      Positioned.fill(
        child: Sheet(
          visible: _open != null,
          onDismiss: () => _show(null),
          children: [
            if (_shown case final s?)
              IgnorePointer(
                ignoring: _open == null,
                child: Builder(builder: s),
              ),
          ],
        ),
      ),
    ],
  );
}

/// The navigation row's Edit, which reads Done while editing.
class EditButton extends StatelessWidget {
  const EditButton(this.editing, this.onTap, {super.key});

  final bool editing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm),
        child: Center(
          widthFactor: 1,
          child: Txt(
            editing ? 'Done' : 'Edit',
            editing ? TextStyles.headline : TextStyles.body,
            color: RepsilonTheme.of(context).accent,
          ),
        ),
      ),
    ),
  );
}

/// A row opening a page: [title], [value] at the end, a chevron.
class PageRow extends StatelessWidget {
  const PageRow(
    this.title,
    this.onTap, {
    super.key,
    required this.first,
    this.value,
    this.valueColor,
  });

  final String title;
  final VoidCallback onTap;
  final bool first;
  final String? value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: switch (value) {
            null || '' => Txt(title, TextStyles.body),
            final v => BesideOrUnder(
              lead: Txt(title, TextStyles.body),
              trail: Txt(
                v,
                TextStyles.body,
                color: valueColor ?? p.fg2,
                align: TextAlign.end,
              ),
            ),
          },
        ),
        const SizedBox(width: Space.xs),
        GlyphIcon(Glyph.chevronRight, color: p.fg3),
      ],
    );
  }
}

/// A row of [text] in the accent, or red when [danger].
class ActionRow extends StatelessWidget {
  const ActionRow(
    this.text,
    this.onTap, {
    super.key,
    required this.first,
    this.danger = false,
    this.under = const [],
  });

  final String text;
  final VoidCallback onTap;
  final bool first;
  final bool danger;
  final List<Widget> under;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(text, TextStyles.body, color: danger ? p.red : p.accent),
              ...under,
            ],
          ),
        ),
      ],
    );
  }
}

/// A row with a check on the [on] one of its kind.
class CheckRow extends StatelessWidget {
  const CheckRow(
    this.text,
    this.on,
    this.onTap, {
    super.key,
    required this.first,
    this.detail,
  });

  final String text;
  final bool on;
  final VoidCallback onTap;
  final bool first;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(text, TextStyles.body),
              if (detail case final d?)
                Txt(d, TextStyles.footnote, color: p.fg2),
            ],
          ),
        ),
        if (on) GlyphIcon(Glyph.check, color: p.accent),
      ],
    );
  }
}

class ToggleRow extends StatelessWidget {
  const ToggleRow(
    this.label,
    this.on,
    this.onChange, {
    super.key,
    required this.first,
    String? spoken,
  }) : spoken = spoken ?? label;

  final String label;
  final bool on;
  final ValueChanged<bool> onChange;
  final bool first;
  final String spoken;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: first,
    children: [
      Expanded(child: Txt(label, TextStyles.body)),
      const SizedBox(width: Space.sm),
      Toggle(on, spoken, onChange),
    ],
  );
}

/// A setting stepper: [label], then minus and plus around [value], which
/// is centered at [valueWidth] or wider. Where the label and the stepper do
/// not fit side by side, the stepper goes under the label, at the end.
class StepRow extends StatelessWidget {
  const StepRow(
    this.label,
    this.value, {
    super.key,
    required this.first,
    required this.valueWidth,
    required this.less,
    required this.more,
    required this.onLess,
    required this.onMore,
  });

  final String label;
  final String value;
  final bool first;
  final double valueWidth;
  final String less;
  final String more;
  final VoidCallback onLess;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final style = TextStyles.tabularOf(TextStyles.body);
    final shown = math.max(
      valueWidth,
      textWidth(context, value, style) + Space.sm * 2,
    );
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MiniStep(Glyph.minus, less, onLess),
        SizedBox(
          width: shown,
          child: Txt(value, style, maxLines: 1, align: TextAlign.center),
        ),
        MiniStep(Glyph.plus, more, onMore),
      ],
    );
    final text = Txt(label, TextStyles.body, maxLines: 2);
    return GroupRow(
      first: first,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final room =
                  box.maxWidth - shown - Sizes.tapTarget * 2 - Space.sm - 1;
              final laid = TextPainter(
                text: TextSpan(text: label, style: TextStyles.body),
                textDirection: TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 2,
              )..layout(maxWidth: math.max(room, 0));
              final fits =
                  room > 0 &&
                  !laid.didExceedMaxLines &&
                  label
                      .split(' ')
                      .every(
                        (w) => textWidth(context, w, TextStyles.body) <= room,
                      );
              laid.dispose();
              return fits
                  ? Row(
                      children: [
                        Expanded(child: text),
                        const SizedBox(width: Space.sm),
                        stepper,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: Space.sm,
                      children: [
                        text,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: stepper,
                        ),
                      ],
                    );
            },
          ),
        ),
      ],
    );
  }
}

/// A reminder's time in the accent; a tap opens the time picker.
class TimeRow extends StatelessWidget {
  const TimeRow(this.label, this.minutes, this.onTap, {super.key});

  final String label;
  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: false,
    onTap: onTap,
    children: [
      Expanded(child: Txt(label, TextStyles.body)),
      const SizedBox(width: Space.sm),
      Txt(
        Fmt.clockTime(minutes ~/ 60, minutes % 60),
        TextStyles.tabularOf(TextStyles.body),
        color: RepsilonTheme.of(context).accent,
      ),
    ],
  );
}

/// Every preset program, each with its days and how it progresses, a check
/// on [selected].
class ProgramPicker extends StatelessWidget {
  const ProgramPicker(this.selected, this.onSelect, {super.key});

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      for (final (i, prog) in Programs.all.indexed)
        CheckRow(
          prog.name,
          prog.id == selected,
          () => onSelect(prog.id),
          first: i == 0,
          detail:
              '${prog.days.length} days · '
              '${prog.gzclp ? 'T1, T2, T3 progression' : '3-week cycle'}',
        ),
    ],
  );
}

/// "N days · 3-week cycle" for a split.
String splitDetail(Program split) =>
    '${plural(split.days.length, 'day').replaceAll(nb, ' ')} · 3-week cycle';
