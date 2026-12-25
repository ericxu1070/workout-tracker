import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  test('bg.no-android-backup: Android backup is off', () {
    expect(manifest, contains('android:allowBackup="false"'));
  });

  test('widgets.none: the only home screen widgets are the gym pass, its '
      'barcode and Quick log (ADR 56)', () {
    expect(
      RegExp(r'appwidget\.provider" android:resource="@xml/(\w+)"')
          .allMatches(manifest)
          .map((m) => m[1])
          .toList(),
      ['widget_pass', 'widget_pass_wide', 'widget_quick_log'],
    );
    expect('android.appwidget.provider'.allMatches(manifest), hasLength(3));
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

  test('design.terms: the plan is a program, never a split', () {
    final literal = RegExp('\'[^\']*\'|"[^"]*"');
    final code = RegExp(r'\$\{[^}]*\}|\$\w+');
    final split = RegExp(r'\bsplits?\b', caseSensitive: false);
    final named = RegExp(
      r"Bro split|split (squat|stance|progression)|Legs & splits|"
      r"(front|middle|front & middle)[ -]splits?|Splits day|^.split.$",
      caseSensitive: false,
    );
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (!line.trimLeft().startsWith('//'))
              for (final m in literal.allMatches(line.replaceAll(code, '')))
                if (split.hasMatch(m[0]!.replaceAll(named, '')))
                  '${f.path}: ${m[0]}',
    ];
    expect(found, isEmpty);
  });

  test('launch.icon: an adaptive icon with its monochrome layer, the '
      'Kotlin app\'s mark on launcher_bg', () {
    const res = 'android/app/src/main/res';
    String read(String f) => File('$res/$f').readAsStringSync();
    final icon = read('mipmap-anydpi/ic_launcher.xml');
    for (final layer in const [
      '<background android:drawable="@color/launcher_bg" />',
      '<foreground android:drawable="@drawable/ic_launcher_foreground" />',
      '<monochrome android:drawable="@drawable/ic_launcher_monochrome" />',
    ]) {
      expect(icon, contains(layer));
    }
    final paths = <String>{};
    for (final (name, fill) in const [
      ('ic_launcher_foreground', '#FF7AA2F7'),
      ('ic_launcher_monochrome', '#FFFFFFFF'),
    ]) {
      final vector = read('drawable/$name.xml');
      expect(
        vector,
        contains(
          'android:width="108dp" android:height="108dp" '
          'android:viewportWidth="108" android:viewportHeight="108"',
        ),
        reason: name,
      );
      expect(vector, contains('android:fillColor="$fill"'), reason: name);
      paths.add(
        RegExp(r'android:pathData="([^"]+)"').firstMatch(vector)!.group(1)!,
      );
    }
    expect(paths, hasLength(1));
    expect(paths.single, startsWith('M 3.0795036 -16.951804 C'));
    expect(
      read('values/colors.xml'),
      contains('<color name="launcher_bg">#1A1B26</color>'),
    );
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
  });
}
