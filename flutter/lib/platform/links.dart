import 'package:flutter/services.dart';

const linksChannel = MethodChannel('dev.gzclp.tracker/links');

/// Opens [url] in the phone's browser; false where no app or channel can.
Future<bool> openLink(String url) async {
  try {
    return await linksChannel.invokeMethod<bool>('open', url) ?? false;
  } on MissingPluginException {
    return false;
  }
}
