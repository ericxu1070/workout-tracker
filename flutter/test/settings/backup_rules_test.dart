import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/settings/store.dart';

void main() {
  test(
    'backups leave out only the two account files and the progress photos',
    () {
      final rules = File(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      ).readAsStringSync();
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
          'file:$progressFolder/',
        ], reason: section);
        expect(
          body.trim().split('\n').length,
          excluded.length,
          reason: section,
        );
      }
    },
  );
}
