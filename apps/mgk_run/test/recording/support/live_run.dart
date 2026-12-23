import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_run_recorder.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_units/mgk_units.dart';

/// A run whose clock, pace, heart rate and save a test or a plate decides.
class LiveRun extends FakeRunRecorder {
  LiveRun._(this._clock, {super.trace, super.failsWith, super.acquireAfter})
    : super(interval: const Duration(milliseconds: 20), now: () => _clock.now);

  factory LiveRun({
    Duration pace = const Duration(minutes: 5, seconds: 30),
    Duration lasting = const Duration(minutes: 40),
    RecorderProblem? failsWith,
    Duration acquireAfter = Duration.zero,
  }) => LiveRun._(
    _Clock(),
    trace: loopAt(pace, lasting),
    failsWith: failsWith,
    acquireAfter: acquireAfter,
  );

  final _Clock _clock;
  final StreamController<LiveHeart> _beats =
      StreamController<LiveHeart>.broadcast();
  LiveHeart _heart = const HeartOff();

  @override
  LiveHeart get heart => _heart;

  @override
  Stream<LiveHeart> get heartChanges => _beats.stream;

  /// What the sensor says from here on.
  void beat(LiveHeart next) {
    _heart = next;
    _beats.add(next);
  }

  /// Held open, Finish stays busy for as long as somebody wants to look.
  Completer<void>? saving;

  @override
  Future<void> stop() async {
    await saving?.future;
    await super.stop();
  }

  /// Runs for [time], three points to a frame.
  Future<void> run(WidgetTester tester, Duration time) async {
    await tester.pump();
    for (int s = 0; s < time.inSeconds; s += 9) {
      _clock.now = _clock.now.add(const Duration(seconds: 9));
      await tester.pump(const Duration(milliseconds: 60));
    }
    // The screen's own second, for whatever only the clock moves.
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Time going by with no fix arriving.
  Future<void> silence(WidgetTester tester, Duration time) async {
    // Whatever is left of the trace arrives first.
    await tester.pump(const Duration(milliseconds: 100));
    _clock.now = _clock.now.add(time);
    await tester.pump(const Duration(seconds: 1));
    // And the bars empty.
    await tester.pump(const Duration(milliseconds: 400));
  }
}

class _Clock {
  DateTime now = DateTime(2026, 1, 1, 8);
}

/// A wobbly loop run at [pace] throughout, a fix every three seconds.
List<RunPoint> loopAt(Duration pace, Duration lasting) {
  const double lat = 51.5450, lng = -0.1500, radius = 330;
  const double perDegree = 111320;
  final double shrink = math.cos(lat * math.pi / 180);
  final DateTime start = DateTime(2026, 1, 1, 8);
  final double metersPerFix = 3000 / pace.inSeconds;

  (double, double) at(double t) {
    final double r =
        radius * (1 + 0.24 * math.sin(t * 2) + 0.10 * math.sin(t * 5 + 0.7));
    return (r * math.sin(t), r * math.cos(t));
  }

  final List<RunPoint> points = <RunPoint>[];
  double t = 0, carried = metersPerFix;
  (double, double) here = at(0);
  while (points.length * 3 <= lasting.inSeconds) {
    if (carried >= metersPerFix) {
      carried -= metersPerFix;
      points.add(
        RunPoint(
          latitude: lat + here.$1 / perDegree,
          longitude: lng + here.$2 / (perDegree * shrink),
          accuracyMeters: 5,
          altitudeMeters: 40 + 12 * math.sin(t),
          timestamp: start.add(Duration(seconds: points.length * 3)),
        ),
      );
    }
    t += 0.0005;
    final (double, double) next = at(t);
    carried += math.sqrt(
      math.pow(next.$1 - here.$1, 2) + math.pow(next.$2 - here.$2, 2),
    );
    here = next;
  }
  return points;
}

/// A runner whose 5k is 24:30.
final TrainingPaces livePaces = TrainingPaces.fromRace(
  Distance.meters(5000),
  const Duration(minutes: 24, seconds: 30),
);

/// A session as the app stores one, with its steps.
PlannedSession liveSession(
  SessionKind kind,
  double meters, {
  bool paced = true,
}) => withDerivedSteps(
  PlannedSession(
    weekday: DateTime.thursday,
    kind: kind,
    distanceMeters: meters,
  ),
  paced ? livePaces : null,
);
