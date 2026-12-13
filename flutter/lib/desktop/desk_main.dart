import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/store.dart';
import 'dashboard.dart';
import 'watch.dart';

/// Runs the dashboard over `~/GZCLP/gzclp-log.jsonl`, or the log at the
/// first argument, in the live Omarchy theme.
Future<void> runDesk(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final home = Platform.environment['HOME'] ?? '';
  final path = args.isNotEmpty
      ? File(args.first).absolute.path
      : '$home/GZCLP/gzclp-log.jsonl';
  final cache = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(),
  );
  runApp(
    DeskApp(
      log: LogFeed(path),
      theme: ThemeFeed('$home/.local/state/omarchy/current'),
      prefs: SharedPrefsStore(cache, 'desk.'),
      path: home.isNotEmpty && path.startsWith('$home/')
          ? '~${path.substring(home.length)}'
          : path,
    ),
  );
}
