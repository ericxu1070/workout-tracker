import 'package:repsilon/stretch/voice_pick.dart';
import 'package:flutter_test/flutter_test.dart';

Map<Object?, Object?> voice(
  String name,
  String locale, {
  String quality = 'normal',
  String latency = 'normal',
  bool network = false,
  String features = 'embeddedTts',
}) => {
  'name': name,
  'locale': locale,
  'quality': quality,
  'latency': latency,
  'network_required': network ? '1' : '0',
  'features': features,
};

void main() {
  test('the best offline voice wins over a better network voice', () {
    final voices = [
      voice(
        'en-us-x-iol-network',
        'en-US',
        quality: 'very high',
        network: true,
      ),
      voice('en-us-x-tpf-local', 'en-US', quality: 'high'),
      voice('en-us-x-sfg-local', 'en-US', quality: 'normal'),
    ];
    expect(pickVoice(voices, 'en-US'), (
      name: 'en-us-x-tpf-local',
      locale: 'en-US',
    ));
  });

  test('a voice not installed yet never wins', () {
    final voices = [
      voice(
        'en-us-x-iom-local',
        'en-US',
        quality: 'very high',
        features: 'embeddedTts\tnotInstalled',
      ),
      voice('en-us-x-tpd-local', 'en-US', quality: 'low'),
    ];
    expect(pickVoice(voices, 'en-US')?.name, 'en-us-x-tpd-local');
  });

  test('lower latency breaks a tie in quality, then the name', () {
    final voices = [
      voice('b', 'en-US', quality: 'high', latency: 'normal'),
      voice('d', 'en-US', quality: 'high', latency: 'low'),
      voice('c', 'en-US', quality: 'high', latency: 'low'),
    ];
    expect(pickVoice(voices, 'en-US')?.name, 'c');
  });

  test("the phone's English region wins, then en-US, then any English", () {
    final voices = [
      voice('us', 'en-US', quality: 'very high'),
      voice('gb', 'en-GB', quality: 'low'),
      voice('au', 'en-AU', quality: 'very high'),
      voice('fr', 'fr-FR', quality: 'very high'),
    ];
    expect(pickVoice(voices, 'en-GB')?.name, 'gb');
    expect(pickVoice(voices, 'en_GB')?.name, 'gb');
    expect(pickVoice(voices, 'en-CA')?.name, 'us');
    expect(pickVoice(voices, 'fr-FR')?.name, 'us');
    expect(pickVoice(voices, 'en')?.name, 'us');
    expect(pickVoice([voices[2], voices[3]], 'en-CA')?.name, 'au');
  });

  test('no English, offline, installed voice keeps the default', () {
    expect(pickVoice([voice('fr', 'fr-FR')], 'en-US'), isNull);
    expect(pickVoice([voice('n', 'en-US', network: true)], 'en-US'), isNull);
  });

  test('an empty or malformed list keeps the default', () {
    expect(pickVoice(null, 'en-US'), isNull);
    expect(pickVoice(const [], 'en-US'), isNull);
    expect(pickVoice('voices', 'en-US'), isNull);
    expect(
      pickVoice([
        null,
        'en-US',
        {'name': 'no locale', 'network_required': '0', 'features': ''},
        {'name': 'no network field', 'locale': 'en-US', 'features': ''},
        {'name': 7, 'locale': 'en-US', 'network_required': '0', 'features': ''},
      ], 'en-US'),
      isNull,
    );
  });

  test('a voice with unknown quality ranks below a known one', () {
    final voices = [
      voice('a', 'en-US', quality: 'unknown'),
      voice('b', 'en-US', quality: 'very low'),
    ];
    expect(pickVoice(voices, 'en-US')?.name, 'b');
  });
}
