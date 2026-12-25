import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/scanner.dart';

void main() {
  test('a scanner that cannot start logs the reason the phone gave', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      Scanner.channel,
      (call) async => throw PlatformException(
        code: 'cannot_start',
        message: 'java.lang.NoSuchMethodError: zza',
      ),
    );
    final printed = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    addTearDown(() {
      debugPrint = print;
      messenger.setMockMethodCallHandler(Scanner.channel, null);
    });

    expect(await Scanner.scan(), const ScanCannotStart());
    expect(printed, [
      'Scanner could not start: cannot_start java.lang.NoSuchMethodError: zza',
    ]);
  });
}
