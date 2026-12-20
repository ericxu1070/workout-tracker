import 'package:flutter/services.dart';

import '../account/gym_pass.dart';

const widgetsChannel = MethodChannel('dev.gzclp.tracker/widgets');

/// Hands each pass's module grid to the gym pass widgets and the lock
/// screen's pass (`PassWidgets.kt`), which read the passes themselves from
/// the pass file and redraw. A number its format cannot draw sends no grid
/// (ADR 56, ADR 72).
Future<void> showPassesOnWidgets(
  List<GymPass> passes, [
  MethodChannel channel = widgetsChannel,
]) => channel.invokeMethod('passes', [
  for (final (:number, :format, id: _, gym: _) in passes)
    if (format.fits(number))
      switch (format.modules(number)) {
        (:final cols, :final rows, :final cell, :final bits) => {
          'number': number,
          'format': format.name,
          'cols': cols,
          'rows': rows,
          'cell': cell,
          'bits': bits,
        },
      },
]);
