import 'dart:async';

import 'package:mgk_run/src/features/voice/domain/run_speaker.dart';

/// A phone's voice that writes down what it was given.
class FakeSpeaker implements RunSpeaker {
  final List<String> said = <String>[];
  int stops = 0;

  /// Holds each line until [finish] or [stop].
  bool holding = false;
  Completer<void>? _line;

  @override
  Future<void> speak(String line) {
    said.add(line);
    if (!holding) return Future<void>.value();
    return (_line = Completer<void>()).future;
  }

  @override
  Future<void> stop() async {
    stops++;
    finish();
  }

  void finish() {
    final Completer<void>? line = _line;
    if (line != null && !line.isCompleted) line.complete();
  }
}
