import 'package:flutter/foundation.dart';

import '../account/supabase.dart';

bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

/// Whether the sync folder shows. iOS has no Syncthing folder for the app
/// to write, so an iPhone keeps its own log and syncs only by the backup.
bool get hasSyncFolder => !_ios;

/// Whether Scan barcode shows. The scanner is Play services' own screen.
bool get hasBarcodeScanner => !_ios;

/// Whether a progress photo can be saved to the gallery, through
/// `Files.kt`'s MediaStore copy.
bool get hasGallerySave => !_ios;

/// Whether Sign in with Google shows. iOS needs its own OAuth client,
/// passed as `--dart-define=GOOGLE_IOS_CLIENT_ID=...`.
bool get hasGoogleSignIn => !_ios || Project.googleIosClientId.isNotEmpty;

/// Whether the Quick log notification setting shows. iOS has no ongoing
/// notification for it to post.
bool get hasQuickLog => !_ios;
