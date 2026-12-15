import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/coach_lines.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_player.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/device_coach.dart';

const _channel = MethodChannel('flutter_tts');
const _samsung = 'com.samsung.SMT';
const _phone = CoachVoice.phone;

Map<String, String> _voice(
  String name,
  String locale,
  String quality, {
  bool network = false,
}) => {
  'name': name,
  'locale': locale,
  'quality': quality,
  'latency': 'normal',
  'network_required': network ? '1' : '0',
  'features': network ? 'networkTts' : 'embeddedTts',
};

final _voices = {
  DeviceCoach.google: [
    _voice('en-gb-x-gba-network', 'en-GB', 'very high', network: true),
    _voice('en-gb-x-gbc-local', 'en-GB', 'high'),
    _voice('en-us-x-tpf-local', 'en-US', 'very high'),
  ],
  _samsung: [_voice('en-US-SMTl01', 'en-US', 'normal')],
};

/// The `flutter_tts` 4.2.5 Android plugin as the coach sees it: one engine at
/// a time, and while `setEngine` is starting a new one every later call
/// waits, in order, until it has started or failed.
final class FakeEngine {
  FakeEngine(
    WidgetTester tester, {
    this.engine = _samsung,
    this.installed = const [_samsung, DeviceCoach.google],
    this.voices,
  }) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      _handle,
    );
    addTearDown(() {
      DeviceCoach.forgetVoice();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _channel,
        null,
      );
    });
  }

  String engine;
  final List<String> installed;
  final Future<Object?> Function()? voices;
  final calls = <String>[];
  final spoken = <String>[];
  Completer<bool>? starting;

  List<String> get sent => [
    for (final c in calls)
      if (c != 'setAudioAttributesForNavigation') c,
  ];

  Future<Object?> _handle(MethodCall call) async {
    calls.add(switch (call.method) {
      'setEngine' || 'setVoice' => '${call.method} ${call.arguments}',
      final m => m,
    });
    for (var s = starting; s != null; s = starting) {
      await s.future;
    }
    switch (call.method) {
      case 'getEngines':
        return installed;
      case 'getDefaultEngine':
        return engine;
      case 'setEngine':
        final s = starting = Completer<bool>();
        engine = call.arguments as String;
        final ok = await s.future;
        starting = null;
        if (!ok) throw PlatformException(code: 'TtsError');
        return 1;
      case 'getVoices':
        return voices == null ? _voices[engine] : await voices!();
      case 'speak':
        spoken.add('${call.arguments} ($engine)');
        return 1;
      default:
        return 1;
    }
  }

  void started({bool ok = true}) => starting!.complete(ok);
}

final class FakeClips implements ClipPlayer {
  final played = <String>[];
  final broken = <String>{};
  Completer<void>? gate;
  var stops = 0;
  var closed = false;

  @override
  Future<void> play(String asset) async {
    played.add(asset.split('/').skip(2).join('/'));
    await gate?.future;
    if (broken.contains(asset)) throw PlatformException(code: 'Source');
  }

  @override
  void stop() => stops++;

  @override
  void close() => closed = true;
}

