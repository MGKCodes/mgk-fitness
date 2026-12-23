import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart'
    show Geolocator, LocationAccuracy, LocationPermission, LocationSettings;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/prescribed_distance.dart';
import '../../coaching/domain/race_day.dart' show aboutRaceTime;
import '../../coaching/domain/session_effort.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../coaching/presentation/session_steps_table.dart';
import '../domain/best_effort.dart' show kRecordDistancesMeters;
import '../../health/domain/run_workout.dart' show kHealthAskLimit;
import '../domain/route_metrics.dart';
import '../domain/run_point.dart';
import '../../../core/config/app_config.dart';
import 'route_map.dart';

/// What the start screen has been told about where the runner is.
///
/// Three answers, because they are three different things to say to somebody
/// about to run: here you are, still looking, and not allowed to look.
@immutable
class StartFix {
  /// A position, with how good it is.
  const StartFix.at(RunPoint this.point) : allowed = true;

  /// Allowed to look, and nothing back yet.
  const StartFix.searching() : point = null, allowed = true;

  /// The app may not read location. Pressing Start is what asks.
  const StartFix.notAllowed() : point = null, allowed = false;

  final RunPoint? point;
  final bool allowed;
}

/// Asks the phone where it is, once. The start screen calls this every few
/// seconds while it is open.
typedef StartLocator = Future<StartFix> Function();

/// How often the start screen asks again.
const Duration kStartLocateEvery = Duration(seconds: 3);

/// The phone's own answer.
///
/// **One fix at a time, never the stream.** `geolocator` keeps a single
/// position stream for the whole app and hands the same one to every caller,
/// with the first caller's settings. The recorder opens that stream with
/// settings of its own (background updates, the Android notification), so a
/// stream opened here and still alive when the run begins would be the stream
/// the run is recorded on, without them. A one-shot fix is a separate call and
/// cannot get in the way.
///
/// **Never a prompt.** A runner who has not allowed location is asked when
/// they press Start, where the recorder has always asked. This only reads
/// what has been allowed already.
Future<StartFix> locateForStart() async {
  final LocationPermission permission = await Geolocator.checkPermission();
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    return const StartFix.notAllowed();
  }
  try {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return StartFix.at(
      RunPoint(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        timestamp: position.timestamp,
      ),
    );
  } on TimeoutException {
    return const StartFix.searching();
  }
}

/// How long the count-in runs for.
///
/// Three seconds, because it is doing two jobs and both want the same number:
/// long enough to get a phone into a pocket or an armband, and short enough
/// that somebody standing at a junction does not resent it. A longer count
/// starts measuring the wait rather than covering it.
const Duration kCountInDuration = Duration(seconds: 3);

/// The screen between deciding to run and running.
///
/// **Tapping *Record a run* used to start the clock.** The recorder began on
/// the same tap that opened the screen, so the first seconds of every run were
/// spent putting the phone away — recorded as running, at whatever pace a
/// pocket happens to be. The build 12 field test asked for this directly:
/// "open the run screen first, require an explicit separate start button, with
/// a countdown before recording actually begins".
///
/// It is also the honest place for the other thing that test asked for. The map
/// here **is** pannable, and the in-run map still is not, which is a
/// distinction rather than an inconsistency:
/// [RecordingScreen]'s own doc records why it takes no gestures — a pannable
/// map under a draggable sheet is a gesture-arena fight, and an earlier layout
/// lost it so completely that taps on the map did nothing at all. There is no
/// sheet here. Nothing is being dragged over this map, so nothing is competing
/// for the gesture, and a runner who wants to look at where they are about to
/// go can. Panning mid-run is still the wrong behaviour and still refused.
class RunStartScreen extends StatefulWidget {
  const RunStartScreen({
    super.key,
    required this.onStart,
    this.onCancel,
    this.plannedSession,
    this.paces,
    this.unit = UnitSystem.metric,
    this.focus,
    this.locate,
    this.countIn = kCountInDuration,
    this.initialRaceMeters,
    this.onRaceChanged,
    this.onCountIn,
    this.countInAfter,
    this.waitAtMost = kHealthAskLimit,
    this.spokenCues = false,
    this.onSpokenCues,
  });

  /// Called once the count-in has finished and recording should begin.
  final VoidCallback onStart;

