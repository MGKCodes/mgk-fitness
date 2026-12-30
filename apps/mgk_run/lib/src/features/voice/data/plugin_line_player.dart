import 'dart:io';
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'clip_run_speaker.dart';

/// The real [LinePlayer]: `just_audio` plays the line, and `audio_session`
/// turns other audio down for as long as it lasts.
///
/// **The only file that knows either plugin.** No network is used: the line is
/// written to the phone's temporary folder and played from there.
///
/// Other audio is treated as the phone's own voice treats it
/// (`plugin_run_speaker.dart`), so a run sounds the same whichever speaks: on
/// iOS a `playback` session with `duckOthers`, made active for the line and let
/// go of after it with other apps told; on Android audio focus "may duck",
/// asked for with each line and given back after. `playback` is also what
/// sounds with the ring switch on silent and, with the `audio` background mode
/// in Info.plist, with the screen locked.
///
/// Not yet heard on a phone, and the iOS side is first compiled by the release
/// build: nothing here can be built on the PC it was written on.
class PluginLinePlayer implements LinePlayer {
  AudioPlayer? _player;
  AudioSession? _session;
  Directory? _folder;
  Future<void>? _ready;

  /// Counts the lines, so each is written to a file the player is not holding.
  int _lines = 0;

  /// Counts the stops, so a line that was still being loaded is not begun.
  int _stops = 0;

  @override
  Future<void> play(Uint8List audio) async {
    final int asked = _stops;
    try {
      await (_ready ??= _prepare());
    } on Object {
      // Asked again with the next line.
      _ready = null;
      rethrow;
    }
    final File file = File('${_folder!.path}/cue-${_lines++ % 2}.mp3');
    await file.writeAsBytes(audio, flush: true);
    if (asked != _stops) return;

    if (!await _session!.setActive(true)) {
      throw StateError('The phone would not let the line be played');
    }
    try {
      await _player!.setFilePath(file.path);
      // Completes when the line has been heard, or was stopped.
      if (asked == _stops) await _player!.play();
    } finally {
      await _letGo();
    }
  }

  @override
  Future<void> stop() async {
    _stops++;
    // Ends the line's `play`, which then lets go of the audio.
    await _player?.stop();
  }

  Future<void> _prepare() async {
    final AudioSession session = await AudioSession.instance;
    await session.configure(
      const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.duckOthers,
        avAudioSessionMode: AVAudioSessionMode.voicePrompt,
        androidAudioAttributes: AndroidAudioAttributes(
          contentType: AndroidAudioContentType.speech,
          usage: AndroidAudioUsage.assistanceNavigationGuidance,
        ),
        androidAudioFocusGainType:
            AndroidAudioFocusGainType.gainTransientMayDuck,
      ),
    );
    _folder = await getTemporaryDirectory();
    _session = session;
    // The session is made active and let go of here, a line at a time. Left to
    // the player it is never let go of, and other audio stays turned down.
    _player = AudioPlayer(handleAudioSessionActivation: false);
  }

  /// Gives other audio its volume back.
  Future<void> _letGo() async {
    try {
      // A player that has finished still counts as playing, and would not
      // begin the next line.
      await _player!.stop();
      for (int attempt = 0; attempt < 2; attempt++) {
        // On iOS the phone refuses while the sound is still draining, so it is
        // asked twice, as the phone's own voice has to be.
        final bool gone = await _session!
            .setActive(
              false,
              avAudioSessionSetActiveOptions:
                  AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation,
            )
            .catchError((Object _) => false);
        if (gone) return;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    } on Object {
      // The line was said. Other audio comes back with the next one.
    }
  }
}
