import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/water/water_screen.dart';

import 'vectors.dart';

void main() {
  test('a pour logs what the Lean model says', () {
    final rows = (leanVectors('cup')['pour']! as List).cast<List<Object?>>();
    expect(rows, hasLength(4 * 67));
    for (final [q, cup as int, want] in rows) {
      final [n as int, d as int] = q! as List;
      expect(loggedPour(n / d, cup), want, reason: '$n/$d of $cup');
    }
  });

  test('the pass screen opens on the page the Lean model says', () {
    final rows = (leanVectors('pages')['pass']! as List).cast<List<Object?>>();
    expect(rows, hasLength((3 + 9 + 27 + 81) * 5));
    for (final [ids as List, start as String?, want] in rows) {
      final passes = [
        for (final id in ids.cast<String>())
          (id: id, gym: '', number: '', format: PassFormat.values.first),
      ];
      expect(passPage(passes, start), want, reason: '$ids $start');
    }
  });
}
