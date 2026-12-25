import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/ui/celebration.dart';

import 'celebration_test.dart' show lifted;
import 'harness.dart';

void main() {
  for (final (w, s) in [
    (390.0, 1.0),
    (360.0, 1.0),
    (320.0, 2.0),
    (320.0, 1.3),
  ]) {
    for (final how in ['as shown', 'turned', 'typed', 'rpe', 'saved row']) {
      testWidgets('badge on the tick $w x$s $how', (t) async {
        final h = lifted();
        await open(t, h, width: w, scale: s);
        final ex = h.state.sessionExercises().firstWhere(
          (e) => h.state.pastBest(e.id) != null,
        );
        final n = '${ex.name} set 1';
        await t.ensureVisible(field('$n weight'));
        await t.pump();
        if (how == 'turned') await turn(t, '$n weight', 2);
        if (how == 'typed') await type(t, '$n weight', '97');
        if (how == 'rpe' && field('$n RPE').evaluate().isNotEmpty) {
          await turn(t, '$n RPE', 1);
        }
        if (how == 'saved row') {
          final m = '${ex.name} set 2';
          await t.ensureVisible(find.bySemanticsLabel('Log $m'));
          await tapWrite(t, 'Log $m');
          await t.pump(const Duration(milliseconds: 300));
          final at = (h.celebrations.queue.first as RecordCelebration).at;
          await t.pump(const Duration(seconds: 1));
          final tick = t.getCenter(find.bySemanticsLabel('Clear $m'));
          expect((at! - tick).distance, lessThan(2));
          await close(t);
          return;
        }
        await t.ensureVisible(find.bySemanticsLabel('Log $n'));
        await t.pump();
        if (how == 'typed') {
          await t.dragFrom(const Offset(20, 400), const Offset(0, 160));
          await t.pump(const Duration(milliseconds: 400));
        }
        await tapWrite(t, 'Log $n');
        final at = (h.celebrations.queue.first as RecordCelebration).at;
        await t.pump(const Duration(milliseconds: 600));
        final tick = t.getCenter(find.bySemanticsLabel('Clear $n'));

        expect((at! - tick).distance, lessThan(2));
        await close(t);
      });
    }
  }
}
