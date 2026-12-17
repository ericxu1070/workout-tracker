import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../engine/cycle.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/commands.dart';
import '../platform/features.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../workout/format.dart';
import 'rows.dart';

/// Each lift's typed 5-rep max when it is one, a whole number of pounds from
/// 20 to 1500; null where it is missing or out of range.
Map<Lift, int?> parseFiveRms(Map<Lift, String> values) => {
  for (final lift in Lift.values)
    lift: switch (int.tryParse(values[lift] ?? '')) {
      final v? when v >= 20 && v <= 1500 => v,
      _ => null,
    },
};

/// Starting weights, asked as the first workout starts: a recent 5RM for
/// each lift, shown while the log has no program start, then the program
/// already chosen, which a tap opens to change rather than asking it again
/// (ADR 78). Start program writes `Commands.setup`, or `Commands.setupLight`
/// with every 5RM left empty, then calls [onDone]; Restore log reads the
/// sync folder, where there is one.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.model, this.onBack, this.onDone});

  final AppModel model;
  final VoidCallback? onBack;
  final VoidCallback? onDone;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _values = <Lift, String>{};
  var _picking = false;

  Future<void> _start(Map<Lift, int> fiveRm) async {
    final model = widget.model;
    final done = widget.onDone;
    final state = model.state;
    await model.apply(
      state.started
          ? const []
          : fiveRm.isEmpty
          ? Commands.setupLight(state)
          : Commands.setup(fiveRm, state.programId),
    );
    done?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final parsed = parseFiveRms(_values);
    final ready = parsed.values.every((v) => v != null);
    final empty = _values.values.every((v) => v.isEmpty);
    final message = widget.model.notice;
    final program = widget.model.state.program;
    return PageFrame(
      bottom: BottomBar(
        children: [
          if (hasSyncFolder) PillButton('Restore log', widget.model.restore),
          PillButton(
            'Start program',
            () => _start({
              if (!empty)
                for (final MapEntry(:key, :value) in parsed.entries)
                  key: value!,
            }),
            primary: true,
            enabled: ready || empty,
            writes: true,
          ),
        ],
      ),
      children: [
        if (widget.onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Space.x4),
        Semantics(
          header: true,
          child: Txt('Starting weights', TextStyles.largeTitle),
        ),
        const SizedBox(height: Space.sm),
        Txt(
          'A recent 5RM for each lift, if you know it.',
          TextStyles.body,
          color: p.fg2,
        ),
        const SizedBox(height: Space.xxl),
        FiveRmRows(
          values: _values,
          program: program.id,
          onChanged: (lift, v) => setState(() => _values[lift] = v),
        ),
        if (message != null)
          GroupFooter(message, color: p.red)
        else if (empty)
          const GroupFooter(
            'Leave them empty to start light: the empty bar, 95 lb on the '
            'deadlift. The program adds weight as you go.',
          )
        else if (!ready)
          const GroupFooter('Enter all four 5RMs to start.'),
        const GroupHeader('Program'),
        Group(
          children: [
            GroupRow(
              first: true,
              onTap: () => setState(() => _picking = !_picking),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: Space.xs,
                    children: [
                      Txt(program.name, TextStyles.headline),
                      DayStrip(program),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _picking ? 0.5 : 0,
                  duration: Motion.of(context, Motion.chevron),
                  curve: Motion.easeOutQuart,
                  child: GlyphIcon(Glyph.chevronDown, color: p.accent),
                ),
              ],
            ),
          ],
        ),
        Disclosed(
          open: _picking,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: ProgramPicker(program.id, (id) {
              setState(() => _picking = false);
              unawaited(
                widget.model.apply(
                  Commands.chooseProgram(widget.model.state, id),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

/// A recent 5-rep max typed for each lift, each row showing what [program]
/// starts that lift at.
class FiveRmRows extends StatelessWidget {
  const FiveRmRows({
    super.key,
    required this.values,
    required this.program,
    required this.onChanged,
  });

  final Map<Lift, String> values;
  final String program;
  final void Function(Lift lift, String value) onChanged;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final parsed = parseFiveRms(values);
    final gzclp = Programs.of(program).gzclp;
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    final twoLines = line(TextStyles.headline) + line(TextStyles.footnote);
    return Group(
      children: [
        for (final (i, lift) in Lift.values.indexed)
          GroupRow(
            first: i == 0,
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: twoLines),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(lift.label, TextStyles.headline),
                      if (parsed[lift] case final rm?)
                        Txt(
                          gzclp
                              ? 'T1 ${lb(Progression.t1FromFiveRm(rm))} · '
                                    'T2 ${lb(Progression.t2FromFiveRm(rm))}'
                              : 'Week 1 at ${lb(Cycle.baseFromFiveRm(rm))}',
                          TextStyles.footnote,
                          color: p.fg2,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              NumberField(
                values[lift] ?? '',
                (v) {
                  final digits = v.replaceAll(RegExp('[^0-9.,]'), '');
                  onChanged(
                    lift,
                    digits.length > 4 ? digits.substring(0, 4) : digits,
                  );
                },
                label: '${lift.label} 5-rep max',
                placeholder: '5RM',
                last: i == Lift.values.length - 1,
              ),
              Txt(' lb', TextStyles.body, color: p.fg2),
            ],
          ),
      ],
    );
  }
}
