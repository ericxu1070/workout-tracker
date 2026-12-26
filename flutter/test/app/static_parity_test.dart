import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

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

  test('launch.icon: one mark, in each theme color\'s dark page and dot', () {
    const res = 'android/app/src/main/res';
    String read(String f) => File('$res/$f').readAsStringSync();
    String hex(Color c) =>
        c.toARGB32().toRadixString(16).substring(2).toUpperCase();
    final paths = <String>{};
    void mark(String name, String fill) {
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

    const names = {Tint.graphite: 'blue', Tint.pine: 'teal'};
    for (final tint in Tint.values) {
      final end = tint == Appearance.fallback.tint ? '' : '_${names[tint]}';
      final p = Palettes.of(true, tint);
      final icon = read('mipmap-anydpi/ic_launcher$end.xml');
      for (final layer in [
        '<background android:drawable="@color/launcher_bg$end" />',
        '<foreground android:drawable="@drawable/ic_launcher${end}_foreground" />',
        '<monochrome android:drawable="@drawable/ic_launcher_monochrome" />',
      ]) {
        expect(icon, contains(layer));
      }
      mark('ic_launcher${end}_foreground', '@color/launcher_mark$end');
      for (final (values, bg, mark) in [
        ('values', p.accent, p.bg),
        ('values-night', p.bg, p.accent),
      ]) {
        final colors = read('$values/colors.xml');
        expect(colors, contains('"launcher_bg$end">#${hex(bg)}<'));
        expect(colors, contains('"launcher_mark$end">#${hex(mark)}<'));
      }
    }
    mark('ic_launcher_monochrome', '#FFFFFFFF');
    expect(paths, hasLength(1));
    expect(paths.single, startsWith('M 3.0795036 -16.951804 C'));
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
  });

  test('launch.entry: one enabled launcher entry, and one for each color', () {
    final entries = [
      for (final m in RegExp(
        r'<activity-alias(.*?)</activity-alias>',
        dotAll: true,
      ).allMatches(manifest))
        m[1]!,
    ];
    expect(entries, hasLength(Tint.values.length));
    expect(
      'android.intent.category.LAUNCHER'.allMatches(manifest),
      hasLength(entries.length),
    );
    for (final e in entries) {
      expect(e, contains('android:targetActivity=".AppActivity"'));
      expect(e, contains('android.intent.category.LAUNCHER'));
      expect(
        e.contains('android:enabled="true"'),
        e.contains('android:name=".MainActivity"'),
      );
    }
  });
}
