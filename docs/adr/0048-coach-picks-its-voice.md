# 48. The stretch coach moves to Google's speech engine and picks its best offline voice

Status: Accepted. Changes the Flutter port's stretch coach on purpose (Eric, 2026-12-13); the Kotlin app keeps the engine's default voice.

## Context

The stretch coach spoke in whatever voice the phone's text-to-speech default gave it, often a low quality one, and on a Galaxy S21 the default engine is Samsung's. Eric asked for the best offline voice on the phone. `flutter_tts` 4.2.5 lists only the current engine's voices (`getVoices`): each is a map of strings, `name`, `locale` (a BCP 47 tag), `quality` and `latency` (`very low` to `very high`, or `unknown`), `network_required` (`1` or `0`) and `features` (tab separated, `notInstalled` for a voice not downloaded yet). No field names the engine, so preferring Google's voices means switching to its engine. The plugin's `setEngine` builds a new `TextToSpeech`: it drops the audio attributes, holds every later call until the new engine has started, reports a failed start as an error, and leaves the old instance running.

## Decision

- `pickVoice` (`flutter/lib/stretch/voice_pick.dart`) is a pure function of the voice list and the phone's locale. A voice qualifies when it is English, `network_required` is `0`, and `features` has no `notInstalled`. It ranks the phone's English region first (en-US when the phone is not in English), then en-US, then any English; then highest `quality`, lowest `latency`, and the name, so the choice is the same every run. Anything malformed, or no qualifying voice, gives null and the default voice stays.
- `DeviceCoach` looks once per app run, when the first coach with sound is made. If `com.google.android.tts` is installed and is not the default engine, it calls `setEngine` for it and at once `setAudioAttributesForNavigation` again, so the navigation usage reaches the new engine before any word. If Google's engine fails to start or takes more than 3 s, it goes back to the default engine the same way. Then it sets `pickVoice`'s choice with `setVoice` (`name` and `locale`, the two keys the plugin matches).
- None of this is awaited by `play` or by Start. A word cued while the engine starts waits in the plugin's queue and is spoken once it has started; a word cued before the voice is set is spoken in the engine's default voice (ADR 15). Every error keeps the voice it had.

## Consequences

- The first word of the first routine in an app run can come up to the engine's start time late, usually well under a second, when the coach moves to Google's engine.
- A word already playing on the old engine when the switch arrives finishes there; `QUEUE_FLUSH` does not reach it, so the next word could overlap it once.
- The coach overrides the engine chosen in Android's settings when Google's is installed. The plugin never shuts the old engine down, so one stays open for the app run.
- If Google's engine never reports its start, every later call waits in the plugin, including the fallback; Android reports a start or a failure, so this is not expected.
- `flutter/test/stretch/voice_pick_test.dart` pins the ranking; `flutter/test/stretch_ui/device_coach_test.dart` pins the calls on a fake `flutter_tts` channel that queues like the plugin.

## Code paths

- `flutter/lib/stretch/voice_pick.dart`
- `flutter/lib/stretch_ui/device_coach.dart`
- `flutter/test/stretch/voice_pick_test.dart`
- `flutter/test/stretch_ui/device_coach_test.dart`
