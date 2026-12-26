import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'keep_fixtures.dart';

void main() {
  testWidgets('opening a photo group updates its inline title while scrolled', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final album = shelf.album;
    for (var i = 0; i < 16; i++) {
      album.create('Group $i');
    }
    final dir = Directory('${shelf.folder.path}/Group 15')
      ..createSync(recursive: true);
    for (var i = 0; i < 36; i++) {
      final shot = shelf.shot(today.minusDays(i), 58);
      shot.renameSync('${dir.path}/${shot.uri.pathSegments.last}');
    }
    await shelf.precache(tester);
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester, 'Group 15');
    for (final step in [
      find.bySemanticsLabel('Edit'),
      find.text('All photos'),
    ]) {
      await tester.ensureVisible(step);
      await settle(tester);
      await tester.tap(step);
      await settle(tester);
    }
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await settle(tester);
    final bar = find.byWidgetPredicate(
      (w) => w is Txt && w.style == TextStyles.headline && w.maxLines == 1,
    );
    expect(
      tester.widgetList<Txt>(bar).map((t) => t.text),
      contains('Group 15'),
    );
  });
}
