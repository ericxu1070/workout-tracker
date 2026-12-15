import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';

import '../stretch/coach_lines.dart';
import '../stretch/stretch_coach.dart';
import '../stretch/stretch_schedule.dart';
import '../stretch/voice_pick.dart';

/// Plays a recorded clip from the app's assets. [play] fails when the clip
/// cannot be loaded or played.
abstract interface class ClipPlayer {
  Future<void> play(String asset);

  void stop();

  void close();
}

/// The phone's [ClipPlayer]: one player at media volume, ducking music while
/// a clip plays and giving the music back when it ends (ADR 69).
final class AssetClips implements ClipPlayer {
  AssetClips() {
    _done = _player.processingStateStream
        .where((s) => s == ProcessingState.completed)
        .listen((_) => _player.pause().then((_) => _release()));
  }

  static final _session = AudioSession.instance.then(
    (s) => s
        .configure(
          const AudioSessionConfiguration(
            androidAudioAttributes: AndroidAudioAttributes(
              contentType: AndroidAudioContentType.speech,
              usage: AndroidAudioUsage.assistanceNavigationGuidance,
            ),
            androidAudioFocusGainType:
                AndroidAudioFocusGainType.gainTransientMayDuck,
            avAudioSessionCategory: AVAudioSessionCategory.playback,
            avAudioSessionCategoryOptions:
                AVAudioSessionCategoryOptions.duckOthers,
          ),
        )
        .then((_) => s),
  );

  final _player = AudioPlayer();
  late final StreamSubscription<ProcessingState> _done;

  Future<void> _release() =>
      _session.then((s) => s.setActive(false)).onError((_, _) => false);

  @override
  Future<void> play(String asset) async {
    await _session;
    await _player.setAsset(asset);
    unawaited(_player.play().onError((_, _) {}));
  }

  @override
  void stop() {
    unawaited(_player.stop().then((_) => _release()));
  }

  @override
  void close() {
    unawaited(_done.cancel());
    unawaited(_player.dispose().then((_) => _release()));
  }
}

/// The phone's [StretchCoach]: a light tap for each cue and a system click
/// for a tone. With sound on, a phrase with a clip in the chosen recorded
/// [voice] plays that clip ([coachLines], ADR 69); any other phrase, or a
/// clip that fails, is spoken by the on-device voice at media volume, ducking
/// music. Once per app run that voice moves to Google's speech engine when
/// it is installed, keeping the last words cued until the engine has started
/// (and clicking for them meanwhile), and then picks the engine's best
/// offline English voice ([pickVoice]) (ADR 48). With a recorded voice the
/// engine starts on the first phrase without a clip.
final class DeviceCoach implements StretchCoach {
  DeviceCoach({
    required this.sound,
    required this.haptics,
    required this.voice,
    ClipPlayer Function() clips = AssetClips.new,
  }) : _clips = sound && voice != CoachVoice.phone ? clips() : null {
    if (sound && voice == CoachVoice.phone) _engineOn();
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
  final CoachVoice voice;
  final ClipPlayer? _clips;
  FlutterTts? _tts;
  var _ready = false;
  String? _waiting;
  var _cued = 0;

  FlutterTts _engineOn() {
    if (_tts case final tts?) return tts;
    final tts = _tts = FlutterTts()..setAudioAttributesForNavigation();
    final engine = _engine ??= _settleEngine(tts).onError((_, _) {});
    _voice ??= engine.then((_) => _pickVoice(tts)).onError((_, _) {});
    unawaited(engine.then((_) => _start(tts)));
    return tts;
  }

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
    final cued = ++_cued;
    switch ((cue.words, _clips)) {
      case (null, _):
        SystemSound.play(SystemSoundType.click);
      case (final words?, final clips?) when clipOf(voice, words) != null:
        _waiting = null;
        _tts?.stop();
        clips.play(clipOf(voice, words)!).onError((_, _) {
          if (cued == _cued) _speak(words);
        });
      case (final words?, _):
        _clips?.stop();
        _speak(words);
    }
  }

  void _speak(String words) {
    final tts = _engineOn();
    if (_ready) {
      tts.speak(words, focus: true);
    } else {
      _waiting = words;
      SystemSound.play(SystemSoundType.click);
    }
  }

  @override
  void hush() {
    _cued++;
    _waiting = null;
    _tts?.stop();
    _clips?.stop();
  }

  @override
  void close() {
    hush();
    _clips?.close();
  }
}