  /// Backing out before anything has been recorded.
  final VoidCallback? onCancel;

  /// What the plan prescribed today, when it prescribed anything. Shown so the
  /// runner is reminded what they came out for before they set off, rather than
  /// discovering it on the in-run panel at 400 metres.
  final PlannedSession? plannedSession;

  /// The coach's paces, for the band today's session asks for and how long it
  /// should take. Null without a time trial, and the panel then says how the
  /// session should feel and leaves the numbers out.
  final TrainingPaces? paces;

  final UnitSystem unit;

  /// Where to look while there is no route yet.
  ///
  /// **An injection seam, not the only source.** This was declared and passed
  /// by nobody — `HomeShell` builds this screen without it — so `RouteMap` took
  /// the null, hit its "nothing to show and nowhere to look" branch, and drew
  /// the word *Finding you* on a plain ground forever. The map on this screen
  /// never appeared at all, and the first one a runner saw was the in-run map
  /// after pressing Start. Reported as C13 on the build 13 sheet, and the fifth
  /// defect in this release of the same shape: an argument nobody passed.
  ///
  /// Left null by the app and filled by [_RunStartScreenState._loadFocus] and
  /// then by [locate]. Supplied by tests and the preview harness, neither of
  /// which has a location plugin.
  final LatLng? focus;

  /// Where the runner is now, asked every [kStartLocateEvery] while the screen
  /// is open. Null uses the phone's own answer, [locateForStart].
  final StartLocator? locate;

  /// Overridable so a widget test does not have to wait three real seconds.
  final Duration countIn;

  /// The race to start on, already chosen: the plan's distance on its race
  /// day. Null opens on an ordinary run.
  final double? initialRaceMeters;

  /// Told the race distance whenever the runner changes it, and null when they
  /// go back to an ordinary run (ADR-0049). Null hides the choice altogether:
  /// the caller has nowhere to record a race to.
  ///
  /// A callback rather than an argument to [onStart], so every existing
  /// caller of [onStart] keeps its shape and the shell reads the choice at the
  /// moment the count-in ends.
  final ValueChanged<double?>? onRaceChanged;

  /// Called as the count-in begins, which can still be abandoned. The seconds
  /// it gives a heart rate sensor to connect.
  final VoidCallback? onCountIn;

  /// A question the runner may still be answering, over this screen: the count
  /// does not begin until it has. Null, or one already answered, and Start
  /// counts at once.
  final Future<void>? countInAfter;

  /// How long after the screen opens [countInAfter] can hold the count back.
  final Duration waitAtMost;

  /// Whether the run about to start will be spoken to.
  final bool spokenCues;

  /// Turns that on and off, as the row in Settings does. Null hides it.
  final ValueChanged<bool>? onSpokenCues;

  @override
  State<RunStartScreen> createState() => _RunStartScreenState();
}

class _RunStartScreenState extends State<RunStartScreen> {
  /// Seconds left, or null while the runner has not started the count-in.
  int? _remaining;
  Timer? _ticker;

  /// The last fix the phone already had, so the map can draw before this screen
  /// has one of its own. Null until it answers, and on a phone that has none.
  LatLng? _focus;

  /// The newest answer to "where am I", or null before the first one.
  StartFix? _fix;
  Timer? _again;
  bool _asking = false;

  /// [RunStartScreen.countInAfter] has not come back, and its limit.
  late bool _holding = widget.countInAfter != null;
  Timer? _holdLimit;

  /// Start was pressed while holding.
  bool _startPressed = false;

  /// False once asking has thrown: a build with no location plugin (a widget
  /// test, the web preview) is not going to grow one in three seconds.
  bool _canAsk = true;

  /// Whether the map keeps to the runner. A pan parks it; the control that
  /// appears then puts it back.
  bool _following = true;

  /// The race being started, in metres, or null for an ordinary run.
  late double? _race = widget.onRaceChanged == null
      ? null
      : widget.initialRaceMeters;

  late bool _spoken = widget.spokenCues;

  void _toggleSpoken() {
    setState(() => _spoken = !_spoken);
    widget.onSpokenCues?.call(_spoken);
  }

