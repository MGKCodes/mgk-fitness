import 'dart:async';

import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_lift/src/features/health/domain/health_access.dart';
import 'package:mgk_lift/src/features/health/domain/session_figures.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';

/// A workout that measures what it is told to.
class FakeWorkout implements LiveWorkout {
  FakeWorkout({this.figures, List<String>? calls})
    : calls = calls ?? <String>[];

  final List<String> calls;
  WorkoutFigures? figures;
  final StreamController<LiveHeart> _changes =
      StreamController<LiveHeart>.broadcast();

  @override
  LiveHeart heart = const HeartOff();

  void show(LiveHeart next) {
    heart = next;
    _changes.add(next);
  }

  @override
  Stream<LiveHeart> get heartChanges => _changes.stream;

  @override
  Future<void> start() async {
    calls.add('start');
    show(const HeartWaiting());
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<WorkoutFigures?> finish() async {
    calls.add('finish');
    show(const HeartOff());
    return figures;
  }

  @override
  Future<void> discard() async {
    calls.add('discard');
    show(const HeartOff());
  }
}

/// iOS's own question, counted.
class FakeWarmUp implements WorkoutWarmUp {
  int asked = 0;

  /// Holds the question open until it completes.
  Completer<void>? open;

  @override
  Future<void> ask() async {
    asked++;
    await open?.future;
  }

  @override
  Future<void> prepare() async {}
}

HealthAccess fakeHealth({
  bool available = true,
  FakeWarmUp? warmUp,
  HealthAnswerStore? store,
}) => HealthAccess(
  isAvailable: () async => available,
  warmUp: warmUp ?? FakeWarmUp(),
  store: store ?? InMemoryHealthAnswer(),
);

/// The real screen's recorder with a heart beside it, and what it measured
/// once the session is over. The figures in tests and plates are made up.
class HeartRecorder extends InMemorySessionRecorder {
  HeartRecorder(
    super.session, {
    this.heart = const HeartOff(),
    this.figures = SessionFigures.none,
  });

  final StreamController<LiveHeart> _changes =
      StreamController<LiveHeart>.broadcast();
  final SessionFigures figures;

  /// Holds Finish until it completes.
  Completer<void>? holding;

  @override
  LiveHeart heart;

  @override
  Stream<LiveHeart> get heartChanges => _changes.stream;

  void show(LiveHeart next) {
    heart = next;
    _changes.add(next);
  }

  @override
  Future<Session> finish({DateTime? at}) async {
    await holding?.future;
    return withFigures(await super.finish(at: at), figures);
  }
}

Session withFigures(Session s, SessionFigures figures) => Session(
  id: s.id,
  name: s.name,
  startedAt: s.startedAt,
  endedAt: s.endedAt,
  notes: s.notes,
  exercises: s.exercises,
  templateId: s.templateId,
  templateSnapshot: s.templateSnapshot,
  feel: s.feel,
  figures: figures,
);
