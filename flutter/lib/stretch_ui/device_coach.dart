import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../stretch/stretch_coach.dart';
import '../stretch/stretch_schedule.dart';

/// The phone's [StretchCoach]: the on-device voice at media volume, ducking
/// music while it speaks, a system click for a tone, and a light tap for
/// each cue.
final class DeviceCoach implements StretchCoach {
  DeviceCoach({required this.sound, required this.haptics})
    : _tts = sound ? (FlutterTts()..setAudioAttributesForNavigation()) : null;

  final bool sound;
  final bool haptics;
  final FlutterTts? _tts;

  @override
  void play(Cue cue) {
    if (haptics) {
      cue.words == null
          ? HapticFeedback.selectionClick()
          : HapticFeedback.lightImpact();
    }
    if (!sound) return;
    switch (cue.words) {
      case null:
        SystemSound.play(SystemSoundType.click);
      case final words:
        _tts?.speak(words, focus: true);
    }
  }

  @override
  void hush() => _tts?.stop();

  @override
  void close() => hush();
}
