import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';

import 'vectors.dart';

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

Rect _rect(Object? v) {
  final [x, y, w, h] = v! as List;
  return Rect.fromLTWH(_q(x), _q(y), _q(w), _q(h));
}

void main() {
  testWidgets('TwoUp lays its children out where the Lean model says', (
    tester,
  ) async {
    final rows = (leanVectors('twoup')['cases']! as List).cast<List<Object?>>();
    expect(rows, hasLength(2 * 2 * 2 * 36 * 3 * 2));
    const a = Key('a');
    const b = Key('b');
    for (final [beside as bool, gap, w, minH, aw, ah, bw, bh, ra, rb, lw, lh]
        in rows) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: _q(w),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: _q(minH)),
                child: TwoUp(
                  fit: beside
                      ? TwoUpFit.besideOrUnder
                      : TwoUpFit.halvesOrStacked,
                  gap: _q(gap),
                  children: [
                    SizedBox(key: a, width: _q(aw), height: _q(ah)),
                    SizedBox(key: b, width: _q(bw), height: _q(bh)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final why = '$beside gap $gap w $w min $minH a $aw x $ah b $bw x $bh';
      expect(tester.getRect(find.byKey(a)), _rect(ra), reason: why);
      expect(tester.getRect(find.byKey(b)), _rect(rb), reason: why);
      expect(
        tester.getSize(find.byType(TwoUp)),
        Size(_q(lw), _q(lh)),
        reason: why,
      );
    }
  });
}
