import 'package:material_ui/material_ui.dart';

import '../remind/habit.dart';

/// Asks for a clock time, starting at the one given; null when dismissed.
typedef PickTime = Future<LocalTime?> Function(LocalTime initial);

/// The platform's Material time picker.
Future<LocalTime?> pickTime(BuildContext context, LocalTime initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
  );
  return t == null ? null : (hour: t.hour, minute: t.minute);
}