  void _chooseRace(double? meters) {
    if (meters == _race) return;
    setState(() => _race = meters);
    widget.onRaceChanged?.call(meters);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadFocus());
    unawaited(_locate());
    if (widget.countInAfter case final Future<void> question) {
      _holdLimit = Timer(widget.waitAtMost, _release);
      question.then((_) => _release(), onError: (Object _) => _release());
    }
  }

  /// Lifted from [RecordingScreen], which does exactly this for the same
  /// reason: a cached fix costs nothing, arrives immediately, and is the
  /// difference between a map and a word.
  Future<void> _loadFocus() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null || !mounted || _focus != null) return;
      setState(() => _focus = LatLng(last.latitude, last.longitude));
    } catch (_) {
      // No cached fix, or no permission to read one. The acquiring state is
      // then the truthful answer rather than a failure.
    }
  }

  /// Asks where the runner is, and arranges to ask again.
  ///
  /// **This is what puts the runner on the map.** The screen used to read the
  /// phone's last known position once and never look again: a street map of
  /// wherever the phone last was, with nothing on it to say where the runner
  /// is. It also means the GPS has been running for as long as the screen has
  /// been open, so the run starts with a fix rather than hunting for one.
  ///
  /// Not during the count-in, and not after: from there the recorder owns the
  /// phone's location.
  Future<void> _locate() async {
    if (_asking || !mounted || _remaining != null || !_canAsk) return;
    _asking = true;
    StartFix? fix;
    try {
      fix = await (widget.locate ?? locateForStart)();
    } catch (_) {
      _canAsk = false;
    }
    _asking = false;
    if (!mounted) return;
    if (fix != null) {
      final RunPoint? at = fix.point;
      setState(() {
        _fix = fix;
        if (at != null) _focus = LatLng(at.latitude, at.longitude);
      });
    }
    if (_canAsk && _remaining == null) {
      _again = Timer(kStartLocateEvery, () => unawaited(_locate()));
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _again?.cancel();
    _holdLimit?.cancel();
    super.dispose();
  }

  /// The question is answered or has given up. Counts, if Start is waiting.
  void _release() {
    _holdLimit?.cancel();
    if (!mounted || !_holding) return;
    _holding = false;
    if (!_startPressed) return;
    setState(() => _startPressed = false);
    _begin();
  }

  void _begin() {
    if (_remaining != null) return;
    if (_holding) {
      setState(() => _startPressed = true);
      return;
    }
    _again?.cancel();
    final int seconds = widget.countIn.inSeconds;
    // A zero-length count-in is a legitimate configuration (a test, or a
    // preference nobody has yet asked for) and must not leave the screen
    // showing a number that never counts down.
    if (seconds <= 0) {
      widget.onStart();
      return;
    }
    widget.onCountIn?.call();
    setState(() => _remaining = seconds);
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) return;
      final int next = (_remaining ?? 1) - 1;
      if (next > 0) {
        setState(() => _remaining = next);
        return;
      }
      t.cancel();
      widget.onStart();
    });
  }

  /// Cancelling the count-in, which must be possible: three seconds is long
  /// enough to change your mind, and a count nobody can stop is a countdown to
  /// something being done *to* them.
  void _abandon() {
    _ticker?.cancel();
    setState(() => _remaining = null);
    unawaited(_locate());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.groundLive,
    body: Stack(
      fit: StackFit.expand,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, box) => box.maxWidth > box.maxHeight * 1.2
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: _map(sideways: true)),
                    Expanded(child: _panel(double.infinity, sideways: true)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: _map()),
                    // Never so tall that there is no map to see yourself on.
                    _panel(
                      box.maxHeight -
                          MediaQuery.paddingOf(context).top -
                          _leastMap,
                    ),
                  ],
                ),
        ),
        // Dimmed under the count, so the figure is legible over the streets,
        // and the panel is out of reach.
        if (_remaining case final int left)
          _CountIn(left: left, onStop: _abandon),
      ],
    ),
  );

  /// The least map left above the panel, however much the panel has to say.
  static const double _leastMap = 132;

  /// The streets, with the runner on them. It ends where the panel starts, so
  /// the runner's dot is in the middle of what can be seen.
  Widget _map({bool sideways = false}) {
    // The injected one wins, so a test or the harness can pin where to look.
    final LatLng? focus = widget.focus ?? _focus;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RouteMap(
          points: const <RunPoint>[],
          focus: focus,
          // The whole reason this screen is a good home for the request.
          interactive: true,
          showPosition: true,
          follow: _following,
          onUserPan: () {
            if (_following) setState(() => _following = false);
          },
          followZoom: 16,
          // It cannot look for anybody until it is allowed to.
          emptyLabel: (_fix?.allowed ?? true) ? 'Finding you' : null,
          tileUrlTemplate: AppConfig.current.mapTileUrlTemplate,
          attribution: AppConfig.current.mapAttribution,
          // Clear of where the map fades into the panel.
          creditInsets: const EdgeInsets.only(right: 6, bottom: 34),
        ),
        Positioned(
          top: sideways ? 0 : null,
          left: sideways ? null : 0,
          right: 0,
          bottom: 0,
          width: sideways ? _fade : null,
          height: sideways ? null : _fade,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: sideways ? Alignment.centerLeft : Alignment.topCenter,
                  end: sideways
                      ? Alignment.centerRight
                      : Alignment.bottomCenter,
                  colors: <Color>[
                    AppColors.groundLive.withValues(alpha: 0),
                    AppColors.groundLive,
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          right: !sideways,
          minimum: const EdgeInsets.only(top: AppSpacing.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _OnMap(
                  child: IconButton(
                    icon: const Icon(Icons.close, size: 22),
                    color: AppColors.textPrimary,
                    onPressed: _remaining == null ? widget.onCancel : null,
                    tooltip: 'Not now',
                  ),
                ),
                const Spacer(),
                // Only while the map is parked, as on the in-run map: a
                // recentre control on a map that is already centred is
                // furniture.
                if (!_following && focus != null)
                  _OnMap(
                    child: IconButton(
                      icon: const Icon(Icons.my_location, size: 20),
                      color: AppColors.textPrimary,
                      onPressed: () => setState(() => _following = true),
                      tooltip: 'Recentre',
                    ),
                  ),
                if (widget.onSpokenCues != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  _VoicePill(on: _spoken, onPressed: _toggleSpoken),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const double _fade = 34;

  Widget _panel(double most, {bool sideways = false}) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: most),
    child: _StartPanel(
      session: widget.plannedSession,
      race: _race,
      onRace: widget.onRaceChanged == null ? null : _chooseRace,
      paces: widget.paces,
      unit: widget.unit,
      fix: _fix,
      sideways: sideways,
      onStart: _begin,
      starting: _startPressed,
    ),
  );
}

/// The count before the run, over everything else.
class _CountIn extends StatelessWidget {
  const _CountIn({required this.left, required this.onStop});

  final int left;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => ColoredBox(
    // Solid. A thin numeral over a ghost of the page is hard to read.
    color: AppColors.groundLive,
    child: SafeArea(
      minimum: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.xl,
        AppSpacing.screen,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Center(
              child: Semantics(
                liveRegion: true,
                label: 'Starting in $left',
                excludeSemantics: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$left',
                    textScaler: TextScaler.noScaling,
                    style: NumeralScale.live.style.copyWith(letterSpacing: 0),
                  ),
                ),
              ),
            ),
          ),
          PillButton(
            label: 'Stop',
            icon: Icons.stop,
            size: PillButtonSize.live,
            kind: PillButtonKind.quiet,
            onPressed: onStop,
          ),
        ],
      ),
    ),
  );
}

