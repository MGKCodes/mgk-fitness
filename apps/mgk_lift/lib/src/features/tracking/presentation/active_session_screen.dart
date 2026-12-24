import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../coaching/domain/coach_note.dart';
import '../../onboarding/domain/walkthrough_spot.dart';
import '../data/exercise_lookup.dart';
import '../domain/previous_performance.dart';
import '../domain/progression.dart';
import '../domain/rest_alerts.dart';
import '../domain/rest_lengths.dart';
import '../domain/rest_timer.dart';
import '../../planning/domain/coach_planner.dart';
import '../../planning/domain/planned_movement.dart';
import '../../planning/presentation/swap_sheet.dart';
import '../../stats/domain/training_stats.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../domain/session.dart';
import '../domain/session_recorder.dart';
import '../domain/session_summary.dart';
import '../domain/workout_library.dart';
import '../../stats/presentation/exercise_stats_screen.dart';
import 'exercise_picker_sheet.dart';
import 'finish_sheet.dart';
import 'session_header.dart';
import 'session_layout.dart';
import 'session_lines.dart';
import 'session_menus.dart';
import 'session_parts.dart';
import 'session_summary_screen.dart';
import 'set_foot.dart';
import 'set_number_field.dart';
import 'workout_library_screen.dart';

/// The screen you are looking at while standing at a rack.
///
/// Everything here is designed around one fact: **the lifter is between sets and
/// does not want to be here.** So the common path is one press on *Log set*:
/// weight and reps are already carried forward, and typing is the exception.
///
/// ## One sheet, one set
///
/// The whole session stays in view as a sheet, a row to a lift and a square to
/// a set (decision 0012), and **one set is in hand** under it with its weight
/// and its reps. Logging it takes the next one up; pressing any square takes
/// that set in hand instead, logged or not. It used to be a list of cards with
/// every set's fields on it, two thousand pixels of scrolling for six lifts,
/// with the one being done usually off the screen.
///
/// No spinner blocks a set being logged. Every write goes to the on-device
/// database and returns; the network is not consulted and cannot fail here.
///
/// ## The screen answers before the disk does
///
/// A change shows the moment it is made and is written behind it, through one
/// queue, in order. Storage's answer is adopted when the queue runs dry — an
/// earlier answer arriving while later changes are still queued would put back
/// what the lifter just changed.
class ActiveSessionScreen extends StatefulWidget {
  const ActiveSessionScreen({
    super.key,
    required this.recorder,
    required this.session,
    this.massUnit = MassUnit.kilograms,
    this.lookup,
    this.library,
    this.backup,
    this.onFinished,
    this.planner,
    this.log = const <Session>[],
    this.reasons = const <String, String>{},
    this.onSwapped,
    this.onOpenCoach,
    this.noteAfter,
    this.onAskCoach,
    this.startRestOnOpen = false,
    this.restElapsedOnOpen = Duration.zero,
    this.now,
    this.editing = false,
    this.restAlerts,
    this.restLengths,
  });

  /// The buzz for a rest that ends while the phone is locked or the app is in
  /// the background. Null is a build (or a test) with no notifications, where
  /// the timer works exactly as it always did: on screen, and buzzing only
  /// while looked at.
  final RestAlerts? restAlerts;

  /// Each movement's rest length, as this lifter last left it. Null starts
  /// every rest at the session's length, as before.
  final RestLengths? restLengths;

  /// Fixing a session that already happened, rather than logging one.
  ///
  /// The same sheet, limits and input rules. The recorder is one aimed at that
  /// session (`DriftSessionRecorder.editing`), so every change is written as
  /// it is made. What changes is around the sheet: no clock and no rest, the
  /// date where the elapsed time was, **Done** where Finish was, and nothing
  /// that would discard or save a copy. Leaving, by Done or by back, saves:
  /// unticked sets go, as they do at Finish.
  final bool editing;

  final SessionRecorder recorder;

  /// The session as it stood when this screen opened. Kept fresh from here on.
  final Session session;

  /// What the lifter works in. Storage stays kilograms regardless — this only
  /// decides what the fields show and how a typed number is read.
  final MassUnit massUnit;

  /// The 266-movement catalogue, for form images and muscle groups. Injected so
  /// a test can pass a small one instead of loading the lot.
  final ExerciseLookup? lookup;

  /// The lifter's saved workouts. **Null hides both library actions** rather
  /// than showing ones that cannot work — the same rule every other optional
  /// dependency in this app follows, and the honest state for a build with no
  /// on-device database.
  final WorkoutLibrary? library;

  /// Handed to the summary, which says whether this session is backed up.
  final BackupHooks? backup;

  /// Called after a session is finished or discarded, so the caller can reload.
  final VoidCallback? onFinished;

  /// The coach, for swapping a movement mid-session. Null hides the action.
  final CoachPlanner? planner;

  /// Finished sessions, so a suggested replacement's target can be derived from
  /// what this lifter has actually lifted — and so each movement can say what
  /// was lifted on it last time, and seed its first set with it.
  final List<Session> log;

  /// Why a movement opened at the weight it did, by its name in lower case,
  /// for a session started from a plan, which knows the reps the plan asked
  /// for and this screen does not. A session from a saved workout works the
  /// same line out for itself from the workout it kept.
  final Map<String, String> reasons;

  /// Reports a swap that was accepted, so the plan can record that they did
  /// something other than what it asked for. Without this the plan would go on
  /// claiming a movement they replaced.
  final void Function(String replaced, PlannedMovement with_)? onSwapped;

  /// Opens the coach, from the mark at the head of this screen and from the summary
  /// it ends on: the tabs are covered here, so the Coach tab is out of reach.
  /// **Null hides the action**, which is the same rule [planner] and [library]
  /// follow.
  final VoidCallback? onOpenCoach;

  /// What the coach says on the summary, worked out from the session as it
  /// was finished: it is asked at Finish, not before, because the note is
  /// about sets that are still being done until then.
  final CoachNote? Function(Session finished)? noteAfter;

  /// Sends the summary note's question to the coach.
  final ValueChanged<String>? onAskCoach;

  /// Opens already resting. **For the preview harness only** — rest is never
  /// restored from disk, so a screenshot of the bar is otherwise unreachable
  /// without driving a tap.
  @visibleForTesting
  final bool startRestOnOpen;

  /// How far into that rest to open. **Preview only**, for the same reason as
  /// [startRestOnOpen]: a rest past zero (the counting-up dock) is otherwise
  /// reachable only by waiting it out.
  @visibleForTesting
  final Duration restElapsedOnOpen;

  /// What "now" is, for the elapsed clock. Injected so a test or the preview
  /// harness can pin it — same convention as [PhotosSurface.now]. Null means
  /// the real clock, which is every case outside a test.
  final DateTime? now;

  @override
  State<ActiveSessionScreen> createState() => _ActiveSessionScreenState();
}

