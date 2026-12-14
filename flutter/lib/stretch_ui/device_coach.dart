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
/// installed, keeping the last words cued until the engine has started (and
/// clicking for them meanwhile), and then picks the engine's best offline English voice ([pickVoice]) (ADR 48).
final class DeviceCoach implements StretchCoach {
  DeviceCoach({required this.sound, required this.haptics})
    : _tts = sound ? (FlutterTts()..setAudioAttributesForNavigation()) : null {
    if (_tts case final tts?) {
      final engine = _engine ??= _settleEngine(tts).onError((_, _) {});
      _voice ??= engine.then((_) => _pickVoice(tts)).onError((_, _) {});
      unawaited(engine.then((_) => _start(tts)));
    }
  }

  static const google = 'com.google.android.tts';
  static Future<void>? _engine;
  static Future<void>? _voice;

  @visibleForTesting
  static void forgetVoice() => _engine = _voice = null;

  static Future<void> _settleEngine(FlutterTts tts) async {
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
  }

  static Future<bool> _switchTo(FlutterTts tts, String engine) async {
    final started = tts.setEngine(engine);
    unawaited(tts.setAudioAttributesForNavigation());
    try {
      await started;
      return true;
    } on Object {
      return false;
    }
  }

  static Future<void> _pickVoice(FlutterTts tts) async {
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    if (pickVoice(await tts.getVoices, locale.toLanguageTag()) case final v?) {
      await tts.setVoice({'name': v.name, 'locale': v.locale});
    }
  }

  final bool sound;
  final bool haptics;
  final FlutterTts? _tts;
  var _ready = false;
  String? _waiting;

  void _start(FlutterTts tts) {
    _ready = true;
    if (_waiting case final words?) tts.speak(words, focus: true);
    _waiting = null;
  }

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
      case final words when _ready:
        _tts?.speak(words, focus: true);
      case final words:
        _waiting = words;
        SystemSound.play(SystemSoundType.click);
    }
  }

  @override
  void hush() {
    _waiting = null;
    _tts?.stop();
  }

  @override
  void close() => hush();
}
