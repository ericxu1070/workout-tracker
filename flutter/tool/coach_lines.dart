import 'dart:convert';
import 'dart:io';

import 'package:repsilon/stretch/coach_lines.dart';

void main() => stdout.writeln(
  jsonEncode({
    'voices': [
      for (final v in CoachVoice.values)
        if (v != CoachVoice.phone) v.name,
    ],
    'lines': [
      for (final MapEntry(key: words, value: say) in coachLines.entries)
        {'words': words, 'say': say, 'slug': clipSlug(words)},
    ],
  }),
);
