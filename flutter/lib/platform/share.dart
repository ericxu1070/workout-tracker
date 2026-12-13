import 'package:flutter/services.dart';

const shareChannel = MethodChannel('dev.gzclp.tracker/share');

/// Opens the phone's share sheet with [text].
Future<void> share(String text) => shareChannel.invokeMethod('text', text);
