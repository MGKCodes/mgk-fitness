import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_tts/flutter_tts.dart';

import '../domain/run_speaker.dart';
import '../domain/voice_choice.dart';

/// The real [RunSpeaker]: the phone's text to speech, through `flutter_tts`.
///
/// **The only file that knows the plugin.** No network is used: the voice is one
/// the phone already has. On an iPhone that is the best English one installed
/// ([betterVoice]), since the one every iPhone ships with sounds like a
/// machine and the better ones are a free download in the phone's settings.
///
/// How other audio is turned down, read from the plugin's own source (4.2.5):
/// on iOS its audio session is `playback` with `duckOthers`, which starts with
/// a line and is let go of when the line ends; on Android it asks for audio
/// focus "may duck" with each line and gives it back after. `playback` is also
/// what sounds with the ring switch on silent and, with the `audio` background
/// mode in Info.plist, with the screen locked. On Android the recording's own
/// foreground service is what allows it with the screen locked.
class PluginRunSpeaker implements RunSpeaker {
  FlutterTts? _tts;
  Future<void>? _ready;

  /// The line being said.
  Completer<void>? _line;

  /// A [stop] on its way. The next line waits for it, or letting go of the
  /// audio would let go of that line's.
  Future<void>? _stopping;

  /// Counts the stops, so a line that was still getting ready is not begun.
  int _stops = 0;

  @override
  Future<void> speak(String line) async {
    await _stopping;
    final int asked = _stops;
    try {
      await (_ready ??= _prepare());
    } on Object {
      // Asked again with the next line.
      _ready = null;
      rethrow;
    }
    if (asked != _stops) return;

    final Completer<void> said = _line = Completer<void>();
    final Object? begun = await _tts!.speak(line, focus: true);
    if (begun != 1) _ended();
    return said.future;
  }

  @override
  Future<void> stop() {
    _stops++;
    // Never an error, which the next line would take for its own.
    return _stopping = _stop().catchError((Object _) {});
  }

  Future<void> _stop() async {
    final FlutterTts? tts = _tts;
    final Completer<void>? line = _line;
    if (tts == null || line == null || line.isCompleted) return;
    await tts.stop().timeout(const Duration(seconds: 1));
    // The phone says that it has stopped. If it does not, go on without.
    await line.future.timeout(
      const Duration(milliseconds: 400),
      onTimeout: _ended,
    );
    if (!Platform.isIOS) return;
    // On iOS the plugin gives other audio its volume back when a line ends and
    // not when one is cut off. The phone refuses while the sound is still
    // draining, so it is asked twice.
    if (await tts.setSharedInstance(false) == 1) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await tts.setSharedInstance(false);
  }

  Future<void> _prepare() async {
    final FlutterTts tts = FlutterTts();
    tts
      ..setCompletionHandler(_ended)
      ..setCancelHandler(_ended)
      ..setErrorHandler((_) => _ended());
    // The lines are in English. A phone with no English voice, or no speech at
    // all, says nothing.
    if (await tts.isLanguageAvailable('en') != true) {
      throw StateError('No English voice on this phone');
    }
    if (!Platform.localeName.startsWith('en')) await tts.setLanguage('en-GB');
    if (Platform.isIOS) {
      await tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        <IosTextToSpeechAudioCategoryOptions>[
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
        IosTextToSpeechAudioMode.voicePrompt,
      );
      await _useTheBestVoice(tts);
    }
    _tts = tts;
  }

  /// A better voice where the runner has downloaded one. Read once, when the
  /// first line is spoken, so a voice downloaded since is heard from the next
  /// time the app is opened.
  Future<void> _useTheBestVoice(FlutterTts tts) async {
    try {
      final Object? voices = await tts.getVoices;
      if (voices is! List) return;
      final String locale = Platform.localeName;
      final Map<String, String>? voice = betterVoice(
        voices,
        region: locale.startsWith('en') ? locale.split('.').first : 'en-GB',
      );
      if (voice != null) await tts.setVoice(voice);
    } on Object {
      // The phone's own voice, as before. A list that cannot be read is no
      // reason to say nothing.
    }
  }

  void _ended() {
    final Completer<void>? line = _line;
    if (line != null && !line.isCompleted) line.complete();
  }
}