class _ActiveSessionScreenState extends State<ActiveSessionScreen>
    with WidgetsBindingObserver {
  late Session _session = widget.session;
  late final ExerciseLookup _lookup = widget.lookup ?? ExerciseLookup();

  /// The clock, **on its own**. It ticks every second and only the two things
  /// reading it — the elapsed figure and the rest bar — redraw. It used to be a
  /// `setState` on the whole screen, which rebuilt every card, every field and
  /// every "last time" line once a second for the length of a session.
  late final ValueNotifier<DateTime> _clock = ValueNotifier<DateTime>(
    widget.now ?? DateTime.now(),
  );
  Timer? _ticker;

  /// The rest since the last set was ticked. Null when nothing is resting.
  ///
  /// Held on the screen rather than in the session, because rest is not part of
  /// what happened: it is not written to the database, and reopening a recovered
  /// session should not resume a countdown from an hour ago.
  RestTimer? _rest;

  /// Whether the buzz for this rest has already gone off, so a timer sitting at
  /// zero does not vibrate once a second until it is dismissed.
  bool _restAlerted = false;

  /// How long the next rest runs for when the movement has no length of its
  /// own. Starts at the default and follows the lifter's adjustments — see
  /// [_adjustRest].
  Duration _restLength = RestTimer.defaultRest;

  /// Each movement's rest, as this lifter last left it, keyed by lowercased
  /// name. Loaded once when the screen opens; see [RestLengths].
  Map<String, Duration> _restLengths = <String, Duration>{};

  /// The movement whose set started the running rest, so an adjustment is
  /// remembered against the right one.
  String? _restMovement;

  /// Whether a background alert is scheduled right now, so leaving the screen
  /// can withdraw it.
  bool _alertScheduled = false;

  /// Whether this screen has already considered offering rest alerts — once a
  /// session at most, and in practice once ever. See [_offerRestAlerts].
  bool _consideredAlerts = false;

  /// Each movement's top set before this session, by lower-cased name, read
  /// from the log the first time the movement is ticked. Null is a movement
  /// never done with weight on it: nothing to beat.
  final Map<String, TopSet?> _bestBefore = <String, TopSet?>{};

  /// The best this session has already announced for each movement, so a set
  /// that only matches it says nothing.
  final Map<String, TopSet> _bestToday = <String, TopSet>{};

  /// A new best (R7), said until the rest it was followed by is over or
  /// another set is taken up.
  ({String headline, String detail})? _best;

  /// The lift and the set in hand, by id. A hint and not a promise: either may
  /// be gone from the session by the time it is read, so everything goes
  /// through [_spot].
  String? _liftId;
  String? _setId;

  /// The fields of the set in hand, held here so the keyboard bar can go from
  /// one to the other and anything typed can be handed over before it is read.
  final FocusNode _weight = FocusNode(debugLabel: 'weight');
  final FocusNode _reps = FocusNode(debugLabel: 'reps');

  /// Runs for a moment after a set is logged, while the button that logged it
  /// does nothing: it has become the next set's, and the second half of a
  /// double press would log that one too.
  Timer? _justLogged;

  /// "Last time" per movement name, worked out once per session rather than
  /// per card per rebuild — it sorts the whole log to answer.
  final Map<String, PreviousPerformance?> _previous =
      <String, PreviousPerformance?>{};

  /// The write queue — see the class comment.
  Future<void> _writes = Future<void>.value();
  int _queued = 0;

  /// When a refused keystroke was last explained, so holding a key down does
  /// not stack a message per repeat.
  DateTime? _lastRefusal;

  PreviousPerformance? _previousFor(String name) => _previous.putIfAbsent(
    name.toLowerCase(),
    () => PreviousPerformance.of(
      // Correcting an old session, last time is the time before it.
      widget.editing
          ? <Session>[
              for (final s in widget.log)
                if (s.startedAt.isBefore(_session.startedAt)) s,
            ]
          : widget.log,
      name,
      excludeSessionId: _session.id,
    ),
  );

  /// Why this movement opened at the weight it did, or null when there is
  /// nothing to say: it was added by hand today, or has never been done.
  ///
  /// The same call that filled the sets in, made again, so the line cannot
  /// say one thing and the fields another. Only for a movement the session
  /// started with: one added by hand opens as last time, and a line saying
  /// "up to 32 kg" over a field holding 30 would be the app arguing with
  /// itself.
  String? _reasonFor(SessionExercise exercise) {
    final key = exercise.name.trim().toLowerCase();
    return _reasons.putIfAbsent(key, () {
      final planned = widget.reasons[key];
      if (planned != null) return planned;
      final workout = TemplateMovement.decode(_session.templateSnapshot);
      if (workout == null) return null;
      for (final movement in workout) {
        if (movement.name.trim().toLowerCase() != key) continue;
        return nextSets(
          movement,
          widget.log,
          now: _session.startedAt,
          unit: widget.massUnit,
          equipmentOf: (name) => _lookup.find(name)?.equipment,
          excludeSessionId: _session.id,
        ).reason(widget.massUnit);
      }
      return null;
    });
  }

  final Map<String, String?> _reasons = <String, String?>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onFocusMoved);
    if (widget.startRestOnOpen) {
      _rest = RestTimer(
        startedAt: _clock.value.subtract(widget.restElapsedOnOpen),
        duration: _restLength,
      );
    }
    unawaited(_loadRestLengths());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      // A pinned clock stays pinned. Ticking it would walk the elapsed time
      // forward from the frozen start and undo the point of injecting it.
      _clock.value = widget.now ?? DateTime.now();
      _alertIfRestOver();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Going to the background is leaving the field: whatever was typed is
    // saved before the operating system can decide to end the process.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    // The phone went in a pocket, or the screen locked, with a rest running:
    // hand the buzz to the operating system. Back in the foreground the
    // screen's own buzz is the one, so the system's is withdrawn — never both.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      unawaited(_scheduleRestAlert());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_withdrawRestAlert());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_onFocusMoved);
    // A rest belongs to this screen. Leaving it ends the rest, and an alert
    // for a rest nobody is taking would buzz into whatever comes next.
    if (_alertScheduled) unawaited(widget.restAlerts?.cancel());
    _ticker?.cancel();
    _clock.dispose();
    _justLogged?.cancel();
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  // ---- the set in hand ------------------------------------------------------

  /// The set in hand, as the session holds it now.
  ///
  /// The one that was taken up, if it is still there; or else where its lift
  /// is up to; or else the first lift with something left to do; or else the
  /// last lift of a session that is all logged. Null with no lifts.
  SetSpot? get _spot {
    for (final lift in _session.exercises) {
      if (lift.id != _liftId) continue;
      for (final set in lift.sets) {
        if (set.id == _setId) return (lift: lift, set: set);
      }
      return spotOn(lift);
    }
    final next = nextSpot(_session);
    if (next != null) return next;
    final last = _session.exercises.lastOrNull;
    return last == null ? null : spotOn(last);
  }

  void _hold(SetSpot? spot) {
    if (spot == null) return;
    _liftId = spot.lift.id;
    _setId = spot.set?.id;
  }

  /// The lifter pressed a square or a lift's name.
  void _take(SetSpot spot) {
    // Whatever is being typed belongs to the set being left. Focus changes in
    // a microtask, so it is handed over before the next frame shows another.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _hold(spot);
      _best = null;
    });
  }

  // ---- the write queue ------------------------------------------------------

  /// Shows [optimistic] now and writes [write] behind it.
  void _change(
    Session Function(Session session) optimistic,
    Future<Session> Function() write,
  ) {
    setState(() => _session = optimistic(_session));
    _enqueue(write);
  }

  /// Writes in order; adopts storage's version when nothing is queued behind.
  Future<void> _enqueue(Future<Session> Function() write) {
    _queued++;
    final done = _writes.then((_) async {
      Session? stored;
      Object? failure;
      try {
        stored = await write();
      } on Object catch (e) {
        failure = e;
      }
      _queued--;
      if (!mounted) return;
      if (failure != null) {
        // What is on screen may now be ahead of what is stored. Storage is the
        // authority, so it is read back and the lifter is told.
        final current = await widget.recorder.current();
        if (!mounted) return;
        if (current != null) setState(() => _session = current);
        _say(
          failure is SessionLimitReached
              ? 'That would pass ${failure.what}.'
              : 'That change didn\'t save. Try it again.',
        );
        return;
      }
      if (_queued == 0 && stored != null) setState(() => _session = stored!);
    });
    _writes = done;
    return done;
  }

  // ---- messages ---------------------------------------------------------------

  void _say(
    String message, {
    String? action,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 5),
  }) {
    if (ScaffoldMessenger.maybeOf(context) == null) return;
    // On glass, over the session — the same material as its bars.
    AppToast.show(
      context,
      message,
      duration: duration,
      actionLabel: action,
      // An Undo outliving the screen does nothing, rather than writing into a
      // session that has since been finished.
      onAction: action == null
          ? null
          : () {
              if (mounted) onAction?.call();
            },
    );
  }

  /// Takes this screen's message with it when the lifter leaves. The messenger
  /// is the app's, so an Undo shown here otherwise followed them onto the
  /// summary — "Cable Fly removed. Undo", under a session already finished.
  void _dropMessages() =>
      ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();

  void _refused(String why) {
    final now = DateTime.now();
    final last = _lastRefusal;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    _lastRefusal = now;
    _say(why);
  }

  // ---- fields and the keyboard bar ---------------------------------------------

  bool get _typing => _weight.hasFocus || _reps.hasFocus;

  void _onFocusMoved() {
    if (mounted) setState(() {});
  }

  /// The keyboard bar's previous and next: weight, reps, then the next set's
  /// weight, through the whole session in the order it is read.
  void _moveFocus(int by) {
    final spot = _spot;
    if (spot == null || !_typing) return;
    final order = <(SetSpot, SetField)>[
      for (final lift in _session.exercises)
        for (final set in lift.sets)
          for (final field in SetField.values) ((lift: lift, set: set), field),
    ];
    final field = _weight.hasFocus ? SetField.weight : SetField.reps;
    final next =
        by +
        order.indexWhere((x) => x.$1.set?.id == spot.set?.id && x.$2 == field);
    if (next < 0 || next >= order.length) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    final (to, toField) = order[next];
    (toField == SetField.weight ? _weight : _reps).requestFocus();
    setState(() => _hold(to));
  }

  /// Leaves whatever field has focus and waits for its value to be handed
  /// over.
  ///
  /// **Unfocusing is not immediate.** Flutter applies focus changes in a
  /// microtask, and the field hands over its number when it hears it lost
  /// focus — so reading the session straight after `unfocus()` reads it
  /// *before* the number arrives. That is exactly how "Log set" once refused a
  /// set for having no reps while the reps were on screen, then refocused the
  /// field, which cancelled the pending change so the number was never saved.
  Future<void> _settleFields() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(Duration.zero);
  }

  /// Logs the set being typed, from the keyboard bar.
  Future<void> _logFocusedSet() async {
    await _settleFields();
    if (!mounted) return;
    final set = _spot?.set;
    if (set != null && !set.isCompleted) _toggle(set);
  }

  // ---- rest ----------------------------------------------------------------------

  /// Buzzes once, the moment rest runs out.
  ///
  /// **This only fires while the app is in the foreground.** A backgrounded
  /// Flutter app has no ticker, so a lifter who pockets their phone gets the
  /// right time when they look — see [RestTimer] — but no buzz.
  void _alertIfRestOver() {
    final rest = _rest;
    if (rest == null || _restAlerted || !rest.isDoneAt(_clock.value)) return;
    _restAlerted = true;
    // The one occasion in this app that earns AppHaptics' stated exception:
    // something the app did on its own, for somebody who cannot look.
    unawaited(AppHaptics.milestone());
  }

  Future<void> _loadRestLengths() async {
    final store = widget.restLengths;
    if (store == null) return;
    final lengths = await store.all();
    if (!mounted) return;
    _restLengths = lengths;
  }

  /// The rest a set of [movement] starts: that movement's own, if the lifter
  /// has ever settled on one, or the session's.
  Duration _lengthFor(String? movement) =>
      (movement == null ? null : _restLengths[movement.toLowerCase()]) ??
      _restLength;

  void _startRest({String? movement}) {
    setState(() {
      _rest = RestTimer(
        startedAt: _clock.value,
        duration: _lengthFor(movement),
      );
      _restMovement = movement;
      _restAlerted = false;
    });
  }

  /// Adjusts the running rest, and remembers the new length for the next one —
  /// this movement's next rest, and the session's default.
  void _adjustRest(Duration by) {
    final rest = _rest;
    if (rest == null) return;
    final movement = _restMovement;
    var next = _lengthFor(movement) + by;
    if (next < _minRest) next = _minRest;
    setState(() {
      _rest = rest.extendedBy(by, _clock.value);
      _restLength = next;
      if (movement != null) _restLengths[movement.toLowerCase()] = next;
      if (!_rest!.isDoneAt(_clock.value)) _restAlerted = false;
    });
    if (movement != null) {
      unawaited(widget.restLengths?.remember(movement, next));
    }
  }

  /// Hands the running rest's buzz to the operating system, if there is still
  /// some rest to run.
  Future<void> _scheduleRestAlert() async {
    final alerts = widget.restAlerts;
    final rest = _rest;
    if (alerts == null || rest == null || widget.editing) return;
    // The screen's clock, like everything else here: at most a second behind
    // the wall, and pinnable in a test.
    if (rest.isDoneAt(_clock.value)) return;
    _alertScheduled = true;
    await alerts.schedule(at: rest.endsAt, title: 'Rest over', body: _nextUp());
  }

  Future<void> _withdrawRestAlert() async {
    if (!_alertScheduled) return;
    _alertScheduled = false;
    await widget.restAlerts?.cancel();
  }

  /// What the alert tells the lifter to go and do: the set in hand, or the
  /// next one not logged. The one fact worth reading on a lock screen.
  String _nextUp() {
    final spot = _spot;
    final next = spot?.set?.isCompleted == false
        ? spot
        : nextSpot(_session, after: spot);
    final set = next?.set;
    if (next == null || set == null) return 'Back to it.';
    return 'Next: ${next.lift.name}, set ${next.lift.labelFor(set)}.';
  }

  /// Offers the background buzz, once, the first time a rest starts.
  ///
  /// A toast rather than the system prompt straight away: the prompt is a
  /// one-shot on iOS, and asking cold — before the lifter has seen what it is
  /// for — is how it gets refused. Here it arrives beside the timer it is
  /// about. Letting the toast go by counts as an answer, so it is never
  /// offered twice.
  Future<void> _offerRestAlerts() async {
    final alerts = widget.restAlerts;
    if (alerts == null || _consideredAlerts || widget.editing) return;
    _consideredAlerts = true;
    if (await alerts.asked() || await alerts.allowed()) return;
    if (!mounted) return;
    await alerts.markAsked();
    if (!mounted) return;
    _say(
      'Want a buzz when rest is over, even with your phone locked?',
      action: 'Turn on',
      onAction: () => unawaited(alerts.ask()),
      // Long enough to read and decide with a bar in your hands. Five
      // seconds went by on the emulator before a thumb reached it.
      duration: const Duration(seconds: 10),
    );
  }

  /// Below this, rest is not a rest. Stops repeated −30s taps from setting the
  /// remembered length to zero and silently disabling the feature.
  static const Duration _minRest = Duration(seconds: 15);

  // ---- sets --------------------------------------------------------------------------

  /// The current version of [set] — see [_toggle].
  SessionSet _fresh(SessionSet set) {
    for (final e in _session.exercises) {
      for (final s in e.sets) {
        if (s.id == set.id) return s;
      }
    }
    return set;
  }

  /// The button under the dials: logs the set in hand, or undoes it.
  void _logSet() {
    final set = _spot?.set;
    if (set == null || _justLogged != null) return;
    _toggle(set);
  }

  /// Logs a set, or undoes one.
  ///
  /// **Logging needs reps.** An empty set logged is a set of nothing (it
  /// counts toward the set total and lifts no weight), so the reps are asked
  /// for instead and the lifter is told why.
  ///
  /// Logged, the next set is taken up, so the ordinary session is this and
  /// nothing else. Undone, the set stays in hand: it is about to be corrected.
  void _toggle(SessionSet tapped) {
    // The copy pressed may be a frame old (a field can have just handed over a
    // number on the pointer-down of this same press), so the set is read
    // fresh.
    final set = _fresh(tapped);
    if (!set.isCompleted && set.reps == 0) {
      _reps.requestFocus();
      _say('Add the reps first.');
      return;
    }
    final completing = !set.isCompleted;
    final lift = _exerciseOf(set.id);
    _change(
      (s) => s.mapSet(set.id, (x) => x.copyWith(isCompleted: completing)),
      () => widget.recorder.updateSet(set.id, isCompleted: completing),
    );
    if (!completing) return;
    _justLogged?.cancel();
    _justLogged = Timer(_doublePress, () => _justLogged = null);
    if (lift != null) {
      final logged = (lift: lift, set: set);
      setState(() => _hold(nextSpot(_session, after: logged) ?? logged));
    }
    // Nobody is resting while fixing last week.
    if (!widget.editing) {
      _startRest(movement: lift?.name);
      unawaited(_offerRestAlerts());
      _checkBest(set);
    }
    unawaited(AppHaptics.commit());
  }

  static const Duration _doublePress = Duration(milliseconds: 300);

  /// Says so when the set just logged is a new best for its movement (R7, O3).
  ///
  /// **The same rule as the summary's**, so the two can never disagree about
  /// what a best is: heavier than any set before, or as heavy for more reps,
  /// and never on a movement with no history — a first time is not a best,
  /// there is nothing to have beaten (see [SessionSummary.of]). Worked out here
  /// from the log the screen already has: no network, no model, and free for
  /// everyone, because bests are tracking.
  void _checkBest(SessionSet set) {
    if (set.isWarmup || set.weightKg <= 0 || set.reps < 1) return;
    final movement = _exerciseOf(set.id)?.name;
    if (movement == null) return;
    final key = movement.toLowerCase();
    final before = _bestBefore.putIfAbsent(
      key,
      () => TrainingStats.topSet(widget.log, movement),
    );
    if (before == null) return;
    final bar = _bestToday[key] ?? before;
    final done = TopSet(
      weight: Mass.kilograms(set.weightKg),
      reps: set.reps,
      on: _session.startedAt,
    );
    if (!done.beats(bar)) return;
    _bestToday[key] = done;
    setState(() {
      _best = (
        headline: 'New best: $movement',
        detail: bestDetail(done, bar, widget.massUnit),
      );
    });
  }

  /// The movement [setId] belongs to, as the session holds it now.
  SessionExercise? _exerciseOf(String setId) {
    for (final e in _session.exercises) {
      if (e.sets.any((s) => s.id == setId)) return e;
    }
    return null;
  }

  void _commit(SessionSet set, {int? reps, double? weightKg}) {
    // A number handed over by a field that went with the screen.
    if (!mounted) return;
    _change(
      (s) =>
          s.mapSet(set.id, (x) => x.copyWith(reps: reps, weightKg: weightKg)),
      () => widget.recorder.updateSet(set.id, reps: reps, weightKg: weightKg),
    );
  }

  /// One press of the minus or the plus under a dial.
  ///
  /// The size of a weight's step is the progression's own for what the lift is
  /// loaded with (decision 0007), and what is written is what typing the new
  /// figure would have written: the figure on the dial, and not a kilogram
  /// that rounds to it.
  void _stepWeight(SessionSet tapped, int by) {
    final set = _fresh(tapped);
    final lift = _exerciseOf(set.id);
    final unit = widget.massUnit;
    final step = Mass.kilograms(
      Progression.defaultStep(
        lift == null ? null : _lookup.find(lift.name)?.equipment,
        // Coming down to a weight where the steps get smaller, the step is the
        // one that was taken to leave it.
        by < 0 ? set.weightKg - 0.01 : set.weightKg,
        unit,
      ),
    ).inDisplayUnit(unit);
    final shown = Mass.kilograms(set.weightKg).displayValue(unit);
    final next = (shown + by * (step * 100).round() / 100).clamp(
      0.0,
      double.infinity,
    );
    final most = Mass.kilograms(SessionLimits.maxWeightKg);
    if (next > most.inDisplayUnit(unit) + 1e-9) {
      _refused('Weights stop at ${most.label(unit)}.');
      return;
    }
    if (next == shown) return;
    _commit(set, weightKg: weightFromText('$next', unit));
  }

  void _stepReps(SessionSet tapped, int by) {
    final set = _fresh(tapped);
    final next = set.reps + by;
    if (next < 0) return;
    if (next > SessionLimits.maxReps) {
      _refused('Reps stop at ${SessionLimits.maxReps}.');
      return;
    }
    _commit(set, reps: next);
  }

  void _setType(SessionSet set, SetType type) {
    if (_fresh(set).setType == type) return;
    _change(
      (s) => s.mapSet(set.id, (x) => x.copyWith(setType: type)),
      () => widget.recorder.updateSet(set.id, setType: type),
    );
  }

  /// Adds a set, and takes it up: it was asked for to be done. The first set
  /// of a movement starts from what was lifted on it last time; after that,
  /// each set carries the one before it.
  Future<void> _addSet(SessionExercise exercise) async {
    final seed = exercise.sets.isEmpty
        ? _previousFor(exercise.name)?.sets.firstOrNull
        : null;
    final before = <String>{for (final s in exercise.sets) s.id};
    await _enqueue(
      () => widget.recorder.addSet(
        exercise.id,
        reps: seed?.reps,
        weightKg: seed?.weightKg,
      ),
    );
    if (!mounted) return;
    for (final lift in _session.exercises) {
      if (lift.id != exercise.id) continue;
      for (final set in lift.sets) {
        if (before.contains(set.id)) continue;
        return setState(() => _hold((lift: lift, set: set)));
      }
    }
  }

  void _removeSet(SessionExercise exercise, SessionSet set) {
    _change(
      (s) => s.withoutSet(set.id),
      () => widget.recorder.removeSet(set.id),
    );
    unawaited(AppHaptics.selection());
    _say(
      'Set removed.',
      action: 'Undo',
      onAction: () => _change(
        (s) => s.withSetRestored(exercise.id, set),
        () => widget.recorder.restoreSet(exercise.id, set),
      ),
    );
  }

  /// The menu on the lift in hand.
  Future<void> _liftMenu() async {
    final spot = _spot;
    if (spot == null) return;
    final known = _lookup.find(spot.lift.name);
    final previous = _previousFor(spot.lift.name);
    final choice = await showLiftMenu(
      context,
      spot: spot,
      about: known == null
          ? 'Your own movement'
          : known.muscleGroup == known.equipment
          ? known.muscleGroup
          : '${known.muscleGroup}, ${known.equipment.toLowerCase()}',
      lastTime: previous == null
          ? null
          : lastTimeLine(previous, widget.massUnit),
      canAsk: widget.planner != null,
    );
    if (choice != null) await _do(choice, spot);
  }

  /// A set's own menu, from holding its square.
  Future<void> _setMenu(SessionExercise lift, SessionSet set) async {
    final choice = await showSetMenu(context, lift: lift, set: set);
    if (choice != null) await _do(choice, (lift: lift, set: set));
  }

  Future<void> _do(SessionChoice choice, SetSpot spot) async {
    if (!mounted) return;
    final (:lift, :set) = spot;
    switch (choice) {
      case ChooseType(:final type):
        if (set != null) _setType(set, type);
      case ChooseAction(:final action):
        switch (action) {
          case LiftAction.addSet:
            await _addSet(lift);
          case LiftAction.removeSet:
            if (set != null) _removeSet(lift, _fresh(set));
          case LiftAction.swap:
            await _swap(lift);
          case LiftAction.replace:
            await _replaceByHand(lift);
          case LiftAction.stats:
            await _openStats(lift.name);
          case LiftAction.removeLift:
            await _removeExercise(lift);
        }
    }
  }

  Future<void> _sessionMenu() async {
    final discard = await showSessionMenu(
      context,
      session: _session,
      unit: widget.massUnit,
      editing: widget.editing,
    );
    if (discard == true && mounted) await _confirmDiscard();
  }

  // ---- movements ----------------------------------------------------------------------

  /// A movement's stats, over the log this session was started with. The
  /// session itself is not in it yet: nothing counts until it is finished.
  Future<void> _openStats(String name) => ExerciseStatsScreen.open(
    context,
    name: name,
    log: widget.log,
    catalogue: _lookup.find(name),
    massUnit: widget.massUnit,
  );

  /// Removes a movement — asking first only when it would take logged work.
  ///
  /// With nothing logged it goes at once, with Undo: it is cheap to lose and
  /// cheap to get back. With sets logged the lifter is asked, naming what
  /// goes, because that is an hour's evidence.
  Future<void> _removeExercise(SessionExercise exercise) async {
    final logged = exercise.sets.where((s) => s.isCompleted).length;
    if (logged > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Remove ${exercise.name}?'),
          content: Text(
            'Its $logged logged ${logged == 1 ? 'set goes' : 'sets go'} with it.',
          ),
          actions: <Widget>[
            AppTextButton(
              label: 'Keep it',
              onPressed: () => Navigator.of(dialog).pop(false),
            ),
            AppTextButton(
              label: 'Remove',
              onPressed: () => Navigator.of(dialog).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _change(
      (s) => s.withoutExercise(exercise.id),
      () => widget.recorder.removeExercise(exercise.id),
    );
    _say(
      '${exercise.name} removed.',
      action: 'Undo',
      onAction: () => _change(
        (s) => s.withExerciseRestored(exercise),
        () => widget.recorder.restoreExercise(exercise),
      ),
    );
  }

  Future<void> _addExercises() async {
    final room = SessionLimits.movements - _session.exercises.length;
    final names = await ExercisePickerSheet.show(
      context,
      lookup: _lookup,
      recent: PreviousPerformance.recentNames(widget.log),
      room: room,
    );
    if (!mounted || names == null) return;
    final chosen = <String>[
      for (final n in names)
        if (n.trim().isNotEmpty) n.trim(),
    ];
    if (chosen.isEmpty) return;
    await _taking(
      () => _enqueue(() => widget.recorder.addExercises(chosen)),
      // Added in the middle of something, it waits its turn.
      only: nextSpot(_session) == null,
    );
  }

  /// Does [change], and takes up the first lift it brought in.
  Future<void> _taking(
    Future<void> Function() change, {
    bool only = true,
  }) async {
    final before = <String>{for (final e in _session.exercises) e.id};
    await change();
    if (!mounted || !only) return;
    for (final lift in _session.exercises) {
      if (!before.contains(lift.id)) return _take(spotOn(lift));
    }
  }

  /// Asks the coach for something else, and applies what the lifter picks —
  /// in the old movement's place, keeping anything already logged on it. See
  /// [SessionRecorder.replaceExercise].
  Future<void> _swap(SessionExercise exercise) async {
    final planner = widget.planner;
    if (planner == null) return _replaceByHand(exercise);

    final choice = await SwapSheet.show(
      context,
      planner: planner,
      session: _session,
      movement: exercise.name,
      log: widget.log,
      unit: widget.massUnit,
    );
    if (choice == null || !mounted) return;

    await _taking(
      () => _enqueue(
        () => widget.recorder.replaceExercise(
          exercise.id,
          choice.name,
          sets: choice.sets,
          reps: choice.reps,
          weightKg: choice.target?.kilograms,
        ),
      ),
    );
    widget.onSwapped?.call(exercise.name, choice);
  }

  /// Puts a dragged lift where it was dropped (decision 0005): on screen at
  /// once, and through the same queue as every other write, so it is on disk
  /// before the next change, survives the app being killed, and is backed up
  /// with the session at Finish like any other edit.
  ///
  /// Also what a screen reader's Move up, Move down, Move to the start and
  /// Move to the end call, which the sheet gives every row.
  void _moved(int from, int to) {
    final id = _session.exercises[from].id;
    // Where the lifter was does not change with the order: held by id, or by
    // whichever lift came first, which may just have become another.
    _hold(_spot);
    _change(
      (s) => s.withExerciseMoved(id, to),
      () => widget.recorder.moveExercise(id, to),
    );
  }

  /// Swaps a movement for one the lifter picks, with no coach involved.
  ///
  /// The swap icon used to exist only for a coached lifter, so somebody whose
  /// cable machine was taken could only remove the movement and add another —
  /// losing its place and its set count. Every app the 2026-09-29 research
  /// compared offers a replace mid-workout, free.
  ///
  /// The replacement takes the work that was left: as many sets as were still
  /// unticked, at the reps they were aiming for, at the weight this lifter
  /// last used on the new movement. Logged sets stay where they are, under the
  /// old name, because they were lifted — see [SessionRecorder.replaceExercise].
  Future<void> _replaceByHand(SessionExercise exercise) async {
    final names = await ExercisePickerSheet.show(
      context,
      lookup: _lookup,
      recent: PreviousPerformance.recentNames(widget.log),
      replacing: exercise.name,
    );
    if (!mounted || names == null || names.isEmpty) return;
    final name = names.first.trim();
    if (name.isEmpty || name.toLowerCase() == exercise.name.toLowerCase()) {
      return;
    }
    final left = exercise.sets.where((s) => !s.isCompleted).toList();
    final aimed = (left.isNotEmpty ? left : exercise.sets).firstOrNull;
    await _taking(
      () => _enqueue(
        () => widget.recorder.replaceExercise(
          exercise.id,
          name,
          sets: left.isNotEmpty ? left.length : exercise.sets.length,
          reps: aimed?.reps,
          weightKg: _previousFor(name)?.sets.firstOrNull?.weightKg,
        ),
      ),
    );
  }

  // ---- library ---------------------------------------------------------------------------

  /// Fills an empty session from one of the lifter's saved workouts — the
  /// whole library, opened to choose from, with each movement's sets laid out
  /// from last time.
  Future<void> _openLibrary() async {
    final library = widget.library;
    if (library == null) return;
    final outcome = await WorkoutLibraryScreen.open(
      context,
      library: library,
      lookup: _lookup,
      log: widget.log,
      // It fills this session rather than starting another, so nothing is
      // open to ask about, and the verb says what it does.
      startLabel: 'Use',
    );
    if (outcome is! StartWorkout || !mounted) return;
    final workout = outcome.workout;
    await _enqueue(
      () => widget.recorder.fillFromLibrary(
        workoutId: workout.id,
        name: workout.name,
        movements: seedWorkout(
          workout.movements,
          widget.log,
          now: _clock.value,
          unit: widget.massUnit,
          equipmentOf: (name) => _lookup.find(name)?.equipment,
        ),
        snapshot: TemplateMovement.encode(workout.movements),
      ),
    );
  }

  // ---- ending -------------------------------------------------------------------------------

  /// Ends the session, after one look at what that means.
  ///
  /// **Finish asks once.** It was a single tap on a button in the header, with
  /// no confirmation and no way back, and unticked sets were quietly kept. The
  /// sheet says what is being saved and — first — what is not.
  Future<void> _finish() async {
    if (widget.editing) return _doneEditing();
    // Whatever is being typed is part of what is finished — settled first, so
    // its write is in the queue before the queue is waited on.
    await _settleFields();
    await _writes;
    if (!mounted) return;

    // The question is worked out before the sheet, so the sheet can ask it
    // (R3, R4) — and read **before** Finish drops the unticked sets, because a
    // row left unticked is a set skipped today, not one removed.
    final offer = await _saveOffer();
    if (!mounted) return;
    final decision = await FinishSheet.show(
      context,
      session: _session,
      massUnit: widget.massUnit,
      offer: offer,
    );
    if (decision == null || !mounted) return;

    // Finish is a write like any other, so it waits its turn.
    await _writes;
    final started = _session;
    final finished = await widget.recorder.finish();
    if (!mounted) return;
    unawaited(AppHaptics.commit());
    final kept = decision.save && offer != null
        ? await _keep(offer, decision, started, finished)
        : null;
    if (!mounted) return;
    widget.onFinished?.call();

    // A replacement is not a pop, so the PopScope below does not see it.
    _dropMessages();
    // After the drop, so it outlives this screen and is read on the summary.
    if (kept != null) AppToast.show(context, kept);
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SessionSummaryScreen(
          session: finished,
          massUnit: widget.massUnit,
          log: widget.log,
          backup: widget.backup,
          onOpenCoach: widget.onOpenCoach,
          coachNote: widget.noteAfter?.call(finished),
          onAskCoach: widget.onAskCoach,
        ),
      ),
    );
  }

  /// What Finish can offer about a workout, or null when there is nothing to
  /// ask: a session from a saved workout whose movements did not change, one
  /// being edited, or a build with no library.
  Future<SaveOffer?> _saveOffer() async {
    final library = widget.library;
    if (library == null || widget.editing) return null;
    final id = _session.templateId;
    final snapshot = TemplateMovement.decode(_session.templateSnapshot);
    if (id == null || snapshot == null) {
      return SaveAsWorkout(suggestedName: _session.name);
    }
    final change = MovementChange.between(snapshot, _session);
    if (change.isEmpty) return null;
    final current = await library.byId(id);
    if (current == null) {
      return SaveAsNewWorkout(workoutName: _session.name, change: change);
    }
    return UpdateWorkout(
      workoutName: current.name,
      change: change,
      editedMeanwhile: !listEquals(current.movements, snapshot),
    );
  }

  /// Does what the lifter said yes to at Finish, and says what it did.
  Future<String?> _keep(
    SaveOffer offer,
    FinishDecision decision,
    Session started,
    Session finished,
  ) async {
    final library = widget.library;
    if (library == null) return null;
    final snapshot =
        TemplateMovement.decode(started.templateSnapshot) ??
        const <TemplateMovement>[];
    switch (offer) {
      case UpdateWorkout(:final change):
        final id = started.templateId;
        final current = id == null ? null : await library.byId(id);
        if (current == null) return null;
        // Onto the workout the session started from: only the movements
        // change, and on a conflict the lifter has said to replace the edit.
        await library.update(
          current.copyWith(movements: change.applyTo(snapshot)),
        );
        return '${current.name} is updated for next time.';
      case SaveAsNewWorkout(:final workoutName, :final change):
        final taken = <String>[for (final w in await library.all()) w.name];
        final saved = await library.save(
          name: uniqueWorkoutName(decision.name ?? workoutName, taken),
          movements: change.applyTo(snapshot),
        );
        return '${saved.name} is in your workouts.';
      case SaveAsWorkout(:final suggestedName):
        final movements = movementsOf(finished);
        if (movements.isEmpty) return null;
        // Exactly what they typed. The `(2)` suffix is for names the app
        // chose — see [uniqueWorkoutName].
        final saved = await library.save(
          name: decision.name ?? suggestedName,
          movements: movements,
        );
        return '${saved.name} is in your workouts.';
    }
  }

  bool _leaving = false;

  /// Saves an edit to a past session and leaves — by Done or by back.
  ///
  /// Every change is already written; what this adds is Finish's rule, that
  /// an unticked set did not happen, and the stamp that sends the session to
  /// backup. With nothing ticked it stays: a session with no sets is not a
  /// session, and deleting one is its page's job.
  Future<void> _doneEditing() async {
    if (_leaving) return;
    await _settleFields();
    await _writes;
    if (!mounted) return;
    if (_session.completedSets == 0) {
      _say('Log at least one set, or delete the session from its page.');
      return;
    }
    if (_session.untickedSets > 0) {
      // Never the save question: a session that happened does not rewrite
      // the workout it came from, however it is corrected afterwards.
      final decision = await FinishSheet.show(
        context,
        session: _session,
        massUnit: widget.massUnit,
        title: 'Save ${_session.name}?',
        actionLabel: 'Save',
      );
      if (decision == null || !mounted) return;
    }
    await _writes;
    await widget.recorder.finish();
    if (!mounted) return;
    unawaited(AppHaptics.commit());
    widget.onFinished?.call();
    _leaving = true;
    _dropMessages();
    Navigator.of(context).pop();
  }

  Future<void> _confirmDiscard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Discard this session?'),
        content: const Text(
          'Everything you have logged in it is deleted. This cannot be undone.',
        ),
        actions: <Widget>[
          AppTextButton(
            label: 'Keep going',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppTextButton(
            label: 'Discard',
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _settleFields();
    await _writes;
    await widget.recorder.discard();
    if (!mounted) return;
    widget.onFinished?.call();
    Navigator.of(context).pop();
  }

  // ---- building --------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final empty = _session.exercises.isEmpty;
    final spot = _spot;

    // Back, by arrow or gesture, and Discard all pop: each takes this
    // screen's Undo with it (see [_dropMessages]).
    return PopScope(
      // Editing, back is Done: it saves, then leaves.
      canPop: !widget.editing || _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _dropMessages();
        } else if (widget.editing) {
          unawaited(_doneEditing());
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.groundLive,
        // In the scaffold's own place for it, so a message floats above the
        // button that logs a set and never over it.
        bottomNavigationBar: spot == null || keyboardUp ? null : _buttons(spot),
        body: _fitted(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _header(),
              Expanded(
                child: spot == null || empty
                    ? EmptySession(
                        editing: widget.editing,
                        onAdd: _addExercises,
                        onOpenLibrary: widget.library == null
                            ? null
                            : _openLibrary,
                        onDiscard: _confirmDiscard,
                      )
                    : SessionLayout(
                        sheet: _sheet(spot),
                        foot: Padding(
                          padding: EdgeInsets.fromLTRB(_margin, 8, _margin, 0),
                          child: _foot(spot, keyboardUp: keyboardUp),
                        ),
                      ),
              ),
              // Below the sheet and the dials rather than over them, so what
              // is typed is never under this bar.
              if (_typing && keyboardUp)
                SessionKeyboardBar(
                  onPrevious: () => _moveFocus(-1),
                  onNext: () => _moveFocus(1),
                  onLogSet: spot?.set?.isCompleted ?? true
                      ? null
                      : _logFocusedSet,
                  onDone: () => FocusManager.instance.primaryFocus?.unfocus(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// On a short phone the text stops growing at a third over its size. Past
  /// that the sheet was one lift with its squares cut off, and what is in hand
  /// was scrolled out of sight. A taller phone has the room and grows it all;
  /// so do the menus, on any phone.
  Widget _fitted({required Widget child}) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _short ? 1.3 : double.infinity,
    child: SafeArea(bottom: false, child: child),
  );

  bool get _short => MediaQuery.sizeOf(context).height < 700;

  bool get _cramped =>
      _short && MediaQuery.textScalerOf(context).scale(10) > 11.5;

  /// A phone narrower than this has thinner margins, so three squares still
  /// stand beside a lift's name.
  bool get _narrow => MediaQuery.sizeOf(context).width < 360;

  double get _margin => _narrow ? AppSpacing.lg : AppSpacing.screen;

  Widget _header() => SessionHeader(
    session: _session,
    editing: widget.editing,
    clock: _clock,
    onBack: () => Navigator.of(context).maybePop(),
    onMenu: _sessionMenu,
    onAdd: _session.exercises.length >= SessionLimits.movements
        ? null
        : _addExercises,
    onOpenCoach: widget.onOpenCoach,
    onFinish: _session.completedSets > 0 ? _finish : null,
  );

  Widget _sheet(SetSpot spot) {
    final lifts = _session.exercises;
    // Lit by the walkthrough, which says a lift is held to be moved.
    return WalkthroughTarget(
      id: WalkthroughSpot.movement,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: _margin),
        child: SetSheet(
          lines: sessionLines(
            _session,
            widget.massUnit,
            spot: spot,
            previous: _previousFor,
          ),
          endHeader: widget.massUnit.suffix,
          endWidth: _narrow ? 50 : 60,
          rowHeight: 48,
          numbered: allNumbered(_session),
          onLine: (i) => _take(spotOn(lifts[i])),
          onSquare: (i, n) => _take((lift: lifts[i], set: lifts[i].sets[n])),
          onSquareHold: (i, n) => _setMenu(lifts[i], lifts[i].sets[n]),
          onMove: _moved,
        ),
      ),
    );
  }

  Widget _heading(String label, SetSpot spot) => InHandHeading(
    label: label,
    onSwap: () => _swap(spot.lift),
    onMenu: _liftMenu,
  );

  Widget _foot(SetSpot spot, {required bool keyboardUp}) {
    final set = spot.set;
    final previous = _previousFor(spot.lift.name);
    final reason = _reasonFor(spot.lift);
    final best = _best;
    final dials = SetFoot(
      heading: _heading(spotLabel(spot), spot),
      typing: keyboardUp,
      lines: <String>[
        // One of the two where large text and a short phone leave room for one:
        // what is in hand has to stay on the screen with its menu.
        if (previous != null && (reason == null || !_cramped))
          lastTimeLine(previous, widget.massUnit),
        ?reason,
        if (set == null) 'No sets yet.',
      ],
      weight: set == null ? null : _weightDial(set, steps: !keyboardUp),
      reps: set == null ? null : _repsDial(set, steps: !keyboardUp),
    );
    if (best == null || keyboardUp) return dials;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BestNotice(headline: best.headline, detail: best.detail),
        dials,
      ],
    );
  }

  /// The figures stand smaller where there is less to stand in.
  double get _figure => _short ? 42 : 54;

  Widget _weightDial(SessionSet set, {required bool steps}) => SetDial(
    label: 'Weight',
    lessLabel: 'Less weight',
    moreLabel: 'More weight',
    onLess: () => _stepWeight(set, -1),
    onMore: () => _stepWeight(set, 1),
    steps: steps,
    field: SetNumberField(
      setId: set.id,
      value: set.weightKg == 0
          ? ''
          : _plain(Mass.kilograms(set.weightKg).displayValue(widget.massUnit)),
      field: SetField.weight,
      massUnit: widget.massUnit,
      unit: widget.massUnit.suffix,
      size: _figure,
      focusNode: _weight,
      onRejected: _refused,
      onCommit: (text) =>
          _commit(set, weightKg: weightFromText(text, widget.massUnit)),
    ),
  );

  Widget _repsDial(SessionSet set, {required bool steps}) => SetDial(
    label: 'Reps',
    lessLabel: 'Fewer reps',
    moreLabel: 'More reps',
    onLess: () => _stepReps(set, -1),
    onMore: () => _stepReps(set, 1),
    steps: steps,
    field: SetNumberField(
      setId: set.id,
      value: set.reps == 0 ? '' : '${set.reps}',
      field: SetField.reps,
      massUnit: widget.massUnit,
      size: _figure,
      focusNode: _reps,
      onRejected: _refused,
      onCommit: (text) => _commit(set, reps: repsFromText(text)),
    ),
  );

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : '$v';

  Widget _buttons(SetSpot spot) {
    final set = spot.set;
    final rest = widget.editing ? null : _rest;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(_margin, 0, _margin, AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (rest != null) ...<Widget>[
            _Dock(
              rest: rest,
              clock: _clock,
              onAdjust: _adjustRest,
              onDismiss: () => setState(() => _rest = null),
            ),
            const SizedBox(height: 10),
          ],
          if (set == null)
            SlabButton(
              label: 'Add first set',
              onPressed: () => _addSet(spot.lift),
            )
          else if (set.isCompleted)
            SlabButton(label: 'Undo set', filled: false, onPressed: _logSet)
          else
            // The button the walkthrough's practice set asks for.
            WalkthroughTarget(
              id: WalkthroughSpot.setTick,
              child: SlabButton(label: 'Log set', onPressed: _logSet),
            ),
        ],
      ),
    );
  }
}

