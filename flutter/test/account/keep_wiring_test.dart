import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/settings/store.dart';

import '../onboarding/harness.dart';
import 'keep_fixtures.dart' show Shelf;

void main() {
  test('the backup rules leave the progress photos out of the cloud backup and the transfer to a new phone', () {
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    final exclude = '<exclude domain="file" path="$progressFolder/" />';
    for (final part in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$part>(.*?)</$part>',
        dotAll: true,
      ).firstMatch(rules)![1]!;
      expect(body, contains(exclude), reason: part);
    }
  });

  testWidgets(
    'Account: a gym pass is added by scan, shows as a card, and opens bright full screen; Progress photos opens',
    (tester) async {
      final shelf = Shelf();
      final bright = <bool>[];
      final asked = <List<String>>[];
      final passes = PassStore(MemoryStore());
      final AccountKit kit = (
        pass: passes,
        progress: shelf.photos,
        photos: shelf.source,
        scan: (List<String> formats) async {
          asked.add(formats);
          return const ScanCode('NB-0420-1337', 'code128');
        },
        saveToGallery: shelf.save,
        brighten: (bool on) async => bright.add(on),
      );
      await launch(tester, Rig(log: started()), kept: kit);
      await tapText(tester, 'Account');
      expect(find.byType(PassCard), findsNothing);
      await tapText(tester, 'Add gym pass');
      await tester.enterText(
        find.byType(EditableText).first,
        'Northside Barbell Club',
      );
      await tapText(tester, 'Scan barcode');
      expect(asked, [
        ['code128', 'code39', 'ean13', 'qr', 'pdf417'],
      ]);
      await tapText(tester, 'Save pass');
      expect(passes.pass, (
        gym: 'Northside Barbell Club',
        number: 'NB-0420-1337',
        format: PassFormat.code128,
      ));
      expect(find.byType(PassCard), findsOneWidget);

      await tapText(tester, 'Northside Barbell Club');
      expect(find.byType(PassScreen), findsOneWidget);
      expect(bright, [true]);
      await tapLabel(tester, 'Back');
      expect(find.byType(PassScreen), findsNothing);
      expect(bright, [true, false]);

      await tapText(tester, 'Progress photos');
      expect(find.byType(ProgressScreen), findsOneWidget);
      expect(find.text('No progress photos yet'), findsOneWidget);
    },
  );
}
