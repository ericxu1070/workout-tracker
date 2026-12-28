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
    expect(appNameIn(bundled), isNotEmpty);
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
    // Not a class such as RepsilonTheme, and not a comment.
    final spelled = RegExp('Repsilon(?![A-Z])');
    final comment = RegExp(r'^\s*//');
    expect(
      [
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart'))
            for (final l in f.readAsLinesSync())
              if (spelled.hasMatch(l) && !comment.hasMatch(l))
                '${f.path}: ${l.trim()}',
      ],
      unorderedEquals([
        // The app's widget.
        'lib/main.dart: Repsilon(',
        'lib/main.dart: class Repsilon extends StatefulWidget {',
        'lib/main.dart: const Repsilon({',
        'lib/main.dart: State<Repsilon> createState() => _RepsilonState();',
        'lib/main.dart: class _RepsilonState extends State<Repsilon>',
        'lib/main.dart: with Deletes<Repsilon>, WeighIns<Repsilon> {',
        // The official app's photo folders.
        "lib/food/gallery.dart: const galleryRoot = 'Pictures/Repsilon';",
        "lib/food/gallery.dart: const playtestRoot = 'Pictures/Repsilon Playtest';",
        // Waits for #567, which changes the same file.
        "lib/settings_ui/settings_screen.dart: science('The science behind Repsilon'),",
      ]),
    );
  });
}
