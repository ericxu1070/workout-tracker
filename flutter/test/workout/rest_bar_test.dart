import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import '../stretch_ui/harness.dart' show app, surface;

void main() {
  test('the rest label names the exercise as every other place writes it', () {
    final squat = Exercise(
      'squat',
      'Squat',
      Tier.t1,
      Schemes.of(Tier.t1).first,
      190,
    );
    expect(restLabel(squat, 1), 'Rest after Squat set 1');
    expect(
      restLabel(squat, squat.scheme.sets),
      'Rest after Squat last\u00a0set',
    );
  });

  testWidgets('the rest bar keeps its label on one line at 360 dp for every '
      'exercise in the catalog', (tester) async {
    surface(tester, 360, 800);
    final scheme = Schemes.of(Tier.t2).first;
    for (final m in AppState().moves.values) {
      final ex = Exercise(m.id, m.name, Tier.t2, scheme, null);
      for (final i in [1, scheme.sets]) {
        final label = restLabel(ex, i);
        await tester.pumpWidget(
          app(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: RestBar((
                remainingSec: 119,
                totalSec: 120,
                label: label,
              ), () {}),
            ),
          ),
        );
        final p = tester.renderObject<RenderParagraph>(
          find.text(label, findRichText: true),
        );
        expect(p.didExceedMaxLines, isFalse, reason: label);
        expect(
          p.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.5),
          reason: label,
        );
      }
    }
  });
}
