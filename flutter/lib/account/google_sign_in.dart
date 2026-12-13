import 'package:flutter/services.dart';

import 'supabase.dart';

/// A Google ID token, requested with the SHA-256 of [nonce].
typedef GoogleId = ({String idToken, String nonce});

/// Sign in with Google through Credential Manager, on the channel
/// `GoogleSignIn.kt` answers: the same client id and nonce flow as the
/// Kotlin app's `account/GoogleSignIn.kt`.
abstract final class GoogleSignIn {
  static const channel = MethodChannel('dev.gzclp.tracker/google_sign_in');

  /// Google's account sheet; throws [SignInCancelled] when the user backs
  /// out.
  static Future<GoogleId> request() async {
    try {
      final r = await channel.invokeMapMethod<String, String>(
        'request',
        Project.googleClientId,
      );
      return (idToken: r!['idToken']!, nonce: r['nonce']!);
    } on PlatformException catch (e) {
      if (e.code == 'cancelled') throw const SignInCancelled();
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
