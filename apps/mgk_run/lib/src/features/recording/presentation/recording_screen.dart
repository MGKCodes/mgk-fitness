import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:latlong2/latlong.dart' show LatLng;

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../core/config/app_config.dart';
import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/session_effort.dart';
import '../../coaching/domain/session_steps.dart' show RunStep;
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../coaching/presentation/session_steps_table.dart';
import '../../health/domain/run_heart.dart';
import '../../settings/presentation/settings_pieces.dart' show StatementDialog;
import '../../voice/domain/cue_words.dart';
import '../../voice/domain/run_cues.dart';
import '../../voice/domain/run_speaker.dart';
import '../../voice/presentation/cue_voice.dart';
import '../domain/live_metrics.dart';
import '../domain/route_metrics.dart';
import '../domain/run_point.dart';
import '../domain/run_recorder.dart';
import '../domain/run_split.dart';
import '../domain/shown_splits.dart';
import 'recording_readout.dart';
import 'report_height.dart';
import 'route_map.dart';
import 'running_pieces.dart';
import 'step_follower.dart';

/// How far, or how long, before the coach will hand a verdict down.
///
/// `rollingPace` is honest from 25 m — enough to *report a number*. It is
/// nowhere near enough to *issue an instruction*. Every run starts from a
/// standstill, so the first thirty-second window is an acceleration, and the
/// verdict derived from it is "pick it up" on every run ever recorded —
/// including the ones that go on to be far too fast. Firing the most negative
/// reading at the moment it is least earned is how a runner learns to stop
/// believing the band.
///
/// Either trips it, whichever comes first: 400 m so a quick runner is not held
/// for three minutes, three minutes so a slow one is not held for 400 m.
const double kVerdictWarmUpMeters = 400;
const Duration kVerdictWarmUpTime = Duration(minutes: 3);

/// How long a skip can be taken back for.
const Duration kUndoSkipFor = Duration(seconds: 6);

/// How long after a skip a press does nothing. The button that takes a skip
/// back is where the one that made it was, so a double tap would undo itself.
const Duration kSkipSettles = Duration(milliseconds: 700);

/// The least map worth showing. Under this the route is a scribble, so the
/// room is left empty: the figures are what the screen is for.
const double kLeastMapHeight = 150;

/// The panel's handle, with the space over and under it.
const double _handleHeight = AppSpacing.md + 4 + AppSpacing.md;

/// Where the panel rests, as fractions of the room between the top bar and the
/// buttons.
///
/// **Three resting places, and the lowest is a different screen rather than a
/// smaller one** (ADR-0031): the map with time and distance only, asked for by
/// the build 13 field test. [rest] is where it opens, as tall as the figures
/// read mid-stride. [open] shows the session, the laps and the splits.
@immutable
class PanelStops {
  const PanelStops._(this.peek, this.rest);

  /// [figures] and [peek] are how tall each of the two is drawn, in points.
  factory PanelStops.of(
    double height, {
    required double figures,
    required double peek,
  }) {
    if (height <= 0) return const PanelStops._(null, open);
    double rest = (figures / height).clamp(0.05, open);
    // As good as open already. Two stops a hair apart are one stop.
    if (rest > 0.96) rest = open;
    final double low = peek / height;
    // `DraggableScrollableSheet` asserts that its stops strictly increase. On a
    // very short screen the lowest one goes.
    return PanelStops._(low < rest - 0.05 ? low : null, rest);
  }

  /// The top bar is above the panel's room, so open can be all of it.
  static const double open = 1;

  /// Null where there is no room for it under [rest].
  final double? peek;
  final double rest;

  List<double> get all => <double>[?peek, rest, if (rest < open) open];
}

/// The in-run screen: one large figure, a short table, and the map above them.
///
/// From the top: what is being run and for how long, the map, the panel of
/// figures, and the two buttons.
///
/// **The figure that leads is the one the runner has to act on.** Where the
/// session gives a range to hold, that is the pace, with a sentence saying
/// whether it is right. Everywhere else it is the distance. It is settled when
/// the run opens and does not change part way.
///
/// **The buttons are not on the panel.** They stand at the foot of the screen
/// whatever the panel is doing, so Pause is never below the fold on a small
/// phone or with large text.
///
/// The panel drags between the stops in [PanelStops]. How tall it rests is
/// measured from what is in it, so larger text and an extra row both raise it.
/// On a phone on its side there is no map and no panel: the figure is on the
/// left and everything else on the right.
///
/// **The map pans, and following is a mode** ([ADR-0031]). It took no gestures
/// at all until 2026-09-08, on the reasoning that panning mid-run loses your
/// own position and that the summary screen is where a route gets explored.
/// The first half was answered by making the follow suspendable rather than
/// absent — a pan parks the camera, and the recentre control puts it back — and
/// the second turned out not to be true of everybody: the build 13 field test
/// asked for this directly, wanting to see what was coming up.
///
/// **The gesture-arena fight it was refused to avoid is real, and does not
/// apply to this layout.** A pannable map under a draggable sheet lost that
/// fight on the strip layout so completely that taps on the map did nothing.
/// Here the map is behind and the panel is an opaque surface above it, so a
/// pointer that goes down on the sheet belongs to the sheet for
/// the whole gesture; the two never contend for the same pixel. `pinchMove` is
/// excluded with rotation for the same reason — it is the one flag that takes
/// slow vertical drags at a low threshold.
///
/// Following is **never** restored on a timer. A camera that yanks itself back
/// while somebody is reading a junction is worse than one that cannot move at
/// all, because it does it unasked.
///
/// Driven entirely by the [RunRecorder] seam, so it renders against a fake in
/// the preview and tests, and against the real geolocator-backed recorder on
/// device. Distances and paces are formatted at the display edge; the stored
/// values stay metric.
class RecordingScreen extends StatefulWidget {
  const RecordingScreen({
    super.key,
    required this.recorder,
    this.unit = UnitSystem.metric,
    this.onFinish,
    this.onCancel,
    this.plannedSession,
    this.paces,
    this.tileUrlTemplate,
    this.attribution,
    this.raceMeters,
    this.speaker,
    this.spokenCues = true,
    this.onSpokenCues,
  });

  /// The basemap and its credit. Null takes [AppConfig.current], which is what
  /// the app does; a test passes its own, because a compile-time config cannot
  /// be set from one and the credit's place on this screen is worth pinning.
  final String? tileUrlTemplate;
  final String? attribution;

  final RunRecorder recorder;
  final UnitSystem unit;
  final VoidCallback? onFinish;
  final VoidCallback? onCancel;

  /// What the plan prescribed today, when it prescribed anything.
  final PlannedSession? plannedSession;

  /// The race being run, in metres, when the runner chose Race on the start
  /// screen (ADR-0049). Null for every other run.
  ///
  /// **A race is not a session, and never arrives with one.** The shell hands
  /// over one or the other: a race has no pace band to hold (the runner is
  /// racing, not following a prescription) and its distance is the course,
  /// exact, rather than a prescription rounded to the kilometre. What it gets
  /// instead is the two things a racing runner looks down for: how far is
  /// left, and what the finish will be at this pace.
  final double? raceMeters;

  /// Says the cues out loud. Null where there is no voice.
  final RunSpeaker? speaker;

  /// Whether cues are on as the run starts.
  final bool spokenCues;

  /// Keeps what the runner turns them to during the run. Null hides the switch.
  final ValueChanged<bool>? onSpokenCues;

  /// The runner's derived training zones. Null when they have no time trial to
  /// derive one from, and then the pace is simply a number with no verdict
  /// attached — an absent judgement rather than a guessed one.
  final TrainingPaces? paces;

  // No week here. This screen took `weekDoneMeters` and `weekTargetMeters` for
  // a THIS WEEK band below the fold; the band went (weekly load is a dashboard
  // question, not a mid-run one) and the two parameters went with it rather
  // than being left as arguments the shell computes and nothing reads.

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  final List<RunPoint> _points = <RunPoint>[];
  double _distanceM = 0;
  List<RunSplit> _splits = const <RunSplit>[];
  late RecorderStatus _status = widget.recorder.status;
  RecorderProblem? _problem;
  LatLng? _focus;

  /// True from the first tap on Finish until [widget.onFinish] is called.
  ///
  /// **The busy guard.** `_finish` used to have none, and `stop()` stayed
  /// live through a Health read and an un-timed backup push — several
  /// seconds on a good connection, the whole length of a slow one — during
  /// which Finish went on sitting there, tappable, looking like nothing had
  /// happened. A second tap re-entered `_finish`, called `stop()` again and
  /// popped the route a second time, which pops whatever is under it too:
  /// a blank screen the app has to be killed to leave. Now it disables
  /// Finish and Resume the moment the first tap lands and shows progress in
  /// their place, so the second tap — fast or slow — has nothing to hit.
  bool _finishing = false;

