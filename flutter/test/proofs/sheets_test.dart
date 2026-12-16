import 'package:repsilon/settings_ui/rows.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:test/test.dart';

import 'vectors.dart';

double _q(Object? v) {
  final [n as int, d as int] = v! as List;
  return n / d;
}

void main() {
  final v = leanVectors('sheets');

  test('a let-go sheet closes exactly where the Lean model says', () {
    final rows = (v['closes']! as List).cast<List<Object?>>();
    expect(rows, hasLength(25 * 33));
    for (final [d, s, closes as bool] in rows) {
      expect(sheetCloses(_q(d), _q(s)), closes, reason: '$d $s');
    }
  });

  test('a pulled sheet sits where the Lean model says', () {
    for (final [p, at] in (v['band']! as List).cast<List<Object?>>()) {
      expect(sheetBand(_q(p)), closeTo(_q(at), 1e-12), reason: '$p');
    }
  });

  test('a sheet host holds the sheet the Lean model says', () {
    final rows = (v['slot']! as List).cast<List<Object?>>();
    expect(rows.length, greaterThan(300));
    for (final [steps as List, want] in rows) {
      SheetSlot<String> s = (open: null, shown: null);
      for (final c in steps.cast<String?>()) {
        s = showInSlot(s, c);
      }
      expect([s.open, s.shown], want, reason: '$steps');
    }
  });
}
