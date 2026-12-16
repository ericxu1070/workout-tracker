import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/haptics.dart';

const _helper = 'lib/ui/haptics.dart';

/// Each line of [sources] (path to text) that calls `HapticFeedback`
/// outside [_helper], as `path:line: text`.
List<String> rawHaptics(Map<String, String> sources) => [
  for (final MapEntry(key: path, value: text) in sources.entries)
    if (path != _helper)
      for (final (i, line) in text.split('\n').indexed)
        if (line.contains('HapticFeedback')) '$path:${i + 1}: ${line.trim()}',
];

Map<String, String> get _lib => {
  for (final f in Directory('lib').listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart')) f.path: f.readAsStringSync(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every haptic in lib goes through Haptics (ADR 79)', () {
    expect(_lib, contains(_helper));
    expect(rawHaptics(_lib), isEmpty);
  });

  test('the guard fails on a raw HapticFeedback call', () {
    expect(
      rawHaptics({
        'lib/a.dart': 'void f() {\n  HapticFeedback.heavyImpact();\n}',
        _helper: 'HapticFeedback.vibrate();',
      }),
      ['lib/a.dart:2: HapticFeedback.heavyImpact();'],
    );
  });

  test('each haptic plays its own while Haptics is on, and none while off', () {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add('${call.method} ${call.arguments ?? ''}'.trim());
          return null;
        });
    addTearDown(() {
      Haptics.on = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    void all() {
      Haptics.lightImpact();
      Haptics.mediumImpact();
      Haptics.heavyImpact();
      Haptics.selectionClick();
      Haptics.vibrate();
    }

    all();
    expect(calls, [
      'HapticFeedback.vibrate HapticFeedbackType.lightImpact',
      'HapticFeedback.vibrate HapticFeedbackType.mediumImpact',
      'HapticFeedback.vibrate HapticFeedbackType.heavyImpact',
      'HapticFeedback.vibrate HapticFeedbackType.selectionClick',
      'HapticFeedback.vibrate',
    ]);
    calls.clear();
    Haptics.on = false;
    all();
    expect(calls, isEmpty);
  });
}
