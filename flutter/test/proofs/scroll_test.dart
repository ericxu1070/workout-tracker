import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/desktop/dashboard.dart';

import 'vectors.dart';

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

void main() {
  final keys = {
    'arrowDown': LogicalKeyboardKey.arrowDown,
    'keyJ': LogicalKeyboardKey.keyJ,
    'arrowUp': LogicalKeyboardKey.arrowUp,
    'keyK': LogicalKeyboardKey.keyK,
    'pageDown': LogicalKeyboardKey.pageDown,
    'space': LogicalKeyboardKey.space,
    'pageUp': LogicalKeyboardKey.pageUp,
    'home': LogicalKeyboardKey.home,
    'end': LogicalKeyboardKey.end,
    'keyX': LogicalKeyboardKey.keyX,
  };

  test('a desk key scrolls to where the Lean model says', () {
    final rows = (leanVectors('scroll')['keys']! as List).cast<List<Object?>>();
    expect(rows, hasLength(10 * 2 * 3 * 6 * 3));
    for (final [key as String, shift as bool, page, px, max, want] in rows) {
      final dy = deskScroll(keys[key]!, shift: shift, page: _q(page));
      expect(
        dy == null ? null : scrollTarget(_q(px), dy, _q(max)),
        want == null ? null : _q(want),
        reason: '$key $shift $page $px $max',
      );
    }
  });
}
