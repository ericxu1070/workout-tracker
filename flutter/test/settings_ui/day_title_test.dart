import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';
import 'program_test.dart' show splitOf;

void main() {
  testWidgets('renaming a day updates its inline title while scrolled', (
    tester,
  ) async {
    final host = Host();
    final split = splitOf(host);
    final day = split.days.first;
    for (var i = 0; i < 12; i++) {
      await host.model.apply(
        Commands.addSplitExercise(
          host.model.state,
          split.id,
          day.id,
          'Extra exercise $i',
        ),
      );
    }
    await open(
      tester,
      host,
      (c, n) => n.splitDay(c, split.id, day.id),
      height: 700,
    );
    await tapText(tester, 'Edit');
    await tapText(tester, 'Rename day');
    await tester.enterText(find.byType(EditableText), 'New day');
    await tester.pump();
    await tapText(tester, 'Save name');
    await tester.pumpAndSettle();
    expect(splitOf(host).days.first.title, 'New day');
    final bar = find.byWidgetPredicate(
      (w) => w is Txt && w.style == TextStyles.headline && w.maxLines == 1,
    );
    expect(tester.widgetList<Txt>(bar).map((t) => t.text), contains('New day'));
  });
}