  /// Whether the map is still chasing the runner.
  ///
  /// **False only because somebody moved it, and true again only because they
  /// asked.** Never restored on a timer: an auto-resume that yanks the camera
  /// back while a runner is reading a junction is exactly the behaviour panning
  /// was refused to prevent, and it would be worse than not panning at all
  /// because it happens without being asked for. See ADR-0031.
  bool _following = true;

  void _stopFollowing() {
    if (_following) setState(() => _following = false);
  }

  void _recentre() {
    if (!_following) setState(() => _following = true);
  }

  /// The panel's live extent, or 0 before it has reported one.
  ///
  /// **A notifier rather than state**, so a drag does not rebuild the map. The
  /// map owns a [MapController] and schedules post-frame camera moves; putting
  /// it through `setState` sixty times a second during a drag would rebuild all
  /// of that for a change only the `Positioned` around it cares about.
  final ValueNotifier<double> _sheetExtent = ValueNotifier<double>(0);

  /// Where the runner is in the session's steps, or null when it has none.
  late final StepFollower? _follower =
      (widget.plannedSession?.steps.isEmpty ?? true)
      ? null
      : StepFollower(widget.plannedSession!.steps);

  /// Null for a run with nothing spoken.
  late final CueVoice? _voice = switch (widget.speaker) {
    null => null,
    final RunSpeaker speaker => CueVoice(speaker),
  };

  late final RunCues _cues = () {
    final PlannedSession? session = widget.plannedSession;
    final double meters = session?.distanceMeters ?? 0;
    return RunCues(
      unit: widget.unit,
      stepped: _stepped,
      sessionName: session == null ? null : sessionName(session),
      sessionMeters: meters <= 0 ? null : prescribedMeters(meters, widget.unit),
      raceMeters: widget.raceMeters,
    );
  }();

  late bool _spoken = widget.spokenCues;

  /// Off, it stops in the middle of a line. On, it says so, which is how loud
  /// it will be.
  void _toggleSpoken() {
    setState(() => _spoken = !_spoken);
    if (_spoken) {
      _voice?.say(CueWords.on, now: true);
    } else {
      _voice?.hush();
    }
    widget.onSpokenCues?.call(_spoken);
  }

  /// The run's clock when it was last resumed.
  Duration? _resumedAt;

  /// Says whatever this moment calls for. Called as the run goes on and never
  /// as the screen is drawn: with the phone locked nothing is drawn.
  ///
  /// Followed while cues are off too, and not said: turned on at 5.4 km, the
  /// next line is the sixth kilometre and not the fifth.
  void _speak({bool now = false}) {
    final CueVoice? voice = _voice;
    if (voice == null || !_recording || _finishing) return;
    if (_problem != null || _points.isEmpty) return;
    final String? line = _cues.next(_moment());
    if (line != null && _spoken) voice.say(line, now: now);
  }

  CueMoment _moment() {
    final StepFollower? steps = _stepped ? _follower : null;
    // The live pace is taken over a window that still has the rest in it.
    final Duration? resumed = _resumedAt;
    final bool rested = resumed != null && _elapsed - resumed < kLivePaceWindow;
    return CueMoment(
      elapsed: _elapsed,
      meters: _distanceM,
      step: steps?.current,
      stepIndex: steps?.index ?? 0,
      leftMeters: steps?.leftMeters,
      leftTime: steps?.leftTime,
      splits: _splits,
      pace: _warmedUp && !rested ? _current : null,
      band: _band,
      capped: _effortCapped,
    );
  }

  /// Pausing and going on again, which are pressed without looking.
  void _speakStatus(RecorderStatus from, RecorderStatus to) {
    if (_finishing) return;
    if (from == RecorderStatus.recording && to == RecorderStatus.paused) {
      if (_spoken) _voice?.say(CueWords.paused, now: true);
    } else if (from == RecorderStatus.paused &&
        to == RecorderStatus.recording) {
      _resumedAt = _elapsed;
      if (_spoken) _voice?.say(CueWords.resumed, now: true);
    }
  }

  /// Running while a skip can still be taken back.
  Timer? _undoSkip;

  /// The step the last skip left, said under the figure while it can still be
  /// taken back.
  RunStep? _skipped;

  /// What was skipped, and that it can be undone for now. Null once it cannot.
  String? get _skipLine {
    final RunStep? left = _skipped;
    if (_undoSkip == null || left == null) return null;
    final String what = switch (left.step.role) {
      StepRole.warmUp => 'Warm-up',
      StepRole.coolDown => 'Cool-down',
      StepRole.recovery => 'Jog',
      StepRole.work when left.rep != null => 'Rep ${left.rep}',
      StepRole.work || StepRole.steady => 'Block',
    };
    return '$what skipped. Undo for ${kUndoSkipFor.inSeconds} seconds.';
  }

  /// Running just after a skip. See [kSkipSettles].
  Timer? _skipSettling;

  /// The runner is on the next step, whatever the distance says.
  ///
  /// **It changes what the screen says and nothing that is recorded.** The
  /// recorder is not told, and the distance, the clock, the splits and the laps
  /// go on as they were.
  void _skipStep() {
    final RunStep? left = _follower?.current;
    if (!(_follower?.skip(_distanceM, _elapsed) ?? false)) return;
    unawaited(AppHaptics.commit());
    setState(() {
      _standing = PaceStanding.unknown;
      _paceWasOut = false;
      _skipped = left;
      _undoSkip?.cancel();
      _undoSkip = Timer(kUndoSkipFor, () {
        if (mounted) setState(() => _undoSkip = null);
      });
      _skipSettling?.cancel();
      _skipSettling = Timer(kSkipSettles, () => _skipSettling = null);
    });
    _speak(now: true);
  }

  void _unskipStep() {
    if (_skipSettling != null) return;
    if (!(_follower?.unskip() ?? false)) return;
    unawaited(AppHaptics.commit());
    setState(() {
      _standing = PaceStanding.unknown;
      _paceWasOut = false;
      _undoSkip?.cancel();
      _undoSkip = null;
    });
    final String? line = _cues.wentBack(_moment());
    if (line != null && _spoken) _voice?.say(line, now: true);
  }

  /// Whether Skip, or the Undo that follows it, is at the foot of the screen in
  /// place of Lap.
  bool get _skipShown =>
      _recording && _stepped && (_undoSkip != null || _follower!.canSkip);

  /// Whether a heart rate has been shown on this run.
  ///
  /// **Nothing about the heart is drawn until there is a reading.** Most runs
  /// have no sensor, and a row of dashes for an hour would be a fault to look
  /// at. Once it has been shown it keeps its place to the end, dashes and all,
  /// so a sensor that drops out, or Finish, moves nothing.
  bool _heartSeen = false;

  /// How tall the figures were last drawn, or null before the first frame.
  double? _figuresHeight;

  /// The panel is at its lowest stop.
  bool _peeking = false;

  /// Held across frames so the verdict can be sticky. See [_standingFor].
  PaceStanding _standing = PaceStanding.unknown;

  /// Laps the runner marked by hand, and where the current one started.
  ///
  /// Separate from [_splits], which are the automatic cuts, one to a kilometre
  /// or a mile. A manual
  /// lap answers a different question — "how was that hill", "how was that
  /// rep" — and a runner who presses the button has said where the boundary is
  /// more precisely than a distance rule ever could.
  final List<RunSplit> _laps = <RunSplit>[];
  double _lapAnchorMeters = 0;
  Duration _lapAnchorElapsed = Duration.zero;

  void _markLap() {
    final distance = _distanceM - _lapAnchorMeters;
    final duration = _elapsed - _lapAnchorElapsed;
    // A lap of nothing is a mistap, not a lap — and it gets no confirmation,
    // because confirming a thing that did not happen is worse than silence.
    if (distance < 1 || duration <= Duration.zero) return;
    unawaited(AppHaptics.commit());
    setState(() {
      _laps.add(
        RunSplit(
          index: _laps.length + 1,
          distanceMeters: distance,
          duration: duration,
        ),
      );
      _lapAnchorMeters = _distanceM;
      _lapAnchorElapsed = _elapsed;
    });
  }

  StreamSubscription<RunPoint>? _pointSub;
  StreamSubscription<RecorderStatus>? _statusSub;
  StreamSubscription<RecorderProblem?>? _problemSub;
  StreamSubscription<LiveHeart>? _heartSub;
  Timer? _ticker;

  /// Whole display units already felt, so a kilometre ticks once and not on
  /// every fix that lands inside it.
  int _milestonesFelt = 0;

