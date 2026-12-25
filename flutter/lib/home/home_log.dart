import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/stats.dart';
import '../stretch/stretch_coach.dart';
import '../ui/components.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../workout/format.dart';
import 'hold_timer.dart';
import 'train_at_home.dart';

/// Train at home's Log sheet for [move]: the fields that fit it,
/// sets and reps, or seconds for a hold, each side's for a one-sided move,
/// every one empty with its suggestion greyed in it. A field left empty logs
/// its suggestion, the right side the left's; [onLog] gets the sets and
/// each side's count. A hold also offers its [HoldTimer], voiced by [coach],
/// whose seconds held log as one set; its Cancel comes back here, and
/// [running] going false stops it.
class HomeLog extends StatefulWidget {
  const HomeLog({
    super.key,
    required this.state,
    required this.move,
    required this.coach,
    required this.running,
    required this.onLog,
  });

  final AppState state;
  final HomeMove move;
  final StretchCoach Function() coach;
  final bool running;
  final void Function(int sets, int count, int? right) onLog;

  @override
  State<HomeLog> createState() => _HomeLogState();
}

class _HomeLogState extends State<HomeLog> {
  var _sets = '';
  var _left = '';
  var _right = '';
  var _timing = false;

  static String _digits(String s, int n) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > n ? d.substring(0, n) : d;
  }

  static int? _read(String s, int fallback, Range r) =>
      switch (s.isEmpty ? fallback : int.tryParse(s)) {
        final n? when n >= r.first && n <= r.last => n,
        _ => null,
      };

  Widget _row(String label, List<Widget> fields) => GroupRow(
    first: false,
    children: [
      Expanded(
        child: BesideOrUnder(
          lead: Txt(label, TextStyles.body),
          trail: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: fields,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final m = widget.move;
    final b = widget.state.builtins;
    final name = widget.state.name(m.id);
    final hold = b.hold(m.id);
    final oneSided = b.oneSided(m.id);
    final counts = hold ? Commands.quickSeconds : Commands.quickReps;
    final sets = _read(_sets, m.sets, Commands.quickSets);
    final left = _read(_left, m.reps, counts);
    final right = oneSided ? _read(_right, left ?? m.reps, counts) : null;
    final logged = switch ((sets, left, right)) {
      (final s?, final l?, final r) when !oneSided || r != null => (s, l, r),
      _ => null,
    };
    if (_timing) {
      return HoldTimer(
        name: name,
        seconds: left ?? m.reps,
        oneSided: oneSided,
        coach: widget.coach,
        running: widget.running,
        onCancel: () => setState(() => _timing = false),
        onHeld: (l, r) => widget.onLog(1, l, r),
      );
    }
    final unit = hold ? 'Seconds' : 'Reps';
    WheelRange wheel(int start) =>
        WheelRange(counts.first, counts.last, start: start);
    final log = PillButton(
      switch (logged) {
        (final s, final l, final r) =>
          'Log $s × ${repsDrawn(repsText(l, l, r, hold))}',
        null => 'Log',
      },
      () {
        if (logged case (final s, final l, final r)) widget.onLog(s, l, r);
      },
      primary: true,
      enabled: logged != null,
      writes: true,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(name, body: m.muscle.label),
        const SizedBox(height: Space.lg),
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                Expanded(
                  child: BesideOrUnder(
                    lead: Txt('Sets', TextStyles.body),
                    trail: NumberField(
                      _sets,
                      (v) => setState(() => _sets = _digits(v, 2)),
                      label: 'Sets',
                      placeholder: '${m.sets}',
                      wheel: WheelRange(
                        Commands.quickSets.first,
                        Commands.quickSets.last,
                        start: m.sets,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (oneSided)
              _row(unit, [
                NumberField(
                  _left,
                  (v) => setState(() => _left = _digits(v, 3)),
                  label: 'Left ${unit.toLowerCase()}',
                  placeholder: '${m.reps}',
                  wheel: wheel(m.reps),
                  mark: 'L',
                ),
                NumberField(
                  _right,
                  (v) => setState(() => _right = _digits(v, 3)),
                  label: 'Right ${unit.toLowerCase()}',
                  placeholder: _left.isEmpty ? '${m.reps}' : _left,
                  wheel: wheel(left ?? m.reps),
                  mark: 'R',
                ),
              ])
            else
              _row(unit, [
                NumberField(
                  _left,
                  (v) => setState(() => _left = _digits(v, 3)),
                  label: unit,
                  placeholder: '${m.reps}',
                  wheel: wheel(m.reps),
                ),
              ]),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (hold)
          TwoUp(
            fit: TwoUpFit.halvesOrStacked,
            gap: Space.md,
            children: [
              PillButton(
                'Timer',
                () => setState(() => _timing = true),
                onSurface: true,
              ),
              log,
            ],
          )
        else
          log,
      ],
    );
  }
}
