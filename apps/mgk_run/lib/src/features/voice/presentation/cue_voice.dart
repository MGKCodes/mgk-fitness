import 'dart:async';

import '../domain/run_speaker.dart';

/// The longest a line may take before it is given up on. The longest there is
/// takes about eight seconds.
const Duration kLineLimit = Duration(seconds: 15);

/// How long a line may wait for the one before it. "Ten seconds" said six
/// seconds late is wrong.
const Duration kLineWaits = Duration(seconds: 5);

/// Says lines one at a time, and keeps the run out of reach of whatever goes
/// wrong with that.
///
/// **Nothing here throws and nothing here is waited for**, as with heart rate
/// (`a_run_never_depends_on_health_test.dart`). A line that cannot be said is
/// dropped, and so is one that has waited too long. A newer line takes the
/// place of one that is waiting, so they never pile up.
class CueVoice {
  CueVoice(this._speaker);

  final RunSpeaker _speaker;

  String? _waiting;
  Timer? _tooLate;
  bool _speaking = false;
  bool _closed = false;

  /// Says [line] when the one being said is over, or at once where the runner
  /// has just pressed something and it is the answer to that.
  void say(String line, {bool now = false}) {
    if (_closed) return;
    _waiting = line;
    _tooLate?.cancel();
    _tooLate = Timer(kLineWaits, _drop);
    if (!_speaking) {
      unawaited(_sayAll());
    } else if (now) {
      unawaited(_cut());
    }
  }

  /// Stops in the middle of what is being said, and forgets what was waiting.
  void hush() {
    _drop();
    if (_speaking) unawaited(_cut());
  }

  /// [hush], and nothing more after it.
  void close() {
    if (_closed) return;
    _closed = true;
    hush();
  }

  void _drop() {
    _waiting = null;
    _tooLate?.cancel();
    _tooLate = null;
  }

  Future<void> _sayAll() async {
    _speaking = true;
    while (!_closed && _waiting != null) {
      final String line = _waiting!;
      _drop();
      try {
        await _speaker.speak(line).timeout(kLineLimit);
      } on TimeoutException {
        unawaited(_cut());
      } catch (_) {
        // Dropped.
      }
    }
    _speaking = false;
  }

  Future<void> _cut() async {
    try {
      await _speaker.stop();
    } catch (_) {
      // Nothing to cut, or nothing that can be.
    }
  }
}
