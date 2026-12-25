import 'dart:io';

import 'package:repsilon/engine/strength_norms.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('strength_norms.dart is tool/strength-norms.txt', () {
    expect(strengthNorms, File('tool/strength-norms.txt').readAsStringSync());
  });
}
