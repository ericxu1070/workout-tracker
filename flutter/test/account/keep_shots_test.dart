import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart'
    show EditableText, ListView, Offset, PageView, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/settings/store.dart';

import '../app/shell_test.dart' show weighed;
import '../onboarding/harness.dart';
import 'keep_fixtures.dart' as keep;

final _dir = Platform.environment['KEEP_SHOTS'];

Future<void> _shot(WidgetTester tester, String name) async {
  final image = await captureImage(find.byType(Repsilon).evaluate().single);
  await tester.runAsync(() async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
  image.dispose();
}

void main() {
  for (final (name, dark, width, text) in [
    ('dark-blue-360', true, 360.0, 1.0),
    ('light-graphite-360', false, 360.0, 1.0),
    ('dark-blue-320-200', true, 320.0, 2.0),
    ('light-graphite-320-200', false, 320.0, 2.0),
  ]) {
    testWidgets('Account, the gym pass and progress photos $name', (
      tester,
    ) async {
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final shelf = keep.Shelf().seeded();
      await shelf.precache(tester);
      final passes = PassStore(MemoryStore());
      for (final p in [keep.pass, keep.climbing, keep.pool]) {
        await passes.save(p);
      }
      final AccountKit kit = (
        pass: passes,
        album: shelf.album,
        gallery: null,
        photos: shelf.source,
        scan: (_) async => throw UnimplementedError(),
        saveVideo: (_) async {},
        lens: keep.FakeLens(shelf),
        brighten: (_) async {},
      );
      final rig = weighed();
      rig.prefs.theme = dark
          ? (mode: prefs.Mode.dark, tint: prefs.Tint.blue)
          : (mode: prefs.Mode.light, tint: prefs.Tint.graphite);
      await launch(tester, rig, width: width, kept: kit);
      await tapText(tester, 'Account');
      await _shot(tester, 'account-$name');
      await tapText(tester, 'Gym passes');
      await _shot(tester, 'pass-list-$name');
      await tapText(tester, 'Edit');
      await _shot(tester, 'pass-list-edit-$name');
      await tapText(tester, 'Done');
      await tapText(tester, 'Northside Barbell Club');
      await _shot(tester, 'pass-full-$name');
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await settle(tester);
      await _shot(tester, 'pass-full-swiped-$name');
      await tapText(tester, 'Edit');
      await _shot(tester, 'pass-edit-$name');
      await tapLabel(tester, 'Back');
      await tapLabel(tester, 'Back');
      await tapLabel(tester, 'Back');
      await tapText(tester, 'Progress photos');
      await _shot(tester, 'photos-$name');
      await tapText(tester, 'Add group');
      await tester.enterText(find.byType(EditableText), 'Biceps');
      await tester.pump();
      await _shot(tester, 'photos-add-group-$name');
      await tapText(tester, 'Add group');
      await _shot(tester, 'photos-group-$name');
      await tapText(tester, 'Thumbnail');
      await _shot(tester, 'photos-thumbnail-$name');
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tapLabel(tester, 'Back');
      await _shot(tester, 'photos-groups-$name');
      await tapText(tester, 'Edit');
      await tapText(tester, 'Add group');
      await tester.enterText(find.byType(EditableText), 'Selfie');
      await tester.pump();
      await tapText(tester, 'Add group');
      await _shot(tester, 'photos-edit-$name');
      await tapText(tester, 'Done');
      await tester.scrollUntilVisible(
        find.text('Feb 12'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapText(tester, 'Feb 12');
      await _shot(tester, 'photos-viewer-$name');
      await tapLabel(tester, 'Back');
      await tapText(tester, 'Compare');
      await tapText(tester, 'Mar 14');
      await tapText(tester, 'Jan 13');
      await tapText(tester, 'Compare');
      await _shot(tester, 'photos-compare-$name');
      await tapLabel(tester, 'Back');
      await tapText(tester, 'Cancel');
      await tapText(tester, 'Play timelapse');
      await tester.pump(const Duration(milliseconds: 500));
      await _shot(tester, 'photos-timelapse-$name');
      await tapLabel(tester, 'Back');
      await tapText(tester, 'Add photo');
      await _shot(tester, 'photos-add-$name');
      await tester.runAsync(() async {
        await tester.tap(find.text('Take photo').last);
        await tester.pump();
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      await settle(tester);
      await _shot(tester, 'camera-ghost-$name');
      await tapText(tester, 'Timer off');
      await _shot(tester, 'camera-timer-$name');
      await tapText(tester, '3 s');
      await tapLabel(tester, 'Back');
      for (final f in shelf.folder.listSync()) {
        f.deleteSync();
      }
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tapText(tester, 'Progress photos');
      await tapText(tester, 'Add photo');
      await tapText(tester, 'Take photo');
      await _shot(tester, 'camera-first-$name');
      await tapLabel(tester, 'Back');
      await tester.binding.handlePopRoute();
      await settle(tester);
      for (final p in passes.passes) {
        await passes.remove(p.id);
      }
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, 3000),
        3000,
      );
      await settle(tester);
      await _shot(tester, 'account-no-pass-$name');
    }, skip: _dir == null);
  }
}
