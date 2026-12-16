import 'package:repsilon/app/shell_nav.dart';
import 'package:repsilon/platform/alarms.dart';
import 'package:repsilon/ui/components.dart' show Tab;
import 'package:test/test.dart';

import 'vectors.dart';

ShellNav _run(ShellNav s, String step) => switch (step) {
  'track' => s.toggleTrack(),
  'back' => s.back(),
  _ => s.select(Tab.values.byName(step)),
};

void main() {
  final v = leanVectors('nav');

  test('tabs, the Track menu and Back move as the Lean model', () {
    final rows = (v['shell']! as List).cast<List<Object?>>();
    expect(rows.length, greaterThan(1500));
    for (final [steps as List, want] in rows) {
      final s = steps.cast<String>().fold(const ShellNav(Tab.home), _run);
      expect(
        {
          'tab': s.tab.name,
          'track': s.track,
          'opened': [
            for (final t in Tab.values)
              if (s.opened.contains(t)) t.name,
          ],
          'claimsBack': s.claimsBack,
        },
        want,
        reason: '$steps',
      );
    }
  });

  test('each notification lands on the tab the Lean model says', () {
    final rows = (v['notice']! as List).cast<List<Object?>>();
    expect(rows, hasLength(NoticeAction.values.length));
    for (final [name as String, tab as String?] in rows) {
      expect(noticeTab(NoticeAction.values.byName(name))?.name, tab);
    }
  });
}
