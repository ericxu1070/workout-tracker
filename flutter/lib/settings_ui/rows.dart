import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../log/builtins.dart';
import '../log/muscles.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// Opens [content] in the page's sheet, or closes it for null.
typedef ShowSheet = void Function(WidgetBuilder? content);

/// What a [SheetHost] holds: the sheet open, if any, and the content shown,
/// which stays while the sheet leaves.
typedef SheetSlot<T> = ({T? open, T? shown});

/// [slot] with [content] opened in it, or its sheet closed for null.
SheetSlot<T> showInSlot<T>(SheetSlot<T> slot, T? content) =>
    (open: content, shown: content ?? slot.shown);

/// A page under one [Sheet]: [builder] lays the page out and opens sheets
/// through its [ShowSheet], which closes the page's keyboard. The sheet keeps
/// its last content while it leaves. [onOpen] hears each time it opens or closes.
class SheetHost extends StatefulWidget {
  const SheetHost({super.key, required this.builder, this.onOpen});

  final Widget Function(BuildContext context, ShowSheet show) builder;
  final ValueChanged<bool>? onOpen;

  @override
  State<SheetHost> createState() => _SheetHostState();
}

class _SheetHostState extends State<SheetHost> {
  SheetSlot<WidgetBuilder> _slot = (open: null, shown: null);

  void _show(WidgetBuilder? content) {
    if (content != null) FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _slot = showInSlot(_slot, content));
    widget.onOpen?.call(content != null);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: widget.builder(context, _show)),
      Positioned.fill(
        child: Sheet(
          visible: _slot.open != null,
          onDismiss: () => _show(null),
          children: [
            if (_slot.shown case final s?)
              IgnorePointer(
                ignoring: _slot.open == null,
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
    this.glyph,
  });

  final String title;
  final VoidCallback onTap;
  final bool first;
  final String? value;
  final Color? valueColor;
  final Glyph? glyph;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      glyph: glyph,
      children: [
        Expanded(
          child: switch (value) {
            null || '' => FitTxt(title, TextStyles.body),
            final v => LayoutBuilder(
              builder: (context, box) => BesideOrUnder(
                lead: Padding(
                  padding: const EdgeInsetsDirectional.only(end: Space.sm),
                  child: Txt(
                    title,
                    fitWords(
                      context,
                      title,
                      TextStyles.body,
                      box.maxWidth - Space.sm,
                    ),
                  ),
                ),
                trail: Txt(
                  v,
                  TextStyles.body,
                  color: valueColor ?? p.fg2,
                  align: TextAlign.end,
                ),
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
    this.picture,
    this.lead,
    this.inset,
    this.trailing = const [],
  });

  final String text;
  final bool on;
  final VoidCallback onTap;
  final bool first;
  final String? detail;

  /// Shown before [detail] on its line, or above it where both do not fit.
  final Widget? picture;

  /// Shown before the text, which with [inset] starts after it.
  final Widget? lead;
  final double? inset;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final detailText = switch (detail) {
      final d? => Txt(d, TextStyles.footnote, color: p.fg2),
      null => null,
    };
    return GroupRow(
      first: first,
      onTap: onTap,
      inset: inset,
      children: [
        if (lead case final l?) ...[l, const SizedBox(width: Space.sm)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(text, TextStyles.body),
              if (picture case final pic?)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs),
                  child: Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [pic, ?detailText],
                  ),
                )
              else
                ?detailText,
            ],
          ),
        ),
        if (on) GlyphIcon(Glyph.check, color: p.accent),
        ...trailing,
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
    this.glyph,
  }) : spoken = spoken ?? label;

  final String label;
  final bool on;
  final ValueChanged<bool> onChange;
  final bool first;
  final String spoken;
  final Glyph? glyph;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: first,
    glyph: glyph,
    children: [
      Expanded(child: FitTxt(label, TextStyles.body)),
      const SizedBox(width: Space.sm),
      Toggle(on, spoken, onChange),
    ],
  );
}

/// A setting stepper: [label], then minus and plus around [value], which
/// is centered at [valueWidth] or wider. Where the label does not fit on one
/// line beside the stepper, or one of the [alike] rows' labels would not,
/// the stepper goes under the label, at the end, so those rows match. A
/// [glyph] leads the label in gray; a stepper under it spans the row.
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
    this.alike = const [],
    this.glyph,
    this.tag,
  });

  final String label;
  final String value;
  final String? tag;
  final bool first;
  final double valueWidth;
  final String less;
  final String more;
  final VoidCallback onLess;
  final VoidCallback onMore;
  final List<String> alike;
  final Glyph? glyph;

  @override
  Widget build(BuildContext context) {
    final lead = glyph == null ? 0.0 : Sizes.icon + Space.sm;
    final named = switch (glyph) {
      null => FitTxt(label, TextStyles.body),
      final g => Row(
        spacing: Space.sm,
        children: [
          GlyphIcon(g, color: RepsilonTheme.of(context).fg2),
          Expanded(child: FitTxt(label, TextStyles.body)),
        ],
      ),
    };
    final text = _tagged(named, tag);
    return GroupRow(
      first: first,
      inset: Space.lg + lead,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              const steps = Sizes.tapTarget * 2;
              final style = fitLabels(
                context,
                [value],
                TextStyles.tabularOf(TextStyles.body),
                box.maxWidth - steps - Space.sm * 2,
              );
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
                    child: Txt(
                      value,
                      style,
                      maxLines: 1,
                      align: TextAlign.center,
                    ),
                  ),
                  MiniStep(Glyph.plus, more, onMore),
                ],
              );
              final room = box.maxWidth - lead - shown - steps - Space.sm - 1;
              final fits = [
                label,
                ...alike,
                ?tag,
              ].every((l) => textWidth(context, l, TextStyles.body) <= room);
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

