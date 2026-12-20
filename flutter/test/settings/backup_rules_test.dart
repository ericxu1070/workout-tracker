import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/linked_shelf.dart'
    show copiesFolder, linkedFolder;
import 'package:repsilon/account/progress_photos.dart' show progressFolder;
import 'package:repsilon/settings/store.dart';

void main() {
  test('backups leave out the two account files and the app\'s copies of '
      'picked progress photos (ADR 106), the only photos in its files', () {
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    for (final section in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$section>(.*?)</$section>',
        dotAll: true,
      ).firstMatch(rules)![1]!;
      final excluded = [
        for (final m in RegExp(
          r'<exclude domain="(\w+)" path="([^"]+)" />',
        ).allMatches(body))
          '${m[1]}:${m[2]}',
      ];
      expect(excluded, [
        'sharedpref:account.xml',
        'sharedpref:$accountFile.xml',
        'file:$progressFolder/$copiesFolder/',
        'file:$progressFolder/$linkedFolder/',
      ], reason: section);
      expect(body.trim().split('\n').length, excluded.length, reason: section);
    }
  });
}
