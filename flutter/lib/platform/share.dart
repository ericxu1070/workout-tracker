import 'dart:io';

import 'package:flutter/services.dart';

const shareChannel = MethodChannel('dev.gzclp.tracker/share');

/// Opens the phone's share sheet with [text].
Future<void> share(String text) => shareChannel.invokeMethod('text', text);

/// Opens the phone's share sheet with [file], a picture or a video; [made]
/// for one made only to be sent, which the phone deletes afterward.
Future<void> shareFile(File file, {bool made = false}) =>
    shareChannel.invokeMethod('file', {'path': file.path, 'made': made});
