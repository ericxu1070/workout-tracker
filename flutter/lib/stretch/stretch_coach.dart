import 'stretch_schedule.dart';

/// Plays the player's cues: a tap when haptics are on and, when sound is on,
/// the words spoken or a short tone.
abstract interface class StretchCoach {
  void play(Cue cue);

  /// Cuts off anything still being said: on pause, skip, or leaving.
  void hush();

  void close();
}
