import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/motions.dart';

import 'cases.dart';

void main() {
  setUpAll(loadBodies);

  for (final file in [
    'figure_lifts',
    'figure_bodyweight',
    'figure_stretches',
    'figure_bodies',
  ]) {
    for (final c in cases(file)) {
      final input = c['in']! as Map<String, Object?>;
      final id = input['id']! as String;
      final body = input['body']! as String;
      test('$id on $body matches Kotlin', () {
        final got = withBody(body, () => motion(Motions.of(id)));
        expect(differences(got, c['out']).take(8), isEmpty);
      });
    }
  }
}
