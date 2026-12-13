import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/supabase.dart';

import '../kotlin_app.dart';

void main() {
  test('the project is the Kotlin app\'s, per build type', () {
    final gradle = File('$kotlinApp/build.gradle.kts').readAsStringSync();
    String field(String name, int nth) => RegExp(
      'buildConfigField\\("String", "$name", "\\\\"([^\\\\]*)\\\\""\\)',
    ).allMatches(gradle).elementAt(nth).group(1)!;
    expect(
      [Project.releaseUrl, Project.releaseKey, Project.googleClientId],
      [
        field('SUPABASE_URL', 0),
        field('SUPABASE_KEY', 0),
        field('GOOGLE_CLIENT_ID', 0),
      ],
    );
    expect(
      [Project.debugUrl, Project.debugKey],
      [field('SUPABASE_URL', 1), field('SUPABASE_KEY', 1)],
    );
    expect(Project.url, Project.debugUrl);
  }, skip: withoutKotlin);
}
