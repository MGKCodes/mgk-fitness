part of '../home_shell.dart';

/// What every part of the shell reads: the open tab, the plan, the log and the
/// unit, held once.
///
/// The shell's state is one object drawn on by all three tabs, so it is split
/// into mixins over this class rather than into objects that would each need a
/// copy. A field lives here when more than one part uses it, and in its own
/// part otherwise.
abstract class _ShellBase extends State<HomeShell> {
  late int _index = widget.initialTab;

  /// What the coach calls this runner, live.
  ///
  /// Held in state rather than read straight off [HomeShell.runnerName]
  /// because Settings can now change it, and for a runner with no account
  /// that change fires no auth event — there is no session to emit one. The
  /// gate above would go on passing the name it read at launch, and the coach
  /// would keep using the one they had just corrected.
  late String? _runnerName = widget.runnerName ?? widget.auth.currentName;

  /// Built once and held here, not in the tab, so switching tabs or rebuilding
  /// the shell never drops an in-flight write or re-creates the store.
  late final PlanRepository _plans = PlanRepository(
    store: widget.planStore ?? InMemoryPlanStore(),
    backup: widget.planBackup,
    // The same client the conversation uses. Null in a test or a persona, which
    // is the deterministic plan — correct, and not what the runner is paying
    // for (ADR-0003).
    generator: widget.planClient == null
        ? null
        : PlanService(client: widget.planClient!),
    // The shell's clock, so the day Today is drawn for is the day the coach's
    // lines are written for. They were two clocks, and a test that pinned one
    // to a Wednesday passed only on the weekdays its plan had a run.
    now: widget.now,
  );

  /// The coach's memory, built once here for the same reason [_plans] is: a
  /// repository re-created on rebuild would drop an in-flight append.
  late final CoachMemoryRepository _memory = CoachMemoryRepository(
    store: widget.memoryStore ?? InMemoryCoachMemoryStore(),
    mirror: widget.memoryMirror,
  );

  late final UnitSettings _unitSettings =
      widget.unitSettings ?? InMemoryUnitSettings();

  /// The unit every screen below displays in. Held here, at the one point above
  /// every tab, so changing it in Settings re-renders the whole app rather
  /// than only the screen that was open.
  UnitSystem _unit = UnitSystem.metric;

  /// What Home shows. Held on the shell because Home draws on both the plan and
  /// the run log, which no single tab owns.
  TodayView? _todayView;

  /// This week's sessions, for Home's ribbon. Loaded here rather than derived
  /// in the widget so the ribbon and today's card can never disagree.
  TrainingWeek? _thisWeek;

  CoachNote? _note;

  /// Whether the runner has opened the coach since the note last changed, which
  /// is what the Coach tab's icon goes by.
  bool _coachSeen = false;

  /// The open conversation, held at the shell rather than on a tab.
  ///
  /// Every tab can hand it a question, so it is not the property of one of
  /// them, and the transcript was never the screen's anyway.
  ChatController? _chat;

  /// The whole log, not just the three Home shows. A run's note compares it
  /// against everything the runner has done, so a cached handful would call
  /// things records that are not.
  List<RunSummary> _allRuns = const <RunSummary>[];

  /// The profile behind the current plan, for the goal the Profile tab shows.
  /// Held here rather than read in the tab so the goal, the log and Home's
  /// today card are all describing the same load of the store.
  RunnerProfile? _planProfile;

  /// The plans behind the current one, oldest first and labelled. Held here for
  /// the same reason as [_planProfile]: one load of the store, so the Profile
  /// tab and the coach's brief cannot disagree about what the runner has done.
  List<LabelledPlan> _pastPlans = const <LabelledPlan>[];

  /// The stored plan, or null when there is not one. Read rather than cached:
  /// the shell does not draw the plan, so holding a copy would only give it
  /// something to go stale.
  Future<StoredPlan?> _loadedPlan() async {
    try {
      return await _plans.load();
    } on PlanStoreException {
      return null;
    }
  }

  /// Metric until the stored choice arrives. [UnitSettings.load] is contractually
  /// non-throwing and prefers its local cache, so this is a fast no-op on every
  /// launch after the first.
  Future<void> _loadUnit() async {
    final unit = await _unitSettings.load();
    if (!mounted || unit == _unit) return;
    setState(() => _unit = unit);
  }

  late final VoiceSetting _voiceSetting =
      widget.voiceSetting ?? InMemoryVoiceSetting();

  /// Whether the next run is spoken to. Changed on the start screen, during
  /// a run and in Settings, which are the same switch.
  bool _spokenCues = false;

  Future<void> _loadSpokenCues() async {
    if (widget.speaker == null) return;
    final bool on = await _voiceSetting.read();
    if (mounted) _spokenCues = on;
  }

  /// Null where the phone has no voice to turn on.
  ValueChanged<bool>? get _onSpokenCues =>
      widget.speaker == null ? null : _setSpokenCues;

  /// Turning it on says so, in the voice and at the volume a run will have.
  void _setSpokenCues(bool on) {
    _keepSpokenCues(on);
    _sample?.close();
    _sample = on ? (CueVoice(widget.speaker!)..say(CueWords.on)) : null;
  }

  CueVoice? _sample;

  /// The same switch turned during a run, whose own voice answers.
  void _keepSpokenCues(bool on) {
    _spokenCues = on;
    unawaited(_voiceSetting.write(on));
  }

  /// Reloads everything Home displays. The body is Home's ([_ShellToday]);
  /// it is declared here because nearly every part of the shell ends in it.
  Future<void> _refreshHome();

  /// Opens one of [HomeTabs], and does what arriving at it and leaving the one
  /// before it call for. Everything but the tour goes through here: the tour
  /// only shows a tab, and must not start anything in it.
  void _selectTab(int tab);

  /// The missed session Today is asking about, or null.
  MissedPrompt? get _missed;

  /// Reads, and where it is owed asks for, what the coach writes on the
  /// screens. See [_ShellWords], which has these three.
  void _wordsDue();

  ScreenWords? get _shownCheckIn;
  VoidCallback? get _onCheckInAdjust;

  /// Whether there is a week under way that the coach could change.
  ///
  /// Only with a plan under way and a coach to bend it. Not before the plan
  /// starts, because "this week" is not a plan week yet. Not on race day or
  /// after it: the week the runner would be adjusting is the one they have
  /// already run.
  bool get _weekCanBend {
    final view = _todayView;
    if (widget.planClient == null || view == null) return false;
    if (view.startsOn != null) return false;
    final phase = view.race?.phase;
    return phase != RacePhase.today && phase != RacePhase.awaiting;
  }
}
