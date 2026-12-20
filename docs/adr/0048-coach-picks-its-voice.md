# 48. The stretch coach moves to Google's speech engine and picks its best offline voice

Status: Accepted. Changes the Flutter port's stretch coach on purpose (Eric, 2026-12-13); the Kotlin app keeps the engine's default voice. Its voice choice is superseded by ADR 69: this engine and voice now serve Phone voice and the fallback for a phrase with no recorded clip.

## Context

The stretch coach spoke in whatever voice the phone's text-to-speech default gave it, often a low quality one, and on a Galaxy S21 the default engine is Samsung's. Eric asked for the best offline voice on the phone. `flutter_tts` 4.2.5 lists only the current engine's voices (`getVoices`): each is a map of strings, `name`, `locale` (a BCP 47 tag), `quality` and `latency` (`very low` to `very high`, or `unknown`), `network_required` (`1` or `0`) and `features` (tab separated, `notInstalled` for a voice not downloaded yet). No field names the engine, so preferring Google's voices means switching to its engine. The plugin's `setEngine` builds a new `TextToSpeech`: it drops the audio attributes, holds every later call until the new engine has started, reports a failed start as an error, and leaves the old instance running. It runs the held calls from a plain list while iterating it, so a held call that starts an engine again (a second `setEngine`, or a `speak` on an engine that failed to start) makes the next held call add to that list mid-iteration, which throws.

## Decision

- `pickVoice` (`flutter/lib/stretch/voice_pick.dart`) is a pure function of the voice list and the phone's locale. A voice qualifies when it is English, `network_required` is `0`, and `features` has no `notInstalled`. It ranks the phone's English region first (en-US when the phone is not in English), then en-US, then any English; then highest `quality`, lowest `latency`, and the name, so the choice is the same every run. Anything malformed, or no qualifying voice, gives null and the default voice stays.
- `DeviceCoach` settles the engine once per app run, when the first coach with sound is made. If `com.google.android.tts` is installed and is not the default engine, it calls `setEngine` for it and at once `setAudioAttributesForNavigation` again, so the navigation usage reaches the new engine before any word. If Google's engine reports a failed start, it goes back to the default engine the same way. It never sends a `setEngine` while another is starting, so there is no timeout: a fallback sent during a slow start would wait behind it in the plugin anyway, and running it from the held list throws.
- Until the engine is settled the coach sends no `speak`: like the Kotlin coach while its voice starts up (ADR 15), it keeps the last words cued and says them once the engine has started, and `hush` drops them. Each word it keeps still gets its tap and a click, so the timing is heard while the engine starts. The coach is made when the player opens, so the switch starts as it says the first move's name, a get-ready count before "Start". With no switch to make this lasts one round trip to the plugin.
- Then it sets `pickVoice`'s choice with `setVoice` (`name` and `locale`, the two keys the plugin matches). A word cued before the voice is set is spoken in the engine's default voice. Nothing here is awaited by `play` or by Start, and every error keeps the engine and voice it had.

## Consequences

- When the coach moves to Google's engine, the words cued during its start (usually well under a second) come late, and only the last of them is said, as `QUEUE_FLUSH` would have left it anyway.
- The coach overrides the engine chosen in Android's settings when Google's is installed. The plugin never shuts the old engine down, so one stays open for the app run.
- If Google's engine never reported its start, the coach would say no words for the rest of the app run, but every cue would still tap (with Haptics on) and click. Android reports a start or a failure, so this is not expected.
- `flutter/test/stretch/voice_pick_test.dart` pins the ranking; `flutter/test/stretch_ui/device_coach_test.dart` pins the calls on a fake `flutter_tts` channel that holds calls during a start like the plugin.

## Code paths

- `flutter/lib/stretch/voice_pick.dart`
- `flutter/lib/stretch_ui/device_coach.dart`
- `flutter/test/stretch/voice_pick_test.dart`
- `flutter/test/stretch_ui/device_coach_test.dart`
