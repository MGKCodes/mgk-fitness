/// Whether the runner wants cues spoken, kept on the phone.
///
/// Off until they say otherwise. Neither method may throw: a setting that could
/// not be read is one that was never turned on.
abstract interface class VoiceSetting {
  Future<bool> read();

  Future<void> write(bool on);
}

/// Lasts for the session: tests, and the preview.
class InMemoryVoiceSetting implements VoiceSetting {
  InMemoryVoiceSetting({this.on = false});

  bool on;

  @override
  Future<bool> read() async => on;

  @override
  Future<void> write(bool on) async => this.on = on;
}
