import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../engine/program.dart';
import '../log/app_state.dart';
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

/// The main lifts [state]'s program does, in [Lift] order.
List<Lift> programLifts(AppState state) => [
  for (final lift in Lift.values)
    if (state.program.days.any(
      (d) => d.slots.any((slot) => slot.ex == lift.id),
    ))
      lift,
];

/// The 5RMs typed for [lifts] that parse; null while one typed does not.
Map<Lift, int>? typedFiveRms(Map<Lift, String> values, List<Lift> lifts) {
  final parsed = parseFiveRms(values);
  final typed = <Lift, int>{};
  for (final lift in lifts) {
    if ((values[lift] ?? '').isEmpty) continue;
    final rm = parsed[lift];
    if (rm == null) return null;
    typed[lift] = rm;
  }
  return typed;
}

/// Shown under the 5RM rows while one typed does not parse.
const fiveRmRange = 'A 5RM is 20 to 1500 lb.';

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
      state.started ? const [] : Commands.startProgram(state, fiveRm),
    );
    done?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.model.state;
    final typed = typedFiveRms(_values, programLifts(state));
    final message = widget.model.notice;
    final program = state.program;
    return PageFrame(
      bottom: BottomBar(
        children: [
          if (hasSyncFolder) PillButton('Restore log', widget.model.restore),
          PillButton(
            'Start program',
            () => _start(typed ?? const {}),
            primary: true,
            enabled: typed != null,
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
          state: state,
          onChanged: (lift, v) => setState(() => _values[lift] = v),
        ),
        if (message != null)
          GroupFooter(message, color: p.red)
        else if (typed == null)
          const GroupFooter(fiveRmRange)
        else
          const GroupFooter(
            'Leave them empty to start light: the empty bar, 95 lb on the '
            'deadlift. The program adds weight as you go.',
          ),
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

/// A recent 5-rep max typed for each main lift [state]'s program does, each
/// row showing what the program starts that lift at, the weights Start
/// writes ([Commands.fromFiveRm]).
class FiveRmRows extends StatelessWidget {
  const FiveRmRows({
    super.key,
    required this.values,
    required this.state,
    required this.onChanged,
  });

  final Map<Lift, String> values;
  final AppState state;
  final void Function(Lift lift, String value) onChanged;

  static String _label(Exercise ex) => switch (ex.tier) {
    Tier.t1 || Tier.t2 => ex.tier.label,
    _ when ex.plan != null => '${ex.scheme.display} at',
    _ => 'Week 1 at',
  };

  String _starts(Lift lift, int rm) {
    final seen = <(String, Tier, String?)>{};
    return [
      for (final day in state.program.days)
        for (final ex in state.exercisesOf(day))
          if (ex.id == lift.id && seen.add((ex.id, ex.tier, ex.stateKey)))
            '${_label(ex)} ${lb(Commands.fromFiveRm(ex, rm))}',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final parsed = parseFiveRms(values);
    final lifts = programLifts(state);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    final twoLines = line(TextStyles.headline) + line(TextStyles.footnote);
    return Group(
      children: [
        for (final (i, lift) in lifts.indexed)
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
                          _starts(lift, rm),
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
                last: i == lifts.length - 1,
              ),
              Txt(' lb', TextStyles.body, color: p.fg2),
            ],
          ),
      ],
    );
  }
}