void main() {
  testWidgets("a recorded voice plays each cue's clip as the player cues it", (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    final clips = FakeClips();
    final coach = DeviceCoach(
      sound: true,
      haptics: false,
      voice: CoachVoice.lily,
      clips: () => clips,
    );
    final player = StretchPlayerState(
      const StretchRoutine('t', 'T', '', '', [StretchMoves.pigeonPose]),
    );
    final heard = <String>[];
    for (var ms = 0; !player.isFinished; ms += 100) {
      for (final cue in player.drainCues()) {
        coach.play(cue);
        if (cue.words != null) heard.add('$ms ${clips.played.last}');
      }
      player.advance(100);
    }
    await tester.pump();
    expect(heard, [
      '0 lily/pigeon-pose.ogg',
      '8000 lily/start.ogg',
      '35000 lily/3.ogg',
      '36000 lily/2.ogg',
      '37000 lily/1.ogg',
      '38000 lily/switch.ogg',
      '41000 lily/start.ogg',
      '68000 lily/3.ogg',
      '69000 lily/2.ogg',
      '70000 lily/1.ogg',
    ]);
    expect(tts.calls, isEmpty);
  });

  testWidgets('a phrase with no clip is spoken by the phone voice', (
    tester,
  ) async {
    final tts = FakeEngine(tester, engine: DeviceCoach.google);
    final clips = FakeClips();
    final coach = DeviceCoach(
      sound: true,
      haptics: false,
      voice: CoachVoice.brian,
      clips: () => clips,
    );
    await tester.pump();
    expect(tts.calls, isEmpty);
    coach.play((atMs: 0, words: 'My own move'));
    await tester.pump();
    expect(tts.spoken, ['My own move (${DeviceCoach.google})']);
    expect(clips.played, isEmpty);
    expect(clips.stops, 1);
    coach.play((atMs: 8000, words: 'Start'));
    await tester.pump();
    expect(clips.played, ['brian/start.ogg']);
    expect(tts.calls.last, 'stop');
    expect(tts.spoken, hasLength(1));
  });

  testWidgets('a clip that fails is spoken instead, unless hushed first', (
    tester,
  ) async {
    final tts = FakeEngine(tester, engine: DeviceCoach.google);
    final clips = FakeClips()
      ..broken.addAll([
        'assets/voice/brian/start.ogg',
        'assets/voice/brian/3.ogg',
      ]);
    final coach = DeviceCoach(
      sound: true,
      haptics: false,
      voice: CoachVoice.brian,
      clips: () => clips,
    );
    coach.play((atMs: 0, words: 'Start'));
    await tester.pump();
    expect(tts.spoken, ['Start (${DeviceCoach.google})']);
    final gate = clips.gate = Completer<void>();
    coach.play((atMs: 1000, words: '3'));
    coach.hush();
    gate.complete();
    await tester.pump();
    expect(tts.spoken, ['Start (${DeviceCoach.google})']);
  });

  testWidgets('the phone voice makes no clip player; closing closes clips', (
    tester,
  ) async {
    FakeEngine(tester, engine: DeviceCoach.google);
    var made = 0;
    DeviceCoach(
      sound: true,
      haptics: false,
      voice: CoachVoice.phone,
      clips: () => throw StateError('made ${++made}'),
    ).play((atMs: 0, words: 'Start'));
    await tester.pump();
    expect(made, 0);
    final clips = FakeClips();
    DeviceCoach(
      sound: true,
      haptics: false,
      voice: CoachVoice.lily,
      clips: () => clips,
    ).close();
    expect((clips.stops, clips.closed), (1, true));
  });

  testWidgets("it moves to Google's engine and its best offline voice", (
    tester,
  ) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'GB');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final tts = FakeEngine(tester);
    DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    tts.started();
    await tester.pump();
    expect(tts.calls, [
      'setAudioAttributesForNavigation',
      'getEngines',
      'getDefaultEngine',
      'setEngine ${DeviceCoach.google}',
      'setAudioAttributesForNavigation',
      'getVoices',
      'setVoice {name: en-gb-x-gbc-local, locale: en-GB}',
    ]);
  });

  testWidgets('a word cued while the engine starts waits for it', (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    coach.play((atMs: 0, words: 'Get ready'));
    coach.play((atMs: 1000, words: 'Start'));
    await tester.pump();
    expect(tts.calls, isNot(contains('speak')));
    tts.started();
    await tester.pump();
    expect(tts.spoken, ['Start (${DeviceCoach.google})']);
    coach.play((atMs: 2000, words: 'Hold'));
    await tester.pump();
    expect(tts.spoken.last, 'Hold (${DeviceCoach.google})');
  });

  testWidgets('an engine that never starts still leaves a tap and a click', (
    tester,
  ) async {
    final platform = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platform.add('${call.method} ${call.arguments}');
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final tts = FakeEngine(tester);
    final coach = DeviceCoach(sound: true, haptics: true, voice: _phone);
    await tester.pump();
    coach.play((atMs: 0, words: 'Start'));
    await tester.pump(const Duration(minutes: 5));
    coach.play((atMs: 1000, words: null));
    await tester.pump();
    expect(platform, [
      'HapticFeedback.vibrate HapticFeedbackType.lightImpact',
      'SystemSound.play SystemSoundType.click',
      'HapticFeedback.vibrate HapticFeedbackType.selectionClick',
      'SystemSound.play SystemSoundType.click',
    ]);
    expect(tts.spoken, isEmpty);
  });

  testWidgets('a word hushed while the engine starts is never spoken', (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    coach
      ..play((atMs: 0, words: 'Start'))
      ..close();
    tts.started();
    await tester.pump();
    expect(tts.spoken, isEmpty);
  });

  testWidgets('a word cued before the voices arrive is still spoken', (
    tester,
  ) async {
    final voices = Completer<Object?>();
    final tts = FakeEngine(
      tester,
      engine: DeviceCoach.google,
      voices: () => voices.future,
    );
    final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    coach.play((atMs: 0, words: 'Hold'));
    await tester.pump();
    expect(tts.spoken, ['Hold (${DeviceCoach.google})']);
    voices.complete(_voices[DeviceCoach.google]);
    await tester.pump();
    expect(tts.spoken, ['Hold (${DeviceCoach.google})']);
    expect(tts.sent, [
      'getEngines',
      'getDefaultEngine',
      'getVoices',
      'speak',
      'setVoice {name: en-us-x-tpf-local, locale: en-US}',
    ]);
  });

  testWidgets('without Google it keeps the engine and picks its best voice', (
    tester,
  ) async {
    final tts = FakeEngine(tester, installed: const [_samsung]);
    DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    expect(tts.sent, [
      'getEngines',
      'getDefaultEngine',
      'getVoices',
      'setVoice {name: en-US-SMTl01, locale: en-US}',
    ]);
  });

  testWidgets('if Google fails to start it goes back to the default', (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    coach.play((atMs: 0, words: 'Start'));
    tts.started(ok: false);
    await tester.pump();
    expect(tts.calls, isNot(contains('speak')));
    tts.started();
    await tester.pump();
    expect(tts.calls, [
      'setAudioAttributesForNavigation',
      'getEngines',
      'getDefaultEngine',
      'setEngine ${DeviceCoach.google}',
      'setAudioAttributesForNavigation',
      'setEngine $_samsung',
      'setAudioAttributesForNavigation',
      'getVoices',
      'speak',
      'setVoice {name: en-US-SMTl01, locale: en-US}',
    ]);
    expect(tts.spoken, ['Start ($_samsung)']);
  });

  testWidgets('a slow start still ends on Google, with one setEngine', (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    coach.play((atMs: 0, words: 'Start'));
    await tester.pump(const Duration(seconds: 30));
    tts.started();
    await tester.pump();
    expect(tts.sent.where((c) => c.startsWith('setEngine')), [
      'setEngine ${DeviceCoach.google}',
    ]);
    expect(tts.spoken, ['Start (${DeviceCoach.google})']);
  });

  testWidgets('it looks once per app run', (tester) async {
    final tts = FakeEngine(tester, engine: DeviceCoach.google);
    DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    DeviceCoach(sound: true, haptics: false, voice: _phone);
    await tester.pump();
    expect(tts.sent.where((c) => c == 'getVoices'), hasLength(1));
  });

  for (final (what, voices) in <(String, Future<Object?> Function())>[
    ('throws', () => Future.error(PlatformException(code: 'TtsError'))),
    ('returns null', () async => null),
    ('returns no voices', () async => const []),
    ('returns only network voices', () async => [_voices.values.first[0]]),
  ]) {
    testWidgets('the default voice still speaks when getVoices $what', (
      tester,
    ) async {
      final tts = FakeEngine(
        tester,
        engine: DeviceCoach.google,
        voices: voices,
      );
      final coach = DeviceCoach(sound: true, haptics: false, voice: _phone);
      await tester.pump();
      coach.play((atMs: 0, words: 'Hold'));
      await tester.pump();
      expect(tts.sent, [
        'getEngines',
        'getDefaultEngine',
        'getVoices',
        'speak',
      ]);
      expect(tts.spoken, ['Hold (${DeviceCoach.google})']);
    });
  }

  testWidgets('with sound off the coach asks the engine nothing', (
    tester,
  ) async {
    final tts = FakeEngine(tester);
    DeviceCoach(
      sound: false,
      haptics: false,
      voice: _phone,
    ).play((atMs: 0, words: 'Hold'));
    await tester.pump();
    expect(tts.calls, isEmpty);
  });
}
