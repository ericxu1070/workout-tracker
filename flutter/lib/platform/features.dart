import 'package:flutter/foundation.dart';

import '../account/supabase.dart';

bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

/// Whether the sync folder shows. iOS has no Syncthing folder for the app
/// to write, so an iPhone keeps its own log and syncs only by the backup.
bool get hasSyncFolder => !_ios;

/// Whether Sign in with Google shows. iOS needs its own OAuth client
/// ([Project.googleIosClientId]); a build with an empty one hides it.
bool get hasGoogleSignIn => !_ios || Project.googleIosClientId.isNotEmpty;

/// Whether the Quick log notification setting shows. iOS has no ongoing
/// notification for it to post.
bool get hasQuickLog => !_ios;
