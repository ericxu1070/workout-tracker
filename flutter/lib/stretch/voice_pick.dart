typedef Voice = ({String name, String locale});

const _quality = ['very low', 'low', 'normal', 'high', 'very high'];
const _latency = ['very high', 'high', 'normal', 'low', 'very low'];

/// The best voice in `flutter_tts`'s Android `getVoices` list for the coach:
/// English, offline, installed, nearest the phone's region, then highest
/// quality, then lowest latency. Null keeps the engine's default voice.
Voice? pickVoice(Object? voices, String phoneLocale) {
  final target = switch (_region(phoneLocale)) {
    ('en', final region) when region.isNotEmpty => region,
    _ => 'us',
  };
  final ranked =
      [
        if (voices is List)
          for (final v in voices)
            if (v
                case {
                  'name': final String name,
                  'locale': final String locale,
                  'network_required': '0',
                  'features': final String features,
                }
                when _region(locale).$1 == 'en' &&
                    !features.split('\t').contains('notInstalled'))
              (
                voice: (name: name, locale: locale),
                place: switch (_region(locale).$2) {
                  final r when r == target => 0,
                  'us' => 1,
                  _ => 2,
                },
                quality: _quality.indexOf('${v['quality']}'),
                latency: _latency.indexOf('${v['latency']}'),
              ),
      ]..sort(
        (a, b) => [
          a.place.compareTo(b.place),
          b.quality.compareTo(a.quality),
          b.latency.compareTo(a.latency),
          a.voice.name.compareTo(b.voice.name),
        ].firstWhere((c) => c != 0, orElse: () => 0),
      );
  return ranked.firstOrNull?.voice;
}

(String, String) _region(String tag) {
  final parts = tag.toLowerCase().split(RegExp('[-_]'));
  return (parts.first, parts.length > 1 ? parts[1] : '');
}
