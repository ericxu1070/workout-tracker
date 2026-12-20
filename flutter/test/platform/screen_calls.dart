import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/platform/screen.dart';

/// What the app asks of the screen channel during this test, in order, as
/// method and argument, from a fake in place of `Screen.kt`.
List<(String, Object?)> screenCalls(WidgetTester tester) {
  final calls = <(String, Object?)>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(screenChannel, (call) async {
    calls.add((call.method, call.arguments));
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(screenChannel, null));
  return calls;
}
