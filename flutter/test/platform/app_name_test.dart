import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/platform/app_name.dart';
import 'package:repsilon/settings/science.dart';
import 'package:repsilon/social/social_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the app bundles app.properties and finds its name there', () async {
    final bundled = await rootBundle.loadString('app.properties');
    expect(bundled, File('app.properties').readAsStringSync());
    expect(appNameIn(bundled), 'Repsilon');
    expect(appNameIn('APP_ID=a.b\nAPP_NAME = Übung Pro \r\nX=1'), 'Übung Pro');
  });

  test("a fork's texts say its own name", () {
    final ours = appName;
    addTearDown(() => appName = ours);
    appName = 'Übung';
    expect(
      shareText('7K3M9QAZ'),
      'Add me as a friend in Übung with my friend code 7K3M-9QAZ.',
    );
    expect(allowInSettings, contains('allow all photos for Übung in Settings'));
    expect(scienceNote, startsWith('Each rule Übung uses'));
  });

  test('no text in the app spells the name out', () {
    final spelled = RegExp(r'''['" ]Repsilon(?=[ '".,])''');
    expect(
      [
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart'))
            for (final l in f.readAsLinesSync())
              if (spelled.hasMatch(l) &&
                  !RegExp(r'^\s*(///|class |State<)').hasMatch(l) &&
                  !l.contains('Pictures/'))
                '${f.path}: ${l.trim()}',
      ],
      [
        // Waits for #567, which changes the same file.
        "lib/settings_ui/settings_screen.dart: science('The science behind Repsilon'),",
      ],
    );
  });
}