  /// Whether the last look said the signal had gone, so the loss is announced
  /// on the edge rather than every second it stays lost.
  bool _signalWasLost = false;

  /// Whether the last verdict put the pace outside its range. See [_feelPace].
  bool _paceWasOut = false;

  @override
  void initState() {
    super.initState();
    _loadFocus();
    _pointSub = widget.recorder.points.listen((point) {
      _points.add(point);
      setState(() {
        _distanceM = processedDistanceMeters(_points);
        _splits = splitsFor(_points, splitMeters: splitMetersFor(widget.unit));
        _followSteps();
        _feelPace();
      });
      _feelMilestone();
      _speak();
    });
    _statusSub = widget.recorder.statusChanges.listen((status) {
      final RecorderStatus before = _status;
      setState(() => _status = status);
      _speakStatus(before, status);
      _syncTicker();
    });
    _problemSub = widget.recorder.problems.listen(
      (problem) => setState(() => _problem = problem),
    );
    // Read off the recorder as the screen is drawn, never kept here: only it
    // knows how old a reading is.
    _heartSub = widget.recorder.heartChanges.listen((_) => setState(() {}));
    widget.recorder.start();
    _status = widget.recorder.status;
    _problem = widget.recorder.problem;
    _syncTicker();
  }

  /// A repaint tick only while the clock is moving — elapsed itself is read
  /// from the recorder's wall clock, never accumulated here.
  void _syncTicker() {
    if (_status == RecorderStatus.recording) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _followSteps();
          _feelPace();
        });
        _feelSignal();
        _speak();
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _voice?.close();
    // Belt and braces. Every path that leaves this screen on purpose --
    // _finish (stop) and _cancel's confirmed dialog (discard) -- has already
    // settled the recorder by the time it gets here, and the PopScope above
    // stops a system Back from leaving any other way. This covers the path
    // nobody named: an ancestor unmounting the route some other way, which
    // must not leave the recorder running unseen underneath a screen that no
    // longer exists -- the "Recording your run" service and the GPS it
    // holds open for a run nothing will ever finish. Discarded rather than
    // stopped, because an unplanned teardown is not the runner pressing
    // Finish and must not silently bank a run they never confirmed.
    final status = widget.recorder.status;
    if (status == RecorderStatus.recording || status == RecorderStatus.paused) {
      unawaited(widget.recorder.discard());
    }
    _sheetExtent.dispose();
    _pointSub?.cancel();
    _statusSub?.cancel();
    _problemSub?.cancel();
    _heartSub?.cancel();
    _ticker?.cancel();
    _undoSkip?.cancel();
    _skipSettling?.cancel();
    super.dispose();
  }

  Future<void> _loadFocus() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null || !mounted) return;
      setState(() => _focus = LatLng(last.latitude, last.longitude));
    } catch (_) {
      // No cached fix, or no permission to read one. Nothing to say.
    }
  }

  Duration get _elapsed => widget.recorder.elapsed;

  void _followSteps() {
    final bool moved = _follower?.update(_distanceM, _elapsed) ?? false;
    // A new step is judged on its own running.
    if (moved) {
      _standing = PaceStanding.unknown;
      _paceWasOut = false;
    }
  }

  /// The finish time the race is on for, at the average pace so far.
  ///
  /// **Held back until the verdict would be** ([kVerdictWarmUpMeters], 400 m):
  /// every run starts from a standstill, and a projection off the first
  /// hundred metres is a pen, a crowd and a start mat, not a pace.
  ///
  /// Read off the phone's distance, which reads long on a race course. The
  /// projection is therefore a little optimistic, by the same couple of per
  /// cent the finish line comes after the countdown reaches zero; the start
  /// screen says so before the race rather than this figure apologising for
  /// it during one.
  String _projectedFinish(double raceMeters) {
    if (_distanceM < kVerdictWarmUpMeters || _elapsed == Duration.zero) {
      return _dashes;
    }
    final ms = _elapsed.inMilliseconds * raceMeters / _distanceM;
    return Duration(milliseconds: ms.round()).hoursMinutesSeconds;
  }

  bool get _recording => _status == RecorderStatus.recording;
  bool get _acquiring => _recording && _points.isEmpty && _problem == null;

  /// A problem stopped the run before it began: the recorder abandoned the row
  /// and went back to idle, so there is nothing to resume and nothing to
  /// finish. Distinct from a problem mid-run, which leaves a real run paused
  /// or still recording behind it.
  bool get _neverStarted =>
      _problem != null && _status == RecorderStatus.idle && _points.isEmpty;

  /// Fixes have stopped arriving, and nothing reported it.
  ///
  /// Distinct from [_acquiring], which is the honest opening state of a run
  /// that has not had a fix *yet*. This is a run that was being tracked and has
  /// gone quiet — a tunnel, a permission downgraded mid-run, an OS that has
  /// deprioritised the app. No stream errors, so [_problem] stays null, and
  /// without this the screen goes on saying "Recording" over a frozen distance
  /// for as long as the runner cares to look at it.
  bool get _signalLost {
    if (!_recording || _problem != null) return false;
    final since = widget.recorder.sinceLastFix;
    return since != null && since >= kStaleFixAfter;
  }

  String get _statusLabel {
    if (_finishing) return 'Saving your run';
    if (_problem != null) return 'Not recording';
    if (_acquiring) return 'Acquiring GPS';
    if (!_recording) return 'Paused';
    if (_signalLost) return 'No signal';
    return 'Recording';
  }

  static const double _paceFloorMeters = 100;

  /// `--:--`, with no unit: the label carries that.
  static const String _dashes = '--:--';

  /// Minutes and seconds only. The label says `/km`.
  String _bare(Pace pace) {
    final text = pace.format(widget.unit);
    final suffix = ' ${widget.unit.paceSuffix}';
    return text.endsWith(suffix)
        ? text.substring(0, text.length - suffix.length)
        : text;
  }

  String get _averagePace {
    if (_distanceM < _paceFloorMeters || _elapsed == Duration.zero) {
      return _dashes;
    }
    return _bare(Pace.from(Distance.meters(_distanceM), _elapsed));
  }

  /// The live pace, or null once the fixes stop as well as when there has not
  /// been enough movement to say.
  ///
  /// [rollingPace] windows off the newest point's own timestamp and is handed
  /// no clock, so it cannot tell a runner who has stopped from a phone that has
  /// stopped hearing satellites: it keeps returning the last honest window for
  /// as long as the screen is open. This is the half of its contract only the
  /// caller can keep, because only the caller knows what time it is.
  ///
  /// Dashed rather than greyed, which is the treatment the *average* gets in
  /// the same state. The distinction is real: an average over a run that
  /// happened is still a fact about that run, and stops being updated. A
  /// current pace over fixes that stopped arriving is not a fact about
  /// anything.
  Pace? get _current => _signalLost ? null : rollingPace(_points);

  /// Whether the run has gone far enough, or long enough, to be judged.
  ///
  /// See [kVerdictWarmUpMeters]. Note this gates the *verdict*, not the pace:
  /// the figure keeps updating from the first honest window, because reporting
  /// what somebody is doing and telling them to do something else are
  /// different claims with different burdens of proof.
  bool get _warmedUp {
    // The pace is taken over the last half minute, so for the first half minute
    // of a rep it is still mostly the jog before it.
    final StepFollower? steps = _follower;
    if (steps != null && !steps.onFirst && steps.inStep < kLivePaceWindow) {
      return false;
    }
    return _distanceM >= kVerdictWarmUpMeters || _elapsed >= kVerdictWarmUpTime;
  }

  String get _currentPace {
    final pace = _current;
    return pace == null ? _dashes : _bare(pace);
  }

  /// The range to hold now, or null when there is none: no session, no time
  /// trial to work it out from, or a stretch with nothing to judge.
  ///
  /// **The step's own range where the session has steps**, and never the wider
  /// zone as well (docs/run-2.0.0.md, 5.3). The jog between reps has none on
  /// purpose: it is shorter than it takes to measure a pace.
  PaceBand? get _band {
    final StepFollower? steps = _follower;
    if (steps != null) {
      final SingleStep? step = steps.current?.step ?? _wholeSession;
      return step == null || step.role == StepRole.recovery ? null : step.pace;
    }
    final session = widget.plannedSession;
    final paces = widget.paces;
    if (session == null || paces == null) return null;
    // An interval session with no steps, stored before 2.0.0. One range over
    // work and recovery alike would tell somebody jogging that they are
    // failing, so there is none.
    if (session.kind == SessionKind.interval) return null;
    return bandFor(session.kind, paces);
  }

  /// The one step of a session that is a single run, which still holds after
  /// the distance has gone by.
  SingleStep? get _wholeSession {
    final List<SessionStep> steps =
        widget.plannedSession?.steps ?? const <SessionStep>[];
    return steps.length == 1 && steps.single is SingleStep
        ? steps.single as SingleStep
        : null;
  }

  /// More than one step, so the screen names the one being run.
  bool get _stepped => _follower != null && _wholeSession == null;

  /// Whether the pace leads. See the class doc.
  bool get _paceLeads {
    if (_neverStarted) return false;
    final StepFollower? steps = _follower;
    if (steps == null) return _band != null;
    return widget.plannedSession!.steps.any(
      (step) => switch (step) {
        SingleStep(:final pace) => pace != null,
        RepeatStep(:final work) => work.pace != null,
      },
    );
  }

  /// Whether today's band is a **ceiling** rather than a corridor.
  ///
  /// The two instructions are not worth the same. On an easy, recovery or long
  /// session, running slower than the band is the session working, not failing:
  /// nobody's aerobic base suffers from twenty seconds a kilometre, and the
  /// point of the day is time on the feet. Running *faster* defeats it
  /// entirely, so "ease off" earns its place and "pick it up" does not — it is a
  /// quality-session rule applied to a day that is not about pace, and it fires
  /// hardest on a tired runner at the end of a long one, which is the worst
  /// possible moment to nag somebody for being tired.
  ///
  /// On threshold, marathon pace and a time trial the pace *is* the session, so
  /// both directions are real. Intervals never get a band at all — see [_band].
  bool get _effortCapped => switch (_effortNow) {
    SessionKind.easy || SessionKind.recovery || SessionKind.long => true,
    SessionKind.threshold ||
    SessionKind.marathonPace ||
    SessionKind.timeTrial => false,
    // No band on these, so the answer is never used. Spelled out rather than
    // defaulted so a new kind has to be considered here.
    SessionKind.interval ||
    SessionKind.rest ||
    SessionKind.strength ||
    null => false,
  };

  /// How hard the runner is meant to be going: the step's effort where there
  /// are steps, so a warm-up is judged as easy running.
  SessionKind? get _effortNow =>
      _follower?.current?.step.effort ?? widget.plannedSession?.kind;

  /// Where the current effort sits, with hysteresis.
  ///
  /// **Sticky on purpose.** GPS pace is noisy enough that a bare comparison
  /// flips the verdict every second or two, and a readout that alternates
  /// between "ease off" and "on target" while the runner holds one effort is an
  /// irritant they will turn off. Leaving the band needs a clear margin;
  /// returning to it does not. The same hysteresis the autopause uses, for the
  /// same reason.
  PaceStanding _standingFor(PaceBand band, Pace? current) {
    if (current == null) return PaceStanding.unknown;
    // A ceiling has no lower edge to fall off, so being under it is simply
    // being within it. Resolved here rather than in the copy so the rail, the
    // verdict and the hysteresis all agree about what state the runner is in.
    if (_effortCapped) {
      final capped = _rawStandingFor(band, current);
      return capped == PaceStanding.under ? PaceStanding.inBand : capped;
    }
    return _rawStandingFor(band, current);
  }

  PaceStanding _rawStandingFor(PaceBand band, Pace? current) {
    if (current == null) return PaceStanding.unknown;
    final now = current.secondsPerKilometer;
    final slow = band.slow.secondsPerKilometer;
    final fast = band.fast.secondsPerKilometer;
    // A margin proportional to the band, so it scales with the runner rather
    // than being a fixed number of seconds that means different things at
    // 4:00 /km and at 7:00 /km.
    final margin = (slow - fast) * kPaceMarginShare;

    if (_standing == PaceStanding.inBand) {
      if (now > slow + margin) return PaceStanding.under;
      if (now < fast - margin) return PaceStanding.over;
      return PaceStanding.inBand;
    }
    if (now > slow) return PaceStanding.under;
    if (now < fast) return PaceStanding.over;
    return PaceStanding.inBand;
  }

  /// The marker's place along the rail, 0 (slow) to 1 (fast).
  ///
  /// The rail is wider than the band so that being outside it is still drawn
  /// somewhere, rather than pinned to an edge with no sense of by how much.
  double _railPosition(PaceBand band, Pace current) {
    final slow = band.slow.secondsPerKilometer;
    final fast = band.fast.secondsPerKilometer;
    final width = slow - fast;
    if (width <= 0) return 0.5;

    const inside = PaceBandMeter.defaultBandStart;
    const span = PaceBandMeter.defaultBandEnd - inside;
    final now = current.secondsPerKilometer;

    // Linear inside the band, where a second either way is the whole question.
    if (now <= slow && now >= fast) {
      return inside + span * ((slow - now) / width);
    }

    // **Compressed outside it, rather than clamped.**
    //
    // The rail used to extend one band-width-ish past each edge and then clamp,
    // which meant it delivered the opposite of what it promised: the meter's
    // own doc says the rail is wider than the band "so that being outside it is
    // still drawn somewhere, rather than pinned to an edge with no sense of by
    // how much", and a band is about thirty seconds wide, so anything much past
    // half a minute off pinned and stopped saying anything. Somebody two
    // minutes down got the same mark as somebody thirty-five seconds down.
    //
    // A band width out spends half the remaining rail, two widths three
    // quarters, and so on — approaching the end without ever arriving. The
    // marker therefore always moves when the pace moves, and the gradation
    // stays finest where the runner is closest to the band, which is where it
    // is worth having.
    final overshoot = now > slow ? (now - slow) / width : (fast - now) / width;
    final compressed = inside * (overshoot / (overshoot + 1));
    return now > slow ? inside - compressed : inside + span + compressed;
  }

  /// The sentence under the pace: how it is going, and what to hold.
  ///
  /// Before there is a verdict it is the instruction on its own, and with no
  /// pace to judge it says that it is looking. While the run is paused it does
  /// not judge anybody for standing still.
  String? _paceLine(PaceBand? band, Pace? current) {
    if (_problem != null) return null;
    if (_skipLine case final String skipped) return skipped;
    if (band == null) {
      return _follower?.current?.step.role == StepRole.recovery
          ? 'Jog. Very easy.'
          : null;
    }
    final String ask = _effortCapped
        // Naming a slow edge implies that falling below it means something,
        // and on these days it does not.
        ? 'No faster than ${_bare(band.fast)}.'
        : 'Hold ${formatPaceRange(band, widget.unit)}.';
    // The figure over this is the last pace run, and nobody is running it.
    if (_status == RecorderStatus.paused) return 'Paused. $ask';
    if (!_recording) return ask;
    // Said for what it is: with the fixes gone there is no pace to find.
    if (_signalLost) return 'No GPS signal. Time is still running.';
    if (current == null) return 'Finding your pace.';
    return switch (_standing) {
      PaceStanding.under => 'Pick it up. $ask',
      PaceStanding.inBand => 'On pace. $ask',
      PaceStanding.over => 'Ease off. $ask',
      PaceStanding.unknown => ask,
    };
  }

  /// Asks again, for the one refusal that can be asked again.
  ///
  /// `_ensureAvailable` in the geolocator source already re-requests when the
  /// permission is merely `denied`, so starting again is the whole retry. If it
  /// comes back refused — or refused permanently, which is what a second
  /// refusal becomes on Android and what iOS reports immediately — the recorder
  /// emits the new problem and this panel redraws itself into the state that
  /// offers Settings instead. Nothing here needs to know which platform it is
  /// on.
  Future<void> _askAgain() => widget.recorder.start();

  /// A kilometre — or a mile — turning over.
  ///
  /// **One of only three haptics on this screen the runner did not ask for**, and
  /// it is the case [AppHaptics.milestone] exists for: somebody mid-stride
  /// cannot read a screen, and the distance ticking past a round number is the
  /// thing they would look down for if they could.
  ///
  /// Counted off the display unit rather than off `_splits`, for two reasons.
  /// `splitsFor` includes a trailing *partial* split, so its length grows the
  /// moment a new kilometre starts rather than when one finishes. And a runner
  /// in miles should feel a mile, not a kilometre they never asked to be
  /// measured in.
  void _feelMilestone() {
    if (!_recording) return;
    final whole = Distance.meters(
      _distanceM,
    ).inDisplayUnit(widget.unit).floor();
    if (whole <= _milestonesFelt) return;
    _milestonesFelt = whole;
    unawaited(AppHaptics.milestone());
  }

  /// The signal going, felt on the edge.
  ///
  /// Another unbidden one, and it earns the exception the same way: the run
  /// carries on looking like a run — the clock still moves — while the distance
  /// quietly stops growing. A runner who cannot look would otherwise find out
  /// at the end. Fired once as it goes and once as it returns, never every
  /// second it stays gone.
  void _feelSignal() {
    final lost = _signalLost;
    if (lost == _signalWasLost) return;
    _signalWasLost = lost;
    unawaited(lost ? AppHaptics.problem() : AppHaptics.selection());
  }

  /// The pace leaving its range, and coming back to it.
  ///
  /// The third unbidden one. The sentence under the figure changes by two
  /// words, which nobody mid-stride reads, and spoken cues are off until the
  /// runner turns them on. Without this a rep run too fast is found out at the
  /// end of it. Fired once as the pace goes out and once as it returns, with
  /// the verdict's own margin, so a pace on the edge does not buzz twice a
  /// minute. A new step starts again: it has a range of its own.
  ///
  /// Judged here as well as in `build`, because a locked phone draws nothing.
  void _feelPace() {
    final PaceBand? band = _band;
    if (band == null || !_recording || _problem != null) return;
    _standing = _warmedUp ? _standingFor(band, _current) : PaceStanding.unknown;
    if (_standing == PaceStanding.unknown) return;
    final bool out = _standing != PaceStanding.inBand;
    if (out == _paceWasOut) return;
    _paceWasOut = out;
    unawaited(out ? AppHaptics.drift() : AppHaptics.selection());
  }

  /// A state the runner chose, and one they often choose without looking: at a
  /// crossing, mid-sentence. The tick is how they know it took, and the button
  /// gives it.
  Future<void> _togglePause() =>
      _recording ? widget.recorder.pause() : widget.recorder.resume();

  Future<void> _finish() async {
    if (_finishing) return; // already settling this run — see [_finishing]
    setState(() => _finishing = true);
    _voice?.close();
    unawaited(AppHaptics.commit());
    await widget.recorder.stop();
    if (!mounted) return;
    widget.onFinish?.call();
  }

  Future<void> _cancel() async {
    // Nothing was recorded, so there is no progress to warn about losing.
    if (_neverStarted) return _leaveUnstarted();
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatementDialog(
        title: 'Discard this run?',
        body: <Widget>[
          Text('Your progress won’t be saved.', style: StatementDialog.words),
        ],
        actions: <Widget>[
          PillButton(
            label: 'Keep running',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          Center(
            child: AppTextButton(
              label: 'Discard',
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ),
        ],
      ),
    );
    if (discard != true) return;
    _voice?.close();
    await widget.recorder.discard();
    if (mounted) widget.onCancel?.call();
  }

  /// Leaves a run that never started. No question first: nothing was recorded,
  /// and "your progress won't be saved" would be about progress there is none
  /// of. Discarded rather than stopped, so no empty run reaches the log.
  Future<void> _leaveUnstarted() async {
    await widget.recorder.discard();
    if (mounted) widget.onCancel?.call();
  }

  /// What the screen calls the run: the step under way, or the session.
  String get _title {
    if (_neverStarted) return 'Not recording';
    if (widget.raceMeters case final double race) {
      return raceName(race) ?? 'Race';
    }
    final PlannedSession? session = widget.plannedSession;
    if (session == null) return 'Free run';
    final RunStep? now = _stepped ? _follower!.current : null;
    if (now == null) return sessionName(session);
    return switch (now.step.role) {
      StepRole.warmUp => 'Warm up',
      StepRole.coolDown => 'Cool down',
      StepRole.recovery => 'Jog after rep ${now.rep}',
      StepRole.work when now.rep != null => 'Rep ${now.rep} of ${now.of}',
      StepRole.work => 'Main block',
      StepRole.steady => sessionName(session),
    };
  }

  /// How far through what was asked for, or null on a run with nothing to be
  /// part way through.
  ({int total, int completed, double current})? get _progress {
    if (_neverStarted) return null;
    if (_stepped) return _follower!.progress;
    final PlannedSession? session = widget.plannedSession;
    final double target =
        widget.raceMeters ??
        (session == null
            ? 0
            : prescribedMeters(session.distanceMeters, widget.unit));
    if (target <= 0) return null;
    return (total: 1, completed: 0, current: _distanceM / target);
  }

  /// The rows about the step under way: what is left of it, and what follows.
  List<RunRow> _stepRows(RunStep now) {
    final String of = switch (now.step.role) {
      StepRole.warmUp => 'the warm-up',
      StepRole.coolDown => 'the cool-down',
      StepRole.recovery => 'this jog',
      StepRole.work when now.rep != null => 'this rep',
      StepRole.work || StepRole.steady => 'this block',
    };
    final StepFollower steps = _follower!;
    final Duration? time = steps.leftTime;
    final (String left, String said) = time != null
        ? (time.hoursMinutesSeconds, sayTime(time))
        : _leftOf(steps.leftMeters!);
    final String? then = switch (steps.next) {
      null => null,
      final RunStep next => switch (next.step.role) {
        StepRole.recovery => switch (next.step.duration) {
          final Duration jog when jog.inSeconds < 120 =>
            '${jog.inSeconds} s jog',
          final Duration jog => '${jog.inMinutes} min jog',
          null => 'Jog',
        },
        StepRole.work when next.rep != null => 'Rep ${next.rep} of ${next.of}',
        StepRole.work || StepRole.steady => 'Main block',
        StepRole.warmUp => 'Warm up',
        StepRole.coolDown => 'Cool down',
      },
    };
    return <RunRow>[
      RunRow('Left in $of', left, said: 'Left in $of, $said'),
      if (then != null)
        RunRow(
          'Then',
          then,
          said: 'Then, ${then.replaceFirst(' s jog', ' second jog')}',
        ),
    ];
  }

  /// `380 m`, to the nearest ten, or `1.20 km`.
  (String, String) _leftOf(double meters) {
    if (widget.unit.isMetric && meters < 1000) {
      final int m = (meters / 10).ceil() * 10;
      return ('$m m', '$m metres');
    }
    final String figure = Distance.meters(
      meters,
    ).inDisplayUnit(widget.unit).toStringAsFixed(2);
    return (
      '$figure ${widget.unit.distanceSuffix}',
      sayDistance(figure, widget.unit),
    );
  }

  /// The table under the figure. Never more than four rows.
  List<RunRow> _rows() {
    if (_neverStarted) return const <RunRow>[];
    final UnitSystem unit = widget.unit;
    final PlannedSession? session = widget.plannedSession;
    final double? race = widget.raceMeters;
    final RunStep? now = _stepped ? _follower!.current : null;

    RunRow paceRow(String label, String value, {bool stale = false}) => RunRow(
      '$label ${unit.paceSuffix}',
      value,
      said: '$label, ${sayPace(value, unit) ?? 'not known yet'}',
      quiet: stale || value == _dashes,
    );

    final LiveHeart heart = widget.recorder.heart;
    if (heart is HeartReading || heart is HeartLost) _heartSeen = true;

    return <RunRow>[
      if (now != null)
        ..._stepRows(now)
      else if (race != null || (session?.distanceMeters ?? 0) > 0)
        () {
          final left = race != null
              ? _remainingTo(race, _distanceM, unit)
              : _remaining(session!, _distanceM, unit);
          return RunRow(
            left.label,
            '${left.value} ${unit.distanceSuffix}',
            said: '${left.label}, ${sayDistance(left.value, unit)}',
          );
        }(),
      if (!_paceLeads) paceRow('Pace', _currentPace),
      // While the signal is gone the average is a growing time over a distance
      // that has stopped, so it stands back: it is not being measured.
      if (session == null && race == null)
        paceRow('Average', _averagePace, stale: _signalLost),
      if (_heartSeen)
        switch (heart) {
          HeartReading(:final int bpm) => RunRow(
            'Heart rate',
            '$bpm bpm',
            said: 'Heart rate, $bpm beats per minute',
          ),
          HeartOff() || HeartWaiting() || HeartLost() => const RunRow(
            'Heart rate',
            '--',
            said: 'Heart rate, no reading',
            quiet: true,
          ),
        },
    ];
  }

  Widget _figure(PaceBand? band, Pace? current) {
    final UnitSystem unit = widget.unit;
    if (_paceLeads) {
      return LeadingFigure(
        label: 'Pace ${unit.paceSuffix}',
        value: _currentPace,
        said: 'Pace, ${sayPace(_currentPace, unit) ?? 'not known yet'}',
        // Standing still, it is the last pace run and not this one.
        absent: _currentPace == _dashes || _status == RecorderStatus.paused,
        line: _paceLine(band, current),
      );
    }
    final String far = Distance.meters(
      _distanceM,
    ).inDisplayUnit(unit).toStringAsFixed(2);
    final double? race = _problem == null ? widget.raceMeters : null;
    final String finish = race == null ? _dashes : _projectedFinish(race);
    return LeadingFigure(
      label: 'Distance',
      value: far,
      unit: unit.distanceSuffix,
      said: 'Distance, ${sayDistance(far, unit)}',
      line: race != null
          ? 'Finish at this pace: $finish'
          : _paceLine(band, current),
      lineSaid: race != null && finish == _dashes
          ? 'Finish at this pace, not known yet'
          : null,
    );
  }

  /// What is under the figures once the panel is opened, none of which anybody
  /// reads while moving.
  List<Widget> _details(PaceBand? band, Pace? current, {required bool brief}) {
    final UnitSystem unit = widget.unit;
    // A run that never started has no session to describe: the panel has just
    // said that nothing is being recorded.
    final PlannedSession? session = _neverStarted
        ? null
        : widget.plannedSession;
    final double? climb = climbMeters(_points);
    final bool cues =
        widget.speaker != null && widget.onSpokenCues != null && !_neverStarted;
    return <Widget>[
      if (_skipShown || cues)
        Row(
          children: <Widget>[
            if (_skipShown) Expanded(child: LapButton(onPressed: _markLap)),
            if (_skipShown && cues) const SizedBox(width: AppSpacing.md),
            if (cues)
              Expanded(
                child: CuesButton(on: _spoken, onPressed: _toggleSpoken),
              ),
          ],
        ),
      if (band != null && _problem == null)
        // Where in the range the pace is, for somebody who has stopped to look.
        // The sentence under the figure is what is read while running.
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              PaceBandMeter(
                standing: _standing,
                position: current == null ? 0.5 : _railPosition(band, current),
                // Lit from the start on a day with only a fast edge, so lit
                // always means that the pace is fine.
                bandStart: _effortCapped ? 0 : PaceBandMeter.defaultBandStart,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  for (final String end in const <String>['Slower', 'Faster'])
                    Text(
                      end,
                      style: AppType.text(13, color: AppColors.textLabel),
                    ),
                ],
              ),
            ],
          ),
        ),
      if (session != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TargetBand(
              name: _stepped ? sessionName(session) : null,
              unit: unit,
              doneMeters: _distanceM,
              // As it was said to the runner, who was told 4 mi and not 4.35.
              targetMeters: prescribedMeters(session.distanceMeters, unit),
            ),
            if (_stepped) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              // Wider than the column by the highlight's reach, so the step
              // under way is lifted out and every row still lines up.
              LayoutBuilder(
                builder: (context, box) => FractionallySizedBox(
                  widthFactor:
                      (box.maxWidth + 2 * RuledTable.bleed) / box.maxWidth,
                  child: SessionStepsTable(
                    session: session,
                    unit: unit,
                    inset: RuledTable.bleed,
                    current: _follower?.current?.step,
                  ),
                ),
              ),
            ],
            // Not twice on one panel.
            if (!brief) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _EffortBrief(effort: effortFor(session.kind)),
            ],
          ],
        ),
      if (climb != null)
        RunRows(
          rowHeight: 48,
          rows: <RunRow>[
            RunRow(
              'Climb',
              Elevation.metres(climb).label(unit),
              said: 'Climb, ${Elevation.metres(climb).label(unit)}',
            ),
          ],
        ),
      if (_laps.isNotEmpty)
        _table(
          'Laps',
          LiveSplits(name: 'Lap', splits: _laps, unit: unit, newestFirst: true),
        ),
      if (_splits.isNotEmpty)
        _table(
          'Splits',
          LiveSplits(name: 'Split', splits: _splits, unit: unit),
        ),
    ];
  }

  static Widget _table(String name, Widget table) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      RunHeading(name),
      const SizedBox(height: AppSpacing.sm),
      table,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final PaceBand? band = _band;
    final Pace? current = _current;
    // Unknown until warmed up, which reads as the instruction on its own. The
    // first pace of a run is an acceleration off a standstill, so judged any
    // sooner it says "you are slow" to everybody.
    if (band != null) {
      _standing = _warmedUp
          ? _standingFor(band, current)
          : PaceStanding.unknown;
    }

    return PopScope(
      // A live run has no Back. The Android back gesture and the iOS edge swipe
      // used to pop this screen outright and leave the recorder going, unseen.
      // Back asks the same question as the close button.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_cancel());
      },
      child: Scaffold(
        backgroundColor: AppColors.groundLive,
        body: RunUnit(
          unit: widget.unit,
          child: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) => box.maxWidth > box.maxHeight * 1.2
                  ? _sideways(band, current)
                  : _upright(band, current),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => RunningHeader(
    title: _title,
    elapsed: _elapsed,
    status: _neverStarted ? null : _statusLabel,
    statusLoud:
        _finishing ||
        !_recording ||
        _signalLost ||
        _acquiring ||
        _problem != null,
    // The pulse is the screen's claim that something is arriving. It stops when
    // nothing is.
    pulsing: _recording && !_signalLost && _problem == null,
    signal: gpsSignalFor(
      widget.recorder.lastFix,
      sinceFix: widget.recorder.sinceLastFix,
    ),
    progress: _progress,
    lead: _stepped && !_neverStarted ? _follower!.lead : null,
    tail: _stepped && !_neverStarted ? _follower!.tail : null,
    distance: _paceLeads ? _distanceM : null,
    showFigures: !_peeking && !_neverStarted,
    onCancel: widget.onCancel == null ? null : _cancel,
  );

  Widget _controls() => Padding(
    padding: EdgeInsets.fromLTRB(
      AppSpacing.screen,
      AppSpacing.md,
      AppSpacing.screen,
      math.max(MediaQuery.paddingOf(context).bottom + 6, AppSpacing.xl),
    ),
    child: RunningControls(
      recording: _recording,
      finishing: _finishing,
      onLap: _markLap,
      onTogglePause: _togglePause,
      onFinish: _finish,
      onSkip: _skipShown ? _skipStep : null,
      skipLabel: switch (_follower?.current?.step.role) {
        StepRole.work when _follower!.current!.rep != null => 'Skip rep',
        StepRole.recovery => 'Skip jog',
        _ => 'Skip',
      },
      onUndoSkip: _skipShown && _undoSkip != null ? _unskipStep : null,
      onLeave: _neverStarted && widget.onCancel != null
          ? _leaveUnstarted
          : null,
      leaveIsMain: _problem == null || !_ProblemLine.hasRemedy(_problem!),
    ),
  );

  Widget _problemLine() =>
      _ProblemLine(problem: _problem!, onAskAgain: _askAgain);

  /// The figure on the left, the rest on the right. No map: there is no height
  /// for one, and the figures are what the screen is for.
  Widget _sideways(PaceBand? band, Pace? current) {
    // The panel is not here, so it is not down.
    _peeking = false;
    final List<RunRow> rows = _rows();
    return Column(
      children: <Widget>[
        _header(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_problem != null) ...<Widget>[
                        _problemLine(),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      if (!_neverStarted) _figure(band, current),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => ListView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.screen,
                            AppSpacing.sm,
                            AppSpacing.screen,
                            AppSpacing.lg,
                          ),
                          children: <Widget>[
                            if (rows.isNotEmpty)
                              // As tall as the room there is, so what comes
                              // after is out of sight until it is scrolled to,
                              // as it is on the panel, and not cut in half.
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: math.max(
                                    0,
                                    box.maxHeight - AppSpacing.sm,
                                  ),
                                ),
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  heightFactor: 1,
                                  child: RunRows(rows: rows, rowHeight: 48),
                                ),
                              ),
                            for (final Widget part in _details(
                              band,
                              current,
                              brief: false,
                            )) ...<Widget>[
                              const SizedBox(height: AppSpacing.xl),
                              part,
                            ],
                          ],
                        ),
                      ),
                    ),
                    _controls(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _upright(PaceBand? band, Pace? current) => Column(
    children: <Widget>[
      _header(),
      Expanded(
        child: LayoutBuilder(
          builder: (context, box) =>
              _mapAndPanel(context, box.maxHeight, band, current),
        ),
      ),
      _controls(),
    ],
  );

  Widget _mapAndPanel(
    BuildContext context,
    double height,
    PaceBand? band,
    Pace? current,
  ) {
    final String tiles =
        widget.tileUrlTemplate ?? AppConfig.current.mapTileUrlTemplate;
    final String credit =
        widget.attribution ?? AppConfig.current.mapAttribution;
    final double text = MediaQuery.textScalerOf(context).scale(16) / 16;

    final List<RunRow> rows = _rows();
    final Widget figure = _figure(band, current);
    // A short phone keeps a fourth row on screen by closing the rows up.
    final double rowHeight = MediaQuery.sizeOf(context).height < 700 ? 40 : 48;

    // What the session should feel like, while the pace has nothing to say yet.
    // It takes its room from the map, so it is there only where that leaves a
    // map worth having. Two lines, whatever the text: the height is counted on.
    final double briefHeight = AppSpacing.sm + 2 * _EffortBrief.line * text;
    final double without =
        _figuresHeight ??
        _guess(rows: rows.length, rowHeight: rowHeight, text: text);
    final bool brief =
        !_neverStarted &&
        widget.plannedSession != null &&
        _problem == null &&
        (_follower?.onFirst ?? true) &&
        !_warmedUp &&
        height - without - briefHeight >= kLeastMapHeight;

    final PanelStops stops = PanelStops.of(
      height,
      figures: without + (brief ? briefHeight : 0),
      // Nor anything to pull the panel down to.
      peek: _neverStarted
          ? double.infinity
          : _handleHeight + PeekFigures.heightAt(text) + AppSpacing.sm,
    );

    /// How much of the map the panel leaves showing.
    double mapLeft(double extent) =>
        (1 - (extent == 0 ? stops.rest : extent)) * height;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ValueListenableBuilder<double>(
          valueListenable: _sheetExtent,
          // Built once and passed through: the map must not be rebuilt on every
          // frame of a drag.
          child: RouteMap(
            points: _points,
            focus: _focus,
            interactive: true,
            follow: _following,
            onUserPan: _stopFollowing,
            showPosition: true,
            followZoom: 16,
            // Silent when recording has failed: the panel has just said why
            // there is nothing to draw.
            emptyLabel: _problem == null ? 'Finding you' : null,
            tileUrlTemplate: tiles,
            attribution: credit,
            // Drawn below instead, above the panel: this map's own bottom edge
            // is behind it.
            showCredit: false,
          ),
          builder: (context, extent, child) {
            final double left = mapLeft(extent);
            final bool worth = left >= kLeastMapHeight;
            return Positioned(
              // The camera centres on the runner, so the map is moved up until
              // its centre is the middle of the part that can be seen.
              top: left / 2 - height / 2,
              left: 0,
              right: 0,
              height: height,
              child: IgnorePointer(
                ignoring: !worth,
                child: AnimatedOpacity(
                  opacity: worth ? 1 : 0,
                  duration: AppMotion.base,
                  child: child,
                ),
              ),
            );
          },
        ),

        // The map comes out of the ground at the top and goes back into it
        // where the panel starts, so nothing has an edge.
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 56,
          child: _Fade(down: true),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _sheetExtent,
          builder: (context, extent, child) => Positioned(
            left: 0,
            right: 0,
            bottom: height - mapLeft(extent) - 1,
            height: 72,
            child: child!,
          ),
          child: const _Fade(down: false),
        ),

        // The provider's credit, on the part of the map that can be seen.
        // Before the first fix there are no tiles, and nothing to credit.
        if (tiles.isNotEmpty &&
            credit.isNotEmpty &&
            (_points.isNotEmpty || _focus != null))
          ValueListenableBuilder<double>(
            valueListenable: _sheetExtent,
            builder: (context, extent, child) =>
                mapLeft(extent) < kLeastMapHeight
                ? const SizedBox.shrink()
                : Positioned(
                    // Beside the recentre control while it is showing.
                    right: _following
                        ? AppSpacing.md
                        : AppSpacing.screen + 44 + AppSpacing.sm,
                    bottom: height - mapLeft(extent) + 4,
                    child: child!,
                  ),
            child: MapCredit(text: credit),
          ),

        // **Only while the map is parked.** A recentre button on a map that is
        // already centred is furniture.
        if (!_following)
          ValueListenableBuilder<double>(
            valueListenable: _sheetExtent,
            builder: (context, extent, child) =>
                mapLeft(extent) < kLeastMapHeight
                ? const SizedBox.shrink()
                : Positioned(
                    right: AppSpacing.screen,
                    bottom: height - mapLeft(extent) + AppSpacing.sm,
                    child: child!,
                  ),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: 44,
                child: AppIconButton(
                  onPressed: _recentre,
                  tooltip: 'Recentre',
                  icon: Icons.my_location,
                  size: 20,
                  padding: EdgeInsets.zero,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),

        _Panel(
          stops: stops,
          onExtent: (double extent) => _sheetExtent.value = extent,
          onPeek: (bool peeking) => setState(() => _peeking = peeking),
          peek: PeekFigures(
            distanceM: _distanceM,
            elapsed: _elapsed,
            unit: widget.unit,
          ),
          figures: ReportHeight(
            onHeight: (double drawn) {
              final double now = drawn - (brief ? briefHeight : 0);
              if (!mounted || now == _figuresHeight) return;
              setState(() => _figuresHeight = now);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const _Handle(),
                if (_problem != null) ...<Widget>[
                  _problemLine(),
                  const SizedBox(height: AppSpacing.lg),
                ],
                // A run that never started has no distance: a large 0.00 under
                // the reason said that something was being measured.
                if (!_neverStarted) figure,
                if (brief)
                  SizedBox(
                    height: briefHeight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: _EffortBrief(
                        effort: effortFor(
                          _effortNow ?? widget.plannedSession!.kind,
                        ),
                        maxLines: 2,
                      ),
                    ),
                  ),
                if (rows.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.lg),
                  RunRows(rows: rows, rowHeight: rowHeight),
                ],
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
          details: _details(band, current, brief: brief),
        ),
      ],
    );
  }

  /// How tall the figures will be, for the first frame only. After that they
  /// have been measured.
  double _guess({
    required int rows,
    required double rowHeight,
    required double text,
  }) =>
      _handleHeight +
      (_neverStarted ? 0 : 20 * text + NumeralScale.live.line + 24 * text) +
      (rows == 0 ? 0 : AppSpacing.lg + rows * (rowHeight + 1) + 1) +
      (_problem == null ? 0 : 150 * text) +
      AppSpacing.sm;
}

