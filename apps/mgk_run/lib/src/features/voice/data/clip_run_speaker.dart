import 'dart:async';
import 'dart:typed_data';

import '../domain/run_speaker.dart';

/// Plays one spoken line, already made into a single sound.
///
/// The plugin behind the real one is named in `plugin_line_player.dart` and
/// nowhere else.
abstract interface class LinePlayer {
  /// Plays [audio] (an MP3) with other audio turned down under it, and turns
  /// it back up after. Completes when it has been heard or was cut off by
  /// [stop]; throws if it could not be played.
  Future<void> play(Uint8List audio);

  /// Cuts off what is playing and gives other audio its volume back.
  Future<void> stop();
}

/// The [RunSpeaker] a run really has: the recorded voice where a line can be
/// made from its clips, and the phone's own voice for any line that cannot.
///
/// **A line is said by one voice or the other, never both.** The lines that
/// fall to the phone are the ones with something the clips do not cover: a
/// session the runner named themselves, a pace outside the recorded range, a
/// phone where the clips cannot be read or played.
class ClipRunSpeaker implements RunSpeaker {
  ClipRunSpeaker({
    required Future<Uint8List?> Function(String line) audioFor,
    required LinePlayer player,
    required RunSpeaker fallback,
  }) : _audioFor = audioFor,
       _player = player,
       _fallback = fallback;

  final Future<Uint8List?> Function(String line) _audioFor;
  final LinePlayer _player;
  final RunSpeaker _fallback;

  /// Counts the stops, so a line that was still being made is not begun.
  int _stops = 0;

  @override
  Future<void> speak(String line) async {
    final int asked = _stops;
    Uint8List? audio;
    try {
      audio = await _audioFor(line);
    } on Object {
      audio = null;
    }
    if (asked != _stops) return;
    if (audio == null) return _fallback.speak(line);
    try {
      await _player.play(audio);
    } on Object {
      // The player failed before the line was heard, so the phone's voice
      // says it instead of nobody.
      if (asked == _stops) return _fallback.speak(line);
    }
  }

  @override
  Future<void> stop() async {
    _stops++;
    await Future.wait(<Future<void>>[
      // Never an error, which the next line would take for its own.
      _player.stop().catchError((Object _) {}),
      _fallback.stop().catchError((Object _) {}),
    ]);
  }
}
