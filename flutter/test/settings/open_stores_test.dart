import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/settings/keychain.dart';
import 'package:repsilon/settings/store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// The phone's settings, which answer once [unlocked].
base class _Phone extends InMemorySharedPreferencesAsync {
  _Phone(this.begun) : super.empty();

  final List<String> begun;
  final unlocked = Completer<void>();

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    begun.add('settings');
    await unlocked.future;
    return super.getPreferences(parameters, options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> begun;
  late _Phone phone;

  setUp(() {
    begun = [];
    SharedPreferencesAsyncPlatform.instance = phone = _Phone(begun);
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(KeychainStore.channel, null);
  });

  Future<String> beside() async {
    begun.add('beside');
    return 'read';
  }

  for (final fails in [false, true]) {
    test(
      'on iPhone nothing is read before the Keychain ${fails ? 'fails' : 'answers'}',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final keychain = Completer<String?>();
        messenger.setMockMethodCallHandler(KeychainStore.channel, (call) {
          begun.add('keychain ${call.method}');
          return keychain.future;
        });
        phone.unlocked.complete();
        final opened = openStores(beside);
        await pumpEventQueue();
        expect(begun, ['keychain read']);
        fails
            ? keychain.completeError(PlatformException(code: 'keychain'))
            : keychain.complete(null);
        final (stores, read) = await opened;
        expect(begun, ['keychain read', 'settings', 'settings', 'beside']);
        expect(stores.account, isA<KeychainStore>());
        expect(read, 'read');
      },
    );
  }

  test('on Android every read begins before the first one answers', () async {
    final opened = openStores(beside);
    await pumpEventQueue();
    expect(begun, unorderedEquals(['settings', 'settings', 'beside']));
    phone.unlocked.complete();
    await opened;
  });
}