/// The bar that says the panel can be dragged.
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: AppSpacing.md),
    child: SheetHandle(),
  );
}

/// The ground of the screen, coming or going.
class _Fade extends StatelessWidget {
  const _Fade({required this.down});

  /// Solid at the top, or at the bottom.
  final bool down;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: PhotoGround.gradient(
          AppColors.groundLive,
          down
              ? const <ScrimStop>[(0, 1), (1, 0)]
              : const <ScrimStop>[(0, 0), (1, 1)],
        ),
      ),
    ),
  );
}

/// The figures, on a panel that drags over the map.
class _Panel extends StatefulWidget {
  const _Panel({
    required this.stops,
    required this.onExtent,
    required this.onPeek,
    required this.peek,
    required this.figures,
    required this.details,
  });

  final PanelStops stops;

  /// Reports how far up the panel is, so the map can follow it.
  final ValueChanged<double> onExtent;

  /// Told when the panel reaches its lowest stop, and when it leaves it.
  final ValueChanged<bool> onPeek;

  final Widget peek;

  /// What is read mid-stride, with the handle at its top.
  final Widget figures;

  /// What comes after it, once the panel is opened.
  final List<Widget> details;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  final DraggableScrollableController _sheet = DraggableScrollableController();

  /// Whether the panel is showing the two figures and not the full readout.
  bool _peeking = false;

