import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Every haptic the app plays, each Flutter's own of the same name, and
/// none while the Haptics setting is off. Nothing else in `lib` may call
/// `HapticFeedback` (`test/ui/haptics_test.dart`).
abstract final class Haptics {
  static bool on = true;

  static void lightImpact() => _play(HapticFeedback.lightImpact);
  static void mediumImpact() => _play(HapticFeedback.mediumImpact);
  static void heavyImpact() => _play(HapticFeedback.heavyImpact);
  static void selectionClick() => _play(HapticFeedback.selectionClick);
  static void vibrate() => _play(HapticFeedback.vibrate);

  /// A click heavier than [mediumImpact]: Android's `LONG_PRESS` through
  /// [HapticFeedback.vibrate], and iOS's heavy impact, as `vibrate` there
  /// is the long system buzz (ADR 49).
  static void heavyClick() => _play(
    defaultTargetPlatform == TargetPlatform.iOS
        ? HapticFeedback.heavyImpact
        : HapticFeedback.vibrate,
  );

  static void _play(Future<void> Function() haptic) {
    if (on) haptic();
  }
}
