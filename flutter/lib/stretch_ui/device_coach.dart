import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../stretch/stretch_coach.dart';
import '../stretch/stretch_schedule.dart';
import '../stretch/voice_pick.dart';

/// The phone's [StretchCoach]: the on-device voice at media volume, ducking
/// music while it speaks, a system click for a tone, and a light tap for
/// each cue. Once per app run it moves to Google's speech engine when it is
/// installed and picks the engine's best offline English voice ([pickVoice]),
/// speaking in the default voice until then (ADR 48).
final class DeviceCoach implements StretchCoach {
  DeviceCoach({required this.sound, required this.haptics})
    : _tts = sound ? (FlutterTts()..setAudioAttributesForNavigation()) : null {
    if (_tts case final tts?) _voice ??= _useBestVoice(tts).onError((_, _) {});
  }

  static const google = 'com.google.android.tts';
  static const engineStart = Duration(seconds: 3);
  static Future<void>? _voice;

  @visibleForTesting
  static void forgetVoice() => _voice = null;

  static Future<void> _useBestVoice(FlutterTts tts) async {
    final (engines, fallback) = await (
      tts.getEngines,
      tts.getDefaultEngine,
    ).wait;
    if (engines is List &&
        engines.contains(google) &&
        fallback != google &&
        !await _switchTo(tts, google) &&
        fallback is String) {
      await _switchTo(tts, fallback);
    }
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    if (pickVoice(await tts.getVoices, locale.toLanguageTag()) case final v?) {
      await tts.setVoice({'name': v.name, 'locale': v.locale});
    }
  }

  static Future<bool> _switchTo(FlutterTts tts, String engine) async {
    final started = tts.setEngine(engine);
    unawaited(tts.setAudioAttributesForNavigation());
    try {
      await started.timeout(engineStart);
      return true;
    } on Object {
      return false;
    }
  }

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
