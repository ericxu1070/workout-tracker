import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

/// Methods only the iPhone answers.
const _iosOnly = {
  'find', // Vision's landmarks; Android finds them in Dart.
  'galleryFetch', // A photo that is only in iCloud.
  'write', // The keychain; Android keeps the session in a file.
  'delete',
  'show', // The system's tab bar, whose channel takes any other call as this.
};

/// Methods only Android answers.
const _androidOnly = {
  'updatedAt', // iOS dates an install by the app's folder.
  'pickFolder', // The log's copy in a folder the user picks.
  'folderName',
  'readLog',
  'appendLog',
  'timedCopy', // MediaStore dates a photo by its EXIF.
  'show', // The system's tab bar is the iPhone's alone.
};

String _sources(String dir, String type) => [
  for (final f in Directory(dir).listSync(recursive: true))
    if (f is File && f.path.endsWith(type)) f.readAsStringSync(),
].join('\n');

Set<String> _quoted(String source, RegExp where) => {
  for (final m in where.allMatches(source))
    for (final s in RegExp(r'"(\w+)"').allMatches(m[0]!)) s[1]!,
};

void main() {
  test('both phones answer every method the app calls', () {
    final dart = <String>{};
    final shared = <String>{};
    final unnamed = <String>[];
    final invoke = RegExp(
      r"invoke(?:Map|List)?Method(?:<[^(]*>)?\(\s*(?:'(\w+)')?",
    );
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final names = <String>{};
      for (final m in invoke.allMatches(f.readAsStringSync())) {
        m[1] == null ? unnamed.add(f.path) : names.add(m[1]!);
      }
      shared.addAll(names.intersection(dart));
      dart.addAll(names);
    }
    // screen.dart passes the name in; a new such call needs its names here.
    expect(unnamed, ['lib/platform/screen.dart']);
    dart.addAll([
      for (final m in RegExp(
        r"_screen\('(\w+)'",
      ).allMatches(File('lib/platform/screen.dart').readAsStringSync()))
        m[1]!,
    ]);

    // shortcut: names are matched across all channels, and each iPhone handler
    // of a name two files call is checked here; match per channel if more
    // names are shared.
    expect(shared, {'read'});
    String runner(String f) => File('ios/Runner/$f.swift').readAsStringSync();
    expect(runner('Keychain'), contains('case "read":'));
    expect(
      runner('Channels'),
      matches(RegExp(r'/legacy_prefs"[^}]*if call\.method == "read"')),
    );

    final kotlin = _sources('android/app/src/main/kotlin', '.kt');
    final swift = _sources('ios/Runner', '.swift');
    final android = {
      ..._quoted(kotlin, RegExp(r'call\.method != "\w+"')),
      ..._quoted(kotlin, RegExp(r'("\w+",\s*)*"\w+"\s*->')),
    };
    final ios = {
      // Not `if`, which tells apart two methods of one case.
      ..._quoted(swift, RegExp(r'guard call\.method == "\w+"')),
      ..._quoted(swift, RegExp(r'^\s*case\b.*$', multiLine: true)),
    };
    expect(dart.difference(android), _iosOnly);
    expect(dart.difference(ios), _androidOnly);
  });

  test('the iPhone\'s quick log widget has the palette\'s colors', () {
    final swift = File('ios/Live/QuickLogWidget.swift').readAsStringSync();
    final shades = RegExp(
      r'(\w+) = dark \? WidgetShade\.rgb\(0x(\w{6})\) : '
      r'WidgetShade\.rgb\(0x(\w{6})\)',
    ).allMatches(swift);
    final dark = Palettes.of(true, Appearance.fallback.tint);
    final light = Palettes.of(false, Appearance.fallback.tint);
    int rgb(Palette p, String name) =>
        switch (name) {
          'bg' => p.bg,
          'tile' => p.elevated,
          'fg' => p.fg,
          _ => p.accent,
        }.toARGB32() &
        0xFFFFFF;
    expect(
      {
        for (final m in shades)
          m[1]!: (int.parse(m[2]!, radix: 16), int.parse(m[3]!, radix: 16)),
      },
      {
        for (final name in ['bg', 'tile', 'fg', 'accent'])
          name: (rgb(dark, name), rgb(light, name)),
      },
    );
  });
}