  @override
  void initState() {
    super.initState();
    _sheet.addListener(_onExtentChanged);
  }

  @override
  void didUpdateWidget(_Panel old) {
    super.didUpdateWidget(old);
    // The panel moves by itself when what is in it grows, and says nothing.
    if (old.stops.rest != widget.stops.rest) _onExtentChanged();
  }

  @override
  void dispose() {
    _sheet.removeListener(_onExtentChanged);
    _sheet.dispose();
    super.dispose();
  }

  /// **Deferred to after the frame, and it has to be.**
  /// `DraggableScrollableController` notifies during layout, and both things
  /// this does would mark widgets dirty in the middle of it.
  void _onExtentChanged() {
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!mounted || !_sheet.isAttached) return;
      final double extent = _sheet.size;
      widget.onExtent(extent);

      // **Hysteresis, not a midpoint.** A single threshold swaps the content
      // back and forth while a finger rests on the boundary, which is a flicker
      // in the one place a runner is trying to read a number.
      final double? low = widget.stops.peek;
      final double span = low == null ? 0 : widget.stops.rest - low;
      final bool peek =
          low != null && extent < low + span * (_peeking ? 0.65 : 0.35);
      if (peek == _peeking) return;
      setState(() => _peeking = peek);
      widget.onPeek(peek);
    });
  }

  /// One callback in flight at a time. A drag notifies every frame.
  bool _pending = false;

  @override
  Widget build(BuildContext context) {
    final PanelStops stops = widget.stops;
    return DraggableScrollableSheet(
      controller: _sheet,
      // It opens on the figures. The lowest stop is somewhere you can go, not
      // where you start.
      initialChildSize: stops.rest,
      minChildSize: stops.all.first,
      maxChildSize: PanelStops.open,
      snap: true,
      snapSizes: stops.all,
      builder: (context, controller) => ColoredBox(
        color: AppColors.groundLive,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _list(controller),
            // Scrolled, what leaves the top goes into the ground and is not
            // cut off against the header. The figure is as tall as a thumb,
            // and half of one is a fault to look at.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 40,
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, child) => AnimatedOpacity(
                  opacity:
                      controller.positions.length == 1 && controller.offset > 0
                      ? 1
                      : 0,
                  duration: AppMotion.fast,
                  child: child,
                ),
                child: const _Fade(down: true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(ScrollController controller) => ListView(
    controller: controller,
    // At the lowest stop nothing overflows, and without this there would
    // be nothing to scroll and no way to drag the panel back up.
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
    // **One `ListView` throughout.** Swapping the list itself would detach
    // the `ScrollController` in the middle of a drag.
    children: _peeking
        ? <Widget>[const _Handle(), widget.peek]
        : <Widget>[
            widget.figures,
            for (final Widget part in widget.details) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              part,
            ],
            const SizedBox(height: AppSpacing.xl),
          ],
  );
}

/// How the session should feel, in the runner's words and not a watch's.
///
/// [effortFor] is a table in the app, so this is here with no signal and is
/// never written by a model. No effort out of ten: nobody eight kilometres in
/// is converting a number into how hard to run.
class _EffortBrief extends StatelessWidget {
  const _EffortBrief({required this.effort, this.maxLines});

  final SessionEffort effort;

  /// Capped above the fold, where its height is counted on. Then it is as many
  /// whole sentences as fit, and not a sentence that stops half way.
  final int? maxLines;

  static const double line = 22;

  static final TextStyle _style = AppType.text(
    15,
    color: AppColors.textQuiet,
    line: line,
  );

  @override
  Widget build(BuildContext context) {
    final int? most = maxLines;
    if (most == null) return Text(effort.feel, style: _style);
    return LayoutBuilder(
      builder: (context, box) {
        bool fits(String words) {
          final TextPainter painter = TextPainter(
            text: TextSpan(
              text: words,
              style: DefaultTextStyle.of(context).style.merge(_style),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: most,
          )..layout(maxWidth: box.maxWidth);
          final bool whole = !painter.didExceedMaxLines;
          painter.dispose();
          return whole;
        }

        final List<String> sentences = effort.feel.split(RegExp(r'(?<=\.) '));
        int kept = sentences.length;
        while (kept > 1 && !fits(sentences.take(kept).join(' '))) {
          kept--;
        }
        return Text(
          sentences.take(kept).join(' '),
          maxLines: most,
          overflow: TextOverflow.ellipsis,
          style: _style,
        );
      },
    );
  }
}

/// The first row on a planned day: what is left of today's session, or how
/// far past it the runner has gone.
///
/// **Counted against what the runner was told, not against what is stored.**
/// The stored number is metric and on a whole-kilometre grid; a miles runner
/// reads "4 mi" on Plan, which is 6,437 m, and a countdown against the stored
/// 7,000 m opened at 4.35 under a heading that said 4. Two numbers for one
/// session, and the one on the screen they are holding mid-run is the wrong
/// one. [prescribedMeters] is exactly this conversion and `fulfils` has always
/// judged the session by it — see `prescribed_distance.dart`, ADR-0011.
///
/// **And it goes past zero.** It used to clamp, which meant the figure froze at
/// `0.00` under a label still reading "To go": a prescription rendered as a meter
/// that fills and then stops, so running further read as either done or as
/// nothing at all. A prescription is a suggestion, never a floor and never a
/// ceiling (ADR-0011), and a runner who keeps going has made a decision rather
/// than overrun a target. So the label changes and the figure counts up again.
({String label, String value}) _remaining(
  PlannedSession session,
  double doneM,
  UnitSystem unit,
) {
  final prescribed = prescribedMeters(session.distanceMeters, unit);
  return _remainingTo(prescribed, doneM, unit);
}

/// What is left of [targetMeters], or how far past it, as the row
/// says it. A race's target is the course, exact: unlike a session it is not a
/// prescription to round, and 21.0975 km is the distance to the line.
///
/// It goes past zero for a race too, and more often than for a session: the
/// phone reads long on a race course, so the countdown reaches zero a few
/// hundred metres before the finish. "Past" is the honest thing to say then.
({String label, String value}) _remainingTo(
  double targetMeters,
  double doneM,
  UnitSystem unit,
) {
  final remaining = targetMeters - doneM;
  final past = remaining < 0;
  return (
    label: past ? 'Past' : 'To go',
    value: Distance.meters(
      remaining.abs(),
    ).inDisplayUnit(unit).toStringAsFixed(2),
  );
}

/// A problem, stated on the panel rather than as a banner over the map.
class _ProblemLine extends StatelessWidget {
  const _ProblemLine({required this.problem, required this.onAskAgain});

  final RecorderProblem problem;
  final Future<void> Function() onAskAgain;

  /// The states differ in remedy, so they differ in copy. Offering "Open
  /// Settings" for a switched-off Location Services toggle sends people to a
  /// screen that cannot fix it.
  ///
  /// The device-settings path is per-platform, and has to be: it read
  /// "Settings → Privacy & Security → Location Services" on every
  /// platform, which is Apple's path and simply wrong on Android. Harmless
  /// while there was one platform, a plain defect since ADR-0021 — and the kind
  /// that hides in copy rather than in code.
  String get _message => switch (problem) {
    RecorderProblem.locationServicesOff =>
      'Location Services are off, so this run cannot be tracked. '
          'Turn them on in $_locationServicesPath.',
    RecorderProblem.permissionDenied =>
      'Run needs your location to record a route. Nothing is being tracked '
          'until you allow it.',
    RecorderProblem.permissionDeniedForever =>
      'Location is turned off for Run, so there is nothing to record. '
          'You can change it in Settings.',
    RecorderProblem.reducedAccuracy =>
      'Run only has approximate location, so nothing can be measured. '
          'Turn on Precise Location for Run in Settings.',
    // Not "recording has paused": `_onSourceError` sets a problem and never
    // touches the status, so the run is still recording and the clock is still
    // running — and Pause means something specific two controls below this.
    RecorderProblem.locationFailed =>
      'Your location stopped arriving, so nothing is being added to this run. '
          'It usually clears on its own outdoors.',
  };

  /// Where the device's own location switch lives, in that platform's words.
  static String get _locationServicesPath => Platform.isAndroid
      ? 'Settings → Location'
      : 'Settings → Privacy & Security → Location Services';

  /// **The two refusals are not the same refusal.**
  ///
  /// `RecorderProblem` draws the distinction on purpose — one "can be asked for
  /// again", the other says "re-asking does nothing, Settings only" — and this
  /// widget used to collapse it, sending both to `openAppSettings`. That is the
  /// wrong remedy for the re-askable one and much the worse path: leave the
  /// app, find Run in a list, find Location, change it, come back, start the
  /// run again. Against one tap that re-shows the prompt they just dismissed.
  ///
  /// So: ask again where asking works, Settings where it does not.
  bool get _offersAskAgain => problem == RecorderProblem.permissionDenied;

  /// Only where Settings can actually change the outcome. A denied read is a
  /// designed-for outcome, not an error state — and Settings cannot reach the
  /// device-wide Location Services switch at all, which is why that state gets
  /// a written path instead of a button. Precise Location joins the same two
  /// for the same reason: there is no in-app prompt for it on either
  /// platform, only the Settings toggle.
  bool get _offersSettings =>
      problem == RecorderProblem.permissionDeniedForever ||
      problem == RecorderProblem.reducedAccuracy;

  /// Whether there is anything here to press.
  static bool hasRemedy(RecorderProblem problem) => switch (problem) {
    RecorderProblem.permissionDenied ||
    RecorderProblem.permissionDeniedForever ||
    RecorderProblem.reducedAccuracy => true,
    RecorderProblem.locationServicesOff ||
    RecorderProblem.locationFailed => false,
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Semantics(
        liveRegion: true,
        child: Text(
          _message,
          style: AppType.text(17, weight: FontWeight.w500, line: 24),
        ),
      ),
      if (_offersAskAgain) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        PillButton(
          // Not "Allow": the system prompt it raises is where that is said.
          label: 'Continue',
          size: PillButtonSize.compact,
          onPressed: onAskAgain,
        ),
      ],
      if (_offersSettings) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        PillButton(
          label: 'Open Settings',
          size: PillButtonSize.compact,
          onPressed: Geolocator.openAppSettings,
        ),
      ],
    ],
  );
}
