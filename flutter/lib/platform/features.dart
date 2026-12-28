import 'package:flutter/foundation.dart';

import '../account/supabase.dart';

bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

/// Whether the sync folder shows. iOS has no Syncthing folder for the app
/// to write, so an iPhone keeps its own log and syncs only by the backup.
bool get hasSyncFolder => !_ios;

/// Whether Sign in with Google shows, and with it backups and friends. A
/// build without a server or this platform's OAuth client hides them.
bool get hasGoogleSignIn {
  final p = Project.current;
  return p.exists && (_ios ? p.googleIosClientId : p.googleClientId).isNotEmpty;
}

/// Whether the Quick log notification setting shows. iOS has no ongoing
/// notification for it to post.
bool get hasQuickLog => !_ios;
