import 'package:flutter/widgets.dart';

import '../engine/program.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import '../workout/format.dart';

/// Each lift's typed 5-rep max when it is one, a whole number of pounds from
/// 20 to 1500; null where it is missing or out of range.
Map<Lift, int?> parseFiveRms(Map<Lift, String> values) => {
  for (final lift in Lift.values)
    lift: switch (int.tryParse(values[lift] ?? '')) {
      final v? when v >= 20 && v <= maxLb => v,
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
                wheel: const WheelRange(20, maxLb, step: 5, near: 135),
              ),
              Txt(' lb', TextStyles.body, color: p.fg2),
            ],
          ),
      ],
    );
  }
}