/// A control over the map: a dark disc under it, so it reads on any street.
class _OnMap extends StatelessWidget {
  const _OnMap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.groundLive.withValues(alpha: 0.72),
      shape: BoxShape.circle,
    ),
    child: child,
  );
}

/// Turns spoken cues on and off, and says which they are.
class _VoicePill extends StatelessWidget {
  const _VoicePill({required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    toggled: on,
    label: 'Spoken cues',
    onTap: onPressed,
    excludeSemantics: true,
    child: PressScale(
      onTap: onPressed,
      focusRadius: AppRadius.pillAll,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.groundLive.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              on ? Icons.volume_up : Icons.volume_off,
              size: 20,
              color: AppColors.textPrimary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              on ? 'Cues on' : 'Cues off',
              style: AppType.text(15, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Everything the runner is told before they press Start.
///
/// The name of the session was read on Today one tap ago. What a runner needs
/// standing at the kerb is what the name does not say: how fast, for about how
/// long, how it should feel, and whether the phone knows where they are.
///
/// Only the words scroll. Start is always on screen.
class _StartPanel extends StatelessWidget {
  const _StartPanel({
    required this.session,
    required this.paces,
    required this.unit,
    required this.fix,
    required this.sideways,
    required this.onStart,
    this.starting = false,
    this.race,
    this.onRace,
  });

  final PlannedSession? session;

  /// The race chosen, or null for an ordinary run.
  final double? race;

  /// Changes it. Null hides the choice.
  final ValueChanged<double?>? onRace;
  final TrainingPaces? paces;
  final UnitSystem unit;
  final StartFix? fix;

  /// Beside the map and not under it.
  final bool sideways;
  final VoidCallback onStart;

  /// Start has been pressed and the count has not begun.
  final bool starting;

  /// Race starts here when nothing has chosen a distance yet: the one most
  /// people race with a phone.
  static const double _firstRace = 21097.5;

  @override
  Widget build(BuildContext context) {
    final PlannedSession? run = session;
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final double right = AppSpacing.screen + (sideways ? safe.right : 0);

    return Column(
      mainAxisSize: sideways ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          fit: sideways ? FlexFit.tight : FlexFit.loose,
          // On a short phone the steps go under the button, and nothing else
          // says that there are more of them.
          child: ScrollEdgeFade(
            color: AppColors.groundLive,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                sideways ? AppSpacing.xl + safe.top : AppSpacing.md,
                right,
                AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _GpsLine(fix: fix),
                  if (onRace != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    ChoicePills(
                      labels: const <String>['Run', 'Race'],
                      selectedIndex: race == null ? 0 : 1,
                      onSelected: (int i) =>
                          onRace!(i == 0 ? null : race ?? _firstRace),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  if (race != null)
                    ..._racing(race!)
                  else if (run == null)
                    ..._freeRun()
                  else
                    ..._prescribed(run),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.md,
            right,
            safe.bottom + 6 > AppSpacing.xl ? safe.bottom + 6 : AppSpacing.xl,
          ),
          child: PillButton(
            label: race == null ? 'Start' : 'Start the race',
            size: PillButtonSize.live,
            busy: starting,
            onPressed: onStart,
          ),
        ),
      ],
    );
  }

  static final TextStyle _over = AppType.text(17, weight: FontWeight.w600);

  /// A race: which distance, and what the run will do differently.
  ///
  /// **It says the phone reads long before the race, not during it.** A course
  /// is measured along the shortest line and the runner weaves round people, so
  /// the countdown reaches zero a few hundred metres before the finish. Told
  /// here, that is expected. Found out at 21.1, the app looks broken.
  List<Widget> _racing(double meters) => <Widget>[
    // Two to a row: "Half marathon" does not fit in a quarter of a phone.
    for (int i = 0; i < kRecordDistancesMeters.length; i += 2) ...<Widget>[
      if (i > 0) const SizedBox(height: AppSpacing.sm),
      () {
        final List<double> pair = kRecordDistancesMeters
            .skip(i)
            .take(2)
            .toList();
        final int chosen = pair.indexOf(meters);
        return ChoicePills(
          labels: <String>[for (final d in pair) raceName(d) ?? ''],
          selectedIndex: chosen < 0 ? null : chosen,
          onSelected: (int n) => onRace?.call(pair[n]),
        );
      }(),
    ],
    const SizedBox(height: AppSpacing.lg),
    Text(
      'The run counts down to the finish and says what you are on for. Your '
      'phone reads a little long in a race, so the line usually comes just '
      'after zero.',
      style: AppType.body,
    ),
  ];

  List<Widget> _freeRun() => <Widget>[
    Text('Free run', style: _over),
    const SizedBox(height: AppSpacing.xs),
    Text('Run as you like', style: AppType.title),
    const SizedBox(height: AppSpacing.sm),
    Text(
      'Nothing counts down and nothing is judged. The route, the splits and '
      'the pace are recorded.',
      style: AppType.body,
    ),
  ];

  /// The session as Today says it, one tap later: its name, what to do in large
  /// figures, and its steps.
  List<Widget> _prescribed(PlannedSession run) {
    final SessionEffort effort = effortFor(run.kind);
    final TrainingPaces? zones = paces;
    final PaceBand? band = zones == null ? null : bandFor(run.kind, zones);
    final RepeatStep? reps = repeatIn(run);
    final String distance = formatPrescribed(run.distanceMeters, unit);
    final Duration? about = _about(run, band);

    return <Widget>[
      Text(
        // A runner's own name for the session ("parkrun") is kept as they wrote
        // it.
        reps == null ? sessionName(run) : '${sessionName(run)}, $distance',
        style: _over,
      ),
      if (reps != null)
        ThinNumeral(repeatLabel(reps, unit))
      else if (run.distanceMeters > 0)
        ThinNumeral(distance),
      const SizedBox(height: AppSpacing.sm),
      if (run.steps.isNotEmpty)
        SessionStepsTable(session: run, unit: unit)
      else if (band != null)
        // Stored before sessions had steps.
        RuledTable(
          rows: <RuledRow>[
            RuledRow(
              height: 40,
              semanticsLabel:
                  'Pace, ${formatPaceRange(band, unit)} a '
                  '${unit.isMetric ? 'kilometre' : 'mile'}',
              cells: <RuledCell>[
                RuledCell(
                  Text('Pace ${unit.paceSuffix}', style: AppType.text(16)),
                ),
                RuledCell.fit(
                  Text(
                    formatPaceRange(band, unit),
                    style: AppType.text(
                      17,
                      weight: FontWeight.w300,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      const SizedBox(height: AppSpacing.md),
      Text(
        <String>[
          if (about != null) 'About ${aboutRaceTime(about)}.',
          'Effort ${effort.rpe}.',
        ].join(' '),
        style: AppType.text(15, weight: FontWeight.w600, line: 22),
      ),
      Text(
        // How to tell, from the inside, that it is being run right. The one
        // line a pace cannot replace on a hill.
        effort.feel,
        style: AppType.body,
      ),
    ];
  }

  /// How long the session should take, or null without paces to work it out
  /// from. From its steps where it has them: a session of reps is mostly not
  /// run at the pace of its reps.
  static Duration? _about(PlannedSession run, PaceBand? band) {
    if (band == null || run.distanceMeters <= 0) return null;
    double seconds = 0;
    void add(SingleStep step, int times) => seconds +=
        times *
        (step.duration?.inSeconds ??
            step.distanceMeters! /
                1000 *
                (step.pace ?? band).middle.secondsPerKilometer);
    for (final SessionStep step in run.steps) {
      switch (step) {
        case SingleStep():
          add(step, 1);
        case RepeatStep():
          add(step.work, step.count);
          add(step.recovery, step.count);
      }
    }
    if (run.steps.isEmpty) {
      seconds = run.distanceMeters / 1000 * band.middle.secondsPerKilometer;
    }
    return Duration(seconds: seconds.round());
  }
}

/// Whether the phone knows where the runner is, in one line.
///
/// Green only when a run started now would be measured properly: the same
/// accuracy the recorder counts distance at. A fix worse than that is said to
/// be weak rather than passed off as ready, and one the recorder would throw
/// away is still "finding".
class _GpsLine extends StatelessWidget {
  const _GpsLine({required this.fix});

  final StartFix? fix;

  @override
  Widget build(BuildContext context) {
    final StartFix? now = fix;
    final RunPoint? at = now?.point;
    final double? accuracy = at?.accuracyMeters;

    final String label;
    final Color dot;
    String? detail;
    if (now != null && !now.allowed) {
      label = 'Location is not on for Run';
      detail = 'Start asks for it';
      dot = AppColors.textLabel;
    } else if (accuracy == null || accuracy > kMaxRecordableAccuracyMeters) {
      label = 'Finding GPS';
      dot = AppColors.textLabel;
    } else if (accuracy > kMaxHorizontalAccuracyMeters) {
      label = 'GPS is weak';
      detail = 'within ${accuracy.round()} m';
      dot = AppColors.textPrimary;
    } else {
      label = 'GPS ready';
      detail = 'within ${accuracy.round()} m';
      dot = AppColors.success;
    }

    return MergeSemantics(
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.md,
              children: <Widget>[
                Text(label, style: AppType.text(15, weight: FontWeight.w600)),
                if (detail != null)
                  Text(
                    detail,
                    style: AppType.text(
                      15,
                      color: AppColors.textLabel,
                      tabular: true,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
