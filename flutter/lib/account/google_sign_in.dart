import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'supabase.dart';

/// A Google ID token, requested with the SHA-256 of [nonce].
typedef GoogleId = ({String idToken, String nonce});

/// Sign in with Google on the channel `GoogleSignIn.kt` answers through
/// Credential Manager and `GoogleSignIn.swift` through the system's web
/// sign-in: the same nonce flow as the Kotlin app's `account/GoogleSignIn.kt`.
abstract final class GoogleSignIn {
  static const channel = MethodChannel('dev.gzclp.tracker/google_sign_in');

  /// Google's account sheet; throws [SignInCancelled] when the user backs
  /// out.
  static Future<GoogleId> request() async {
    try {
      final r = await channel.invokeMapMethod<String, String>(
        'request',
        defaultTargetPlatform == TargetPlatform.iOS
            ? Project.current.googleIosClientId
            : Project.current.googleClientId,
      );
      return (idToken: r!['idToken']!, nonce: r['nonce']!);
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw const SignInCancelled();
      if (e.code == 'offline') throw offline;
      rethrow;
    }
  }

  /// After signing out, so the next sign-in asks which account.
  static Future<void> forget() async {
    try {
      await channel.invokeMethod<void>('forget');
    } on Object {
      return;
    }
  }
}