/// The dock: the rest timer, while resting — and only then.
///
/// **The dock exists only while resting (9).** It used to be there all the
/// time, holding *Add exercise* between rests: a pane of glass across the foot
/// of the screen for a button used a few times a session. Add is in the top
/// bar now, and the dock rises with the timer and goes when the rest does.
///
/// Rest is still not a mode. Nothing behind the dock is blocked; tick the next
/// set and the timer starts again, ignore it and it sits there.
class _Dock extends StatelessWidget {
  const _Dock({
    required this.rest,
    required this.clock,
    required this.onAdjust,
    required this.onDismiss,
  });

  final RestTimer rest;

  /// The screen's one-second ticker, which the countdown repaints from.
  final ValueListenable<DateTime> clock;

  final void Function(Duration by) onAdjust;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    // Lit by the walkthrough's practice set, the moment a rest starts.
    return WalkthroughTarget(
      id: WalkthroughSpot.rest,
      child: GlassSurface.dock(
        padding: EdgeInsets.zero,
        child: ValueListenableBuilder<DateTime>(
          valueListenable: clock,
          builder: (context, now, _) => _RestRow(
            timer: rest,
            now: now,
            onAdjust: onAdjust,
            onDismiss: onDismiss,
          ),
        ),
      ),
    );
  }
}

