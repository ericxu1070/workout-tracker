import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('bg.no-android-backup: Android backup is off', () {
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('widgets.none: no home screen widget', () {
    expect(manifest, isNot(contains('android.appwidget')));
  });

  test('menus.none-else: no menu, dropdown or popup in the app', () {
    final menus = RegExp(
      r'PopupMenu|DropdownButton|showMenu\(|MenuAnchor|ContextMenu|showDialog\(',
    );
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            menus.hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(found, isEmpty);
  });

  test('design.terms: no contractions in the app', () {
    final banned = RegExp(
      r"n\\?['’]t\b|\b(it|you|we|they|that|there|what)\\?['’](s|re|ll|ve|d)\b",
      caseSensitive: false,
    );
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (!line.trimLeft().startsWith('//') && banned.hasMatch(line))
              '${f.path}: $line',
    ];
    expect(found, isEmpty);
  });

  test('launch.icon: the adaptive icon with its monochrome layer, as the '
      'Kotlin app has it', () {
    const res = 'android/app/src/main/res';
    for (final f in const [
      'mipmap-anydpi/ic_launcher.xml',
      'drawable/ic_launcher_foreground.xml',
      'drawable/ic_launcher_monochrome.xml',
    ]) {
      expect(
        File('$res/$f').readAsStringSync(),
        File('../app/src/main/res/$f').readAsStringSync(),
        reason: f,
      );
    }
    expect(
      File('$res/values/colors.xml').readAsStringSync(),
      contains('<color name="launcher_bg">#1A1B26</color>'),
    );
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
  });
}
