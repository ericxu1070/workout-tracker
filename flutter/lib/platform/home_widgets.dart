import 'package:flutter/services.dart';

import '../account/gym_pass.dart';

const widgetsChannel = MethodChannel('dev.gzclp.tracker/widgets');

/// Hands [pass]'s module grid to the gym pass widgets (`PassWidgets.kt`),
/// which read the gym and the number from the pass file and redraw; null
/// clears them, as does a number its format cannot draw (ADR 56).
Future<void> showPassOnWidgets(
  GymPass? pass, [
  MethodChannel channel = widgetsChannel,
]) => channel.invokeMethod('pass', switch (pass) {
  (:final number, :final format, gym: _) when format.fits(number) => {
    'number': number,
    'format': format.name,
    ...switch (format.modules(number)) {
      (:final cols, :final rows, :final cell, :final bits) => {
        'cols': cols,
        'rows': rows,
        'cell': cell,
        'bits': bits,
      },
    },
  },
  _ => null,
});
