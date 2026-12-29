import 'package:flutter/material.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/coach_note.dart';
import '../../planning/domain/coach_planner.dart';
import '../../health/domain/health_access.dart';
import '../../health/presentation/health_ask_screen.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../../planning/domain/planned_movement.dart';
import '../../planning/domain/session_from_plan.dart';
import '../data/exercise_lookup.dart';
import '../domain/rest_alerts.dart';
import '../domain/rest_lengths.dart';
import '../domain/session.dart';
import '../domain/session_recorder.dart';
import '../domain/workout_library.dart';
import 'active_session_screen.dart';

/// Starts or resumes a session and puts the active screen on top.
///
/// Separated from the surface so the surface stays a widget that draws things
/// and this holds the one rule worth getting right: **an interrupted session is
/// offered back, never overwritten.**
///
/// The recorder refuses a second concurrent session, so without this a lifter
/// who force-quit mid-workout would tap "Start" and get an exception. What they
/// should get is the session they were already in.
class TrackController {
  const TrackController(
    this.recorder, {
    this.library,
    this.backup,
    this.restAlerts,
    this.restLengths,
    this.noteAfter,
    this.onAskCoach,
    this.onFeelKept,
    this.health,
  });

  final SessionRecorder recorder;

  /// The Health question, put once on the way into a new session. Null is a
  /// phone with no Apple Health.
  final HealthAccess? health;

  /// Told once the answer to "How did it feel?" is kept, so the caller's log
  /// has it before the next session is worked out from it.
  final VoidCallback? onFeelKept;

  /// What the coach says on the summary a session ends on, about the session
  /// as it was finished. Null, or a null answer, says nothing.
  final CoachNote? Function(Session finished)? noteAfter;

  /// Sends that note's question to the coach.
  final ValueChanged<String>? onAskCoach;

  /// What a movement is done on, which decides the size of a step up when the
  /// log has only one weight to go on. See `Progression.defaultStep`.
  static final ExerciseLookup _catalogue = ExerciseLookup();

  /// The lifter's saved workouts, handed to the session screen so its empty
  /// state can offer them. Null is a build with no on-device database, and the
  /// screen hides the action rather than showing one that cannot work.
  final WorkoutLibrary? library;

  /// Backup's status and actions, for the summary a session ends on. Null is
  /// a build with no server.
  final BackupHooks? backup;

  /// The buzz for a rest that ends with the phone locked. See [RestAlerts].
  final RestAlerts? restAlerts;

  /// Each movement's remembered rest length. See [RestLengths].
  final RestLengths? restLengths;

  /// Asks about Health before a session that is about to start, once ever.
  ///
  /// Before and not after: what iOS is asked decides whether a workout can run
  /// beside this session, and one is never started part way through.
  /// False when the start should be dropped: another one is being asked.
  Future<bool> _askedAboutHealth(BuildContext context) async =>
      await health?.askFirst(() async {
        if (!context.mounted) return false;
        await HealthAskScreen.show(context, health!);
        return true;
      }) ??
      true;

  /// Resumes the open session if there is one, otherwise starts a fresh one.
  Future<void> openSession(
    BuildContext context, {
    MassUnit massUnit = MassUnit.kilograms,
    VoidCallback? onDone,
    CoachPlanner? planner,
    List<Session> log = const <Session>[],
    VoidCallback? onOpenCoach,
  }) async {
    var session = await recorder.current();
    if (session == null) {
      if (!context.mounted || !await _askedAboutHealth(context)) return;
      session = await recorder.current() ?? await recorder.start();
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ActiveSessionScreen(
          recorder: recorder,
          session: session!,
          massUnit: massUnit,
          library: library,
          backup: backup,
          restAlerts: restAlerts,
          restLengths: restLengths,
          onFinished: onDone,
          planner: planner,
          log: log,
          onOpenCoach: onOpenCoach,
          noteAfter: noteAfter,
          onAskCoach: onAskCoach,
          onFeelKept: onFeelKept,
        ),
      ),
    );
  }

  /// Starts a session from a saved workout, its sets already laid out — the
  /// one-tap start from Track.
  ///
  /// **Resuming still wins**, for the same reason it does everywhere: an open
  /// session is offered back rather than overwritten. The workout's sets are
  /// seeded from what this lifter lifted last time (see `seedWorkout`), and
  /// the workout as it stands is kept on the session so it can learn from it
  /// at Finish.
  Future<void> openWorkout(
    BuildContext context,
    SavedWorkout workout, {
    MassUnit massUnit = MassUnit.kilograms,
    VoidCallback? onDone,
    CoachPlanner? planner,
    List<Session> log = const <Session>[],
    VoidCallback? onOpenCoach,
  }) async {
    var session = await recorder.current();
    if (session == null) {
      if (!context.mounted || !await _askedAboutHealth(context)) return;
      session = await recorder.current();
    }
    if (session == null) {
      await recorder.start(name: workout.name);
      session = await recorder.fillFromLibrary(
        workoutId: workout.id,
        name: workout.name,
        movements: seedWorkout(
          workout.movements,
          log,
          now: DateTime.now(),
          unit: massUnit,
          equipmentOf: (name) => _catalogue.find(name)?.equipment,
        ),
        snapshot: TemplateMovement.encode(workout.movements),
      );
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ActiveSessionScreen(
          recorder: recorder,
          session: session!,
          massUnit: massUnit,
          library: library,
          backup: backup,
          restAlerts: restAlerts,
          restLengths: restLengths,
          onFinished: onDone,
          planner: planner,
          log: log,
          onOpenCoach: onOpenCoach,
          noteAfter: noteAfter,
          onAskCoach: onAskCoach,
          onFeelKept: onFeelKept,
        ),
      ),
    );
  }

  /// Starts today's planned session, movements and targets already in.
  ///
  /// **Resuming still wins.** An open session is offered back exactly as it is
  /// for a plain start: filling a plan over the top of one somebody is halfway
  /// through would destroy the sets they had already logged, which is the worst
  /// thing this app could do.
  Future<void> openPlanned(
    BuildContext context,
    String title,
    List<PlannedMovement> movements, {
    MassUnit massUnit = MassUnit.kilograms,
    void Function(Session session)? onStarted,
    VoidCallback? onDone,
    CoachPlanner? planner,
    List<Session> log = const <Session>[],
    void Function(String replaced, PlannedMovement with_)? onSwapped,
    VoidCallback? onOpenCoach,
  }) async {
    var open = await recorder.current();
    if (open == null) {
      if (!context.mounted || !await _askedAboutHealth(context)) return;
      open = await recorder.current();
    }
    final session =
        open ?? await SessionFromPlan(recorder).start(title, movements);
    // Why each weight is what it is, for the line under the movement's name.
    final reasons = <String, String>{
      for (final m in movements)
        if (m.note != null) m.name.trim().toLowerCase(): m.note!,
    };
    if (open == null) onStarted?.call(session);

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ActiveSessionScreen(
          recorder: recorder,
          session: session,
          massUnit: massUnit,
          library: library,
          backup: backup,
          restAlerts: restAlerts,
          restLengths: restLengths,
          onFinished: onDone,
          planner: planner,
          log: log,
          reasons: reasons,
          onSwapped: onSwapped,
          onOpenCoach: onOpenCoach,
          noteAfter: noteAfter,
          onAskCoach: onAskCoach,
          onFeelKept: onFeelKept,
        ),
      ),
    );
  }
}
