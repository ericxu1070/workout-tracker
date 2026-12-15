import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/settings/store.dart';

import '../onboarding/harness.dart';
import 'keep_fixtures.dart' show Shelf, today;

void main() {
  testWidgets(
    'Account: a gym pass is added by scan, shows on its tile, opens bright full screen and is edited by a long press; the photos tile opens Progress photos and shows the newest',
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
        saveVideo: null,
        lens: null,
        brighten: (bool on) async => bright.add(on),
      );
      await launch(tester, Rig(log: started()), kept: kit);
      await tapText(tester, 'Account');
      expect(find.byType(PassMark), findsNothing);
      expect(find.bySemanticsLabel('Add gym pass'), findsOneWidget);
      await tapText(tester, 'Gym pass');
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
      expect(find.byType(PassMark), findsOneWidget);

      await tapText(tester, 'Gym pass');
      expect(find.byType(PassScreen), findsOneWidget);
      expect(bright, [true]);
      await tapLabel(tester, 'Back');
      expect(find.byType(PassScreen), findsNothing);
      expect(bright, [true, false]);

      await tester.longPress(find.text('Gym pass'));
      await settle(tester);
      expect(find.byType(PassEditScreen), findsOneWidget);
      await tapLabel(tester, 'Back');

      expect(
        find.bySemanticsLabel('Progress photos, none yet'),
        findsOneWidget,
      );
      await tapText(tester, 'Progress photos');
      expect(find.byType(ProgressScreen), findsOneWidget);
      expect(find.text('No progress photos yet'), findsOneWidget);
      shelf.shot(today, 60);
      await tapLabel(tester, 'Back');
      expect(find.byType(ProgressScreen), findsNothing);
      expect(find.bySemanticsLabel('Progress photos, 1 photo'), findsOneWidget);
    },
  );
}