/// [child] with [tag], a learned value, in a tag under it.
Widget _tagged(Widget child, String? tag) => tag == null
    ? child
    : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.xs,
        children: [child, Tag(tag)],
      );

/// A reminder's time in the accent; a tap opens the time picker.
class TimeRow extends StatelessWidget {
  const TimeRow(this.label, this.minutes, this.onTap, {super.key, this.tag});

  final String label;
  final int minutes;
  final VoidCallback onTap;
  final String? tag;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: false,
    onTap: onTap,
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) => BesideOrUnder(
            lead: _tagged(
              Txt(
                label,
                fitWords(context, label, TextStyles.body, box.maxWidth),
              ),
              tag,
            ),
            trail: Txt(
              Fmt.clockTime(minutes ~/ 60, minutes % 60),
              TextStyles.tabularOf(TextStyles.body),
              color: RepsilonTheme.of(context).accent,
            ),
          ),
        ),
      ),
    ],
  );
}

/// The programs [presets], each with its days, a check on [selected].
class ProgramPicker extends StatelessWidget {
  const ProgramPicker(this.presets, this.selected, this.onSelect, {super.key});

  final List<Program> presets;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      for (final (i, prog) in presets.indexed)
        CheckRow(
          prog.name,
          prog.id == selected,
          () => onSelect(prog.id),
          first: i == 0,
          picture: DayStrip(prog),
        ),
    ],
  );
}

/// What a program day trains, by the primary muscles of all its lifts: the
/// trunk counts for neither half, so a deadlift is a lower-body lift.
enum DayFocus {
  upper('upper body', Glyph.bodyUpper),
  lower('lower body', Glyph.bodyLower),
  full('full body', Glyph.body);

  const DayFocus(this.label, this.glyph);

  final String label;
  final Glyph glyph;

  static const _lower = {
    Muscle.glutes,
    Muscle.quads,
    Muscle.hamstrings,
    Muscle.adductors,
    Muscle.calves,
  };
  static const _trunk = {Muscle.abs, Muscle.obliques, Muscle.lowerBack};

  static DayFocus of(ProgramDay day, [Builtins builtins = const Builtins()]) =>
      known(day, builtins) ?? full;

  /// Null when no lift of [day] has muscles [builtins] knows.
  static DayFocus? known(
    ProgramDay day, [
    Builtins builtins = const Builtins(),
  ]) {
    final all = {
      for (final s in day.slots) ...?builtins.targets(s.ex)?.primary,
    };
    if (all.isEmpty) return null;
    final muscles = all.difference(_trunk);
    final legs = muscles.where(_lower.contains).length;
    return switch ((legs, muscles.length - legs)) {
      (0, > 0) => upper,
      (> 0, 0) => lower,
      _ => full,
    };
  }
}

/// The figures a program of [days] workouts shows at [perWeek] a week:
/// each workout of its cycle once, then the cycle continued, [continued],
/// to the end of the week it ends in. A week ends after every [perWeek].
List<({int day, bool continued})> cycleFigures(int days, int perWeek) => [
  for (var i = 0; i < (days + perWeek - 1) ~/ perWeek * perWeek; i++)
    (day: i % days, continued: i >= days),
];

/// [program]'s cycle at [perWeek] workouts a week ([cycleFigures]), a figure
/// a workout, the half each trains in the accent, a light line between
/// weeks and the cycle's continuation greyed; a workout with no lift whose
/// muscles are known stays plain. A custom program's lifts resolve through
/// its log's [builtins].
class DayStrip extends StatelessWidget {
  const DayStrip(
    this.program, {
    super.key,
    this.perWeek,
    this.builtins = const Builtins(),
  });

  final Program program;
  final int? perWeek;
  final Builtins builtins;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final days = [
      for (final d in program.days) (d, DayFocus.known(d, builtins)),
    ];
    final week = perWeek ?? program.workoutsAWeek;
    String said(ProgramDay d, DayFocus? f) =>
        f?.label ?? (d.slots.isEmpty ? 'no exercises' : 'muscles not known');
    Widget figure(DayFocus? f, bool continued) => Opacity(
      opacity: continued ? Motion.disabledOpacity : 1,
      child: Stack(
        children: [
          GlyphIcon(Glyph.body, color: p.muscle, size: Sizes.tabIcon),
          if (f != null)
            GlyphIcon(
              f.glyph,
              color: continued ? p.fg3 : p.accent,
              size: Sizes.tabIcon,
            ),
        ],
      ),
    );
    final figures = cycleFigures(days.length, week);
    return Semantics(
      label:
          '${plural(days.length, 'workout').replaceAll(nb, ' ')}: '
          '${days.map((d) => said(d.$1, d.$2)).join(', ')}, '
          '${plural(week, 'workout').replaceAll(nb, ' ')} a week',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (i, f) in figures.indexed) ...[
              if (i > 0 && i % week == 0)
                Container(
                  width: Sizes.hairline,
                  height: Sizes.tabIcon,
                  color: p.separator,
                ),
              figure(days[f.day].$2, f.continued),
            ],
          ],
        ),
      ),
    );
  }
}
