import 'package:flutter/widgets.dart';

import '../remind/habit.dart';
import 'components.dart';
import 'sheets.dart';
import 'theme.dart';

/// Asks for a clock time, starting at the one given; null when dismissed.
typedef PickTime = Future<LocalTime?> Function(LocalTime initial);

/// The time sheet's route name.
const pickTimeName = 'pick time';

/// Asks for a clock time in a sheet.
Future<LocalTime?> pickTime(BuildContext context, LocalTime initial) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<LocalTime>(
        settings: const RouteSettings(name: pickTimeName),
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => _TimeSheet(initial),
      ),
    );

class _TimeSheet extends StatefulWidget {
  const _TimeSheet(this.initial);

  final LocalTime initial;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  /// Whether the phone's clock runs to 24, as it was when the sheet opened.
  late final _to24 = MediaQuery.alwaysUse24HourFormatOf(context);
  late var _hour = _to24
      ? _two(widget.initial.hour)
      : '${(widget.initial.hour + 11) % 12 + 1}';
  late var _minute = _two(widget.initial.minute);
  late var _pm = widget.initial.hour >= 12;
  bool _open = true;

  LocalTime? get _time => switch ((
    int.tryParse(_hour),
    int.tryParse(_minute),
  )) {
    (final h?, final m?) when _to24 && h < 24 && m < 60 => (hour: h, minute: m),
    (final h?, final m?) when !_to24 && h >= 1 && h <= 12 && m < 60 => (
      hour: h % 12 + (_pm ? 12 : 0),
      minute: m,
    ),
    _ => null,
  };

  static String _two(int n) => '$n'.padLeft(2, '0');

  Future<void> _close([LocalTime? time]) async {
    if (!_open) return;
    setState(() => _open = false);
    await Future<void>.delayed(Motion.of(context, Motion.sheetOut));
    if (mounted) Navigator.of(context).pop(time);
  }

  static String _digits(String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    return d.length > 2 ? d.substring(0, 2) : d;
  }

  @override
  Widget build(BuildContext context) => Sheet(
    visible: _open,
    onDismiss: _close,
    children: [
      const SheetTitle('Time'),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: Space.sm,
        children: [
          NumberField(
            _hour,
            (v) => setState(() => _hour = _digits(v)),
            label: 'Hour',
            style: TextStyles.title3,
            placeholder: '–',
            wheel: _to24
                ? const WheelRange(0, 23, start: 0, digits: 2)
                : const WheelRange(1, 12, start: 12),
          ),
          ExcludeSemantics(child: Txt(':', TextStyles.title3)),
          NumberField(
            _minute,
            (v) => setState(() => _minute = _digits(v)),
            label: 'Minute',
            style: TextStyles.title3,
            placeholder: '–',
            wheel: const WheelRange(0, 59, start: 0, digits: 2),
          ),
        ],
      ),
      if (!_to24)
        Segmented(
          const ['AM', 'PM'],
          _pm ? 1 : 0,
          (i) => setState(() => _pm = i == 1),
        ),
      PillPair(
        'Cancel',
        _close,
        'Done',
        () => _close(_time),
        enabled: _time != null,
      ),
    ],
  );
}
