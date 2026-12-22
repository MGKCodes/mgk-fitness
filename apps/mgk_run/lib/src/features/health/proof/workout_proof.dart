/// The heart rate proof: one live workout session, started by this app.
///
/// See docs/heart-rate-proof.md. An interface so the screen can be drawn
/// against a fake, since the real half only exists on an iPhone.
abstract interface class WorkoutProof {
  /// Whether this phone can run a live workout at all: iOS 26 or later, with
  /// Health.
  Future<bool> isAvailable();

  Future<ProofAuthorization> requestAuthorization();

  /// Starts an outdoor run and resolves with when it started.
  Future<DateTime> start();

  /// Ends the session and saves the workout to Health.
  Future<ProofSummary> end();

  /// Ends the session and saves nothing. With no session running it ends one
  /// iOS kept alive after the app was closed. False when there was neither.
  Future<bool> discard();

  Stream<ProofEvent> get events;
}

/// What the permission request came back with.
///
/// [asked] is that the request was handled. iOS says whether the app may save
/// and never whether it may read, so there is no read answer to carry.
class ProofAuthorization {
  const ProofAuthorization({
    required this.asked,
    required this.canSaveWorkouts,
  });

  final bool asked;

  /// "yes", "no" or "not asked".
  final String canSaveWorkouts;
}

/// The finished workout. **A figure Health had nothing for is null, never 0.**
class ProofSummary {
  const ProofSummary({
    required this.saved,
    this.averageBpm,
    this.maximumBpm,
    this.activeKilocalories,
    this.duration,
  });

  /// "yes", "no", or "unknown" when HealthKit reported neither a workout nor
  /// an error and none was found by looking.
  final String saved;
  final double? averageBpm;
  final double? maximumBpm;
  final double? activeKilocalories;
  final Duration? duration;
}

sealed class ProofEvent {
  const ProofEvent();
}

class ProofState extends ProofEvent {
  const ProofState({required this.from, required this.to});
  final String from;
  final String to;
}

class ProofHeartRate extends ProofEvent {
  const ProofHeartRate({
    required this.bpm,
    required this.measuredAt,
    required this.receivedAt,
  });
  final double bpm;

  /// When the sensor measured it.
  final DateTime measuredAt;

  /// When HealthKit handed it to the app. Long after [measuredAt] means the
  /// app was suspended, or the reading was held back.
  final DateTime receivedAt;
}

class ProofEnergy extends ProofEvent {
  const ProofEnergy(this.activeKilocalories);
  final double activeKilocalories;
}

/// Who measured the latest sample. Any part can be missing.
class ProofSource extends ProofEvent {
  const ProofSource({
    this.app,
    this.product,
    this.device,
    this.model,
    this.maker,
  });
  final String? app;
  final String? product;
  final String? device;
  final String? model;
  final String? maker;

  String get described {
    final parts = <String>[
      if (app != null) 'source $app',
      if (product != null) 'product $product',
      if (device != null) 'device $device',
      if (model != null) 'model $model',
      if (maker != null) 'maker $maker',
    ];
    return parts.isEmpty ? 'not named' : parts.join(', ');
  }
}

class ProofError extends ProofEvent {
  const ProofError({
    required this.step,
    required this.domain,
    required this.code,
    required this.message,
  });
  final String step;
  final String domain;
  final int code;
  final String message;
}

/// The session failed or ended without being asked to. Nothing was saved.
class ProofLost extends ProofEvent {
  const ProofLost(this.message);
  final String message;
}

class ProofNote extends ProofEvent {
  const ProofNote(this.message);
  final String message;
}
