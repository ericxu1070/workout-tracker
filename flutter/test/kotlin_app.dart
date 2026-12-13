import 'dart:io';

/// The Kotlin app, the oracle some tests compare against, until cutover
/// deletes it (`tools/cutover.sh`).
const kotlinApp = '../app';

/// The skip reason for a test that reads the Kotlin app: null while
/// [kotlinApp] is here, so the test runs.
final String? withoutKotlin = Directory(kotlinApp).existsSync()
    ? null
    : 'compares against the Kotlin app, and $kotlinApp is gone after cutover';
