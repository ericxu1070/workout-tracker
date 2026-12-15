# 69. The stretch coach speaks in recorded ElevenLabs voices, Brian or Lily

Status: Accepted. Flutter port only (Eric, 2026-12-14); the Kotlin app keeps the phone's text-to-speech. Supersedes the voice choice in ADR 48: the phone's voice is now the third option and the fallback, and ADR 48 still decides how that voice is set up.

## Context

Eric listened to samples and found even the best offline phone voice (ADR 48) flat. The coach says few phrases: every library move's name, "Start", "Switch" and a "3", "2", "1" count, so they can be recorded once and shipped. He chose two ElevenLabs premade voices, Brian (`nPczCjzI2devNBz1zQrb`) and Lily (`pFZP5JQG7iQjIQuC4Bku`), on `eleven_multilingual_v2` with stability 0.6, similarity boost 0.8 and style 0.1. The account's free plan gives 10,000 characters a month and asks for credit to ElevenLabs.

## Decision

- `coachLines` (`flutter/lib/stretch/coach_lines.dart`) is the one list of phrases: each phrase the coach cues, with the text a recorded voice speaks for it ("Overhead triceps and shoulder." for "Overhead triceps & shoulder", "Three." for "3"). `clipSlug` names each clip. `flutter/tool/coach_lines.dart` prints the list as JSON for the render tool.
- `tools/render_coach_voice.py` renders each phrase in each voice through the ElevenLabs API, trims silence at both ends, and writes Ogg Opus, mono, 32 kbps, to `flutter/assets/voice/<voice>/<slug>.ogg`. `flutter/assets/voice/manifest.json` keeps a hash of each clip's voice, model, settings and text, so a re-run renders only what changed, and the raw audio is cached outside the repo, so re-encoding spends nothing. It prints the characters a run would spend and stops over 3,000. The key comes only from `ELEVENLABS_API_KEY`.
- The coach plays clips with `just_audio`, which has no Linux plugin, so the desktop build needs no GStreamer. `audio_session` sets navigation-guidance speech attributes and transient focus that ducks music, as the phone voice does, and gives focus back when a clip ends or stops. Each cue loads its clip and plays it when the player cues it; a new cue cuts the clip still playing, as `QUEUE_FLUSH` cut the phone voice. A finished clip pauses the player, so the next clip's `play` asks for focus again.
- A phrase with no clip, or a clip that fails to load or play, is spoken by the phone voice for that phrase only. The phone voice and its ADR 48 engine switch start on the first such phrase, so with a recorded voice and the library's moves it never starts.
- Stretching settings offer "Coach voice": Brian, Lily or Phone voice, Brian by default, saved in the prefs as `coach_voice` (not in the log; the Kotlin app has no such key). The group's footer credits "Voice by ElevenLabs."

## Consequences

- A new library move fails `flutter/test/stretch/coach_lines_test.dart` until its name is in `coachLines` and rendered in both voices; the same test checks every clip, the manifest and the pubspec's asset folders.
- On a Galaxy S21 (debug build) a clip starts 63 to 182 ms after its cue, median about 80 ms. The first clip of a routine, the first move's name, starts about 0.8 to 1 s late while the player loads for the first time; it still lands early in the 8 s get-ready.
- Whether an iOS build plays Ogg Opus is not checked; if it cannot, each phrase falls back to the phone voice.
- The two voices cost 2,080 characters to render and add about 540 KiB to the app.
- ADR 48's `setEngine` path is not dead: Phone voice and the fallback still use it.
- `flutter/test/stretch_ui/device_coach_test.dart` pins the clip order and timing on a fake player, the fallback and the hush.

## Code paths

- `flutter/lib/stretch/coach_lines.dart`
- `flutter/lib/stretch_ui/device_coach.dart`
- `flutter/lib/settings/prefs.dart` (`coachVoice`)
- `flutter/lib/settings_ui/settings_screen.dart` (Coach voice)
- `flutter/tool/coach_lines.dart`
- `tools/render_coach_voice.py`
- `flutter/assets/voice/`
- `flutter/test/stretch/coach_lines_test.dart`
- `flutter/test/stretch_ui/device_coach_test.dart`