/// The countdown, in the dock: a ring draining with the time left, the time,
/// −30 s / +30 s, and Skip — Done once rest is over.
class _RestRow extends StatelessWidget {
  const _RestRow({
    required this.timer,
    required this.now,
    required this.onAdjust,
    required this.onDismiss,
  });

  final RestTimer timer;

  /// Driven from the screen's existing one-second ticker rather than a second
  /// one here. See [RestTimer] for why the ticker only controls repainting.
  final DateTime now;
  final void Function(Duration by) onAdjust;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = timer.remainingAt(now);
    final done = timer.isDoneAt(now);
    final quiet = TextButton.styleFrom(
      foregroundColor: AppColors.textSecondary,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 36,
            height: 36,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: 1 - timer.progressAt(now)),
              duration: AppMotion.base,
              builder: (context, left, _) => CircularProgressIndicator(
                value: left,
                strokeWidth: 3,
                backgroundColor: Colors.white.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation<Color>(
                  done ? AppColors.success : AppColors.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // Its natural width, not a share of the row. It was a Flexible
          // beside a Spacer and a flex-3 button group, which left it a fifth
          // of the row and broke "REST OVER" onto two lines (emulator,
          // 2026-09-29). The buttons are what scale down instead.
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SectionLabel(
                done ? 'Rest over' : 'Resting',
                emphasis: LabelEmphasis.stat,
                color: done ? AppColors.success : AppColors.textSecondary,
              ),
              Text(
                // Past zero it counts up: how long the lifter has actually
                // rested, not a timer frozen at 0:00 — see
                // [RestTimer.overtimeAt].
                done
                    ? '+${RestTimer.format(timer.overtimeAt(now))}'
                    : RestTimer.format(remaining),
                style: theme.textTheme.titleLarge?.copyWith(
                  // Tabular, or the whole row twitches sideways every second
                  // as the digit widths change.
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          // Scaled down rather than overflowing, at a large text size on a
          // small phone.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // Hidden once rest is over: adding thirty seconds to a
                  // finished timer is not what anyone means by "+30".
                  if (!done) ...<Widget>[
                    AppTextButton(
                      label: '−30s',
                      onPressed: () => onAdjust(const Duration(seconds: -30)),
                      style: quiet,
                    ),
                    AppTextButton(
                      label: '+30s',
                      onPressed: () => onAdjust(const Duration(seconds: 30)),
                      style: quiet,
                    ),
                  ],
                  AppTextButton(
                    label: done ? 'Done' : 'Skip',
                    onPressed: onDismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
