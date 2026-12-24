import 'package:material_ui/material_ui.dart';

import '../remind/habit.dart';
import 'theme.dart' show RepsilonTheme, TextStyles, over;

/// Asks for a clock time, starting at the one given; null when dismissed.
typedef PickTime = Future<LocalTime?> Function(LocalTime initial);

/// The Material time picker, in the app's palette.
Future<LocalTime?> pickTime(BuildContext context, LocalTime initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    builder: (context, child) {
      final p = RepsilonTheme.of(context);
      final picked = over(p.stepPill, p.elevated);
      return Theme(
        data: ThemeData(
          fontFamily: TextStyles.family,
          colorScheme: ColorScheme(
            brightness: p.dark ? Brightness.dark : Brightness.light,
            primary: p.accent,
            onPrimary: p.onAccent,
            primaryContainer: picked,
            onPrimaryContainer: p.fg,
            secondary: p.accent,
            onSecondary: p.onAccent,
            tertiaryContainer: picked,
            onTertiaryContainer: p.fg,
            error: p.red,
            onError: p.onRed,
            surface: p.elevated,
            onSurface: p.fg,
            onSurfaceVariant: p.fg2,
            surfaceContainerHigh: p.elevated,
            surfaceContainerHighest: over(p.fill, p.elevated),
            outline: p.fg3,
          ),
        ),
        child: child!,
      );
    },
  );
  return t == null ? null : (hour: t.hour, minute: t.minute);
}
