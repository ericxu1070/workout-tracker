import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
    'Account: the first gym pass is added by scan from its row, and Gym passes then opens the list; a second is typed, a tap shows it bright full screen, a swipe shows the first, and Edit changes the one showing; the photos row opens Progress photos and counts them',
    (tester) async {
      final shelf = Shelf();
      final bright = <bool>[];
      final asked = <List<String>>[];
      final passes = PassStore(MemoryStore());
      final AccountKit kit = (
        pass: passes,
        album: shelf.album,
        gallery: null,
        photos: shelf.source,
        scan: (List<String> formats) async {
          asked.add(formats);
          return const ScanCode('NB-0420-1337', 'code128');
        },
        saveVideo: null,
        makeVideo: null,
        lens: null,
        findLandmarks: null,
        brighten: (bool on) async => bright.add(on),
      );
      await launch(tester, Rig(log: started()), kept: kit);
      await tapText(tester, 'Account');
      expect(find.byType(PassPager), findsNothing);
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
      expect(passes.passes.map((p) => (p.gym, p.number, p.format)), [
        ('Northside Barbell Club', 'NB-0420-1337', PassFormat.code128),
      ]);
      expect(find.byType(PassPager), findsOneWidget);
      expect(find.text('Northside Barbell Club'), findsOneWidget);

      await tapText(tester, 'Gym passes');
      expect(find.byType(PassListScreen), findsOneWidget);
      await tapText(tester, 'Add gym pass');
      final fields = find.byType(EditableText);
      await tester.enterText(fields.first, 'Harbor Pool');
      await tester.enterText(fields.last, '400638133393');
      await tapText(tester, 'EAN-13');
      await tester.ensureVisible(find.text('Save pass'));
      await tapText(tester, 'Save pass');
      expect(find.byType(PassListScreen), findsOneWidget);
      expect(passes.passes.map((p) => p.gym), [
        'Northside Barbell Club',
        'Harbor Pool',
      ]);

      await tapText(tester, 'Harbor Pool');
      expect(find.byType(PassScreen), findsOneWidget);
      expect(find.text('2 of 2'), findsOneWidget);
      expect(bright, [true]);
      await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
      await settle(tester);
      expect(find.text('1 of 2'), findsOneWidget);
      expect(passes.last?.gym, 'Northside Barbell Club');
      await tapText(tester, 'Edit');
      expect(find.byType(PassEditScreen), findsOneWidget);
      expect(find.text('Northside Barbell Club'), findsWidgets);
      await tapLabel(tester, 'Back');
      await tapLabel(tester, 'Back');
      expect(find.byType(PassScreen), findsNothing);
      expect(bright, [true, false]);
      await tapLabel(tester, 'Back');
      expect(find.text('1 of 2'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Progress photos'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('1 photo'), findsNothing);
      await tapText(tester, 'Progress photos');
      expect(find.byType(ProgressScreen), findsOneWidget);
      await tapText(tester, 'Whole body');
      shelf.source.picks.add([
        shelf.shot(today, 60).renameSync('${shelf.dir.path}/pick.jpg'),
      ]);
      await tester.tap(find.text('Library'));
      await settle(tester);
      for (var i = 0; i < 200 && shelf.album.shots.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settle(tester);
      await tapLabel(tester, 'Back');
      expect(find.text('Add group'), findsOneWidget);
      await tapLabel(tester, 'Back');
      expect(find.byType(ProgressScreen), findsNothing);
      expect(find.text('1 photo'), findsOneWidget);
    },
  );
}
