/// What a screen can say about the heart right now.
///
/// Sealed, so a screen has to answer for all four. Only [HeartReading] carries
/// a number: there is no way to be handed a stale one.
sealed class LiveHeart {
  const LiveHeart();
}

/// Nothing is measuring and nothing will be in this workout: a phone below
/// iOS 26, Android, a refusal, or a workout session that ended by itself. The
/// app cannot tell most of these apart and does not try.
class HeartOff extends LiveHeart {
  const HeartOff();
}

/// The session is running and no reading has come yet. With no sensor worn this
/// lasts the whole workout.
class HeartWaiting extends LiveHeart {
  const HeartWaiting();
}

/// A reading less than [kStaleHeartAfter] old.
class HeartReading extends LiveHeart {
  const HeartReading(this.bpm);

  final int bpm;

  @override
  bool operator ==(Object other) => other is HeartReading && other.bpm == bpm;

  @override
  int get hashCode => bpm.hashCode;

  // No value in here: this ends up in test failures and crash reports.
  @override
  String toString() => 'HeartReading';
}

/// Readings were coming and have stopped, for now. A sensor taken off, or a
/// paused workout. The next reading goes back to [HeartReading].
class HeartLost extends LiveHeart {
  const HeartLost();
}

/// How old the newest reading may be before it is no longer shown.
///
/// On a real phone readings came about every 5 seconds, with 9 the longest gap
/// and 4 the longest a reading took to arrive. Those two at once is 13, so 15
/// does not blink on a healthy sensor and is three missed readings on a silent
/// one. Counted from when it was measured, not from when it arrived.
const Duration kStaleHeartAfter = Duration(seconds: 15);

/// Fewer readings than this is not an average, of a workout or of a part of
/// one.
const int kMinHeartReadings = 3;

/// One reading, held only while the workout is being recorded and never stored.
///
/// No `toString` that prints it, for the reason [HeartReading] has none.
class HeartSample {
  const HeartSample({required this.at, required this.bpm});

  /// When the sensor measured it.
  final DateTime at;
  final double bpm;
}
