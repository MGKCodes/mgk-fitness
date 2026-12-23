/// The phone's own voice.
///
/// **Speaking can fail and a run cannot.** An implementation may throw, hang or
/// do nothing, and whoever calls it has to go on as though it had been said:
/// `CueVoice` is the one that does. The plugin behind the real one is named in
/// `plugin_run_speaker.dart` and nowhere else.
abstract interface class RunSpeaker {
  /// Says [line] with other audio turned down under it, and turns it back up
  /// after. Completes when the line has been said, was cut off by [stop], or
  /// could not be said.
  Future<void> speak(String line);

  /// Cuts off the line being said and gives other audio its volume back.
  Future<void> stop();
}
