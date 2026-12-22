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
  /// all three tabs, so changing it in Settings re-renders the whole app rather
  /// than only the screen that was open.
  UnitSystem _unit = UnitSystem.metric;

  /// What Home shows. Held on the shell because Home draws on both the plan and
  /// the run log, which no single tab owns.
  TodayView? _todayView;

  /// This week's sessions, for Home's ribbon. Loaded here rather than derived
  /// in the widget so the ribbon and today's card can never disagree.
  TrainingWeek? _thisWeek;

  CoachNote? _note;

  /// Whether the runner has opened the coach since the note last changed. The
  /// dot is the only thing the mark can say, so it should only say it once.
  bool _coachSeen = false;

  /// Whether this observation has been *announced*. Separate from [_coachSeen]
  /// on purpose: the line plays once per observation, and the dot stays until
  /// the runner actually opens the conversation. Playing it again because they
  /// switched tabs is how a nice touch becomes the thing everyone disables.
  bool _noteDelivered = false;

  /// The open conversation, held at the shell rather than on a tab.
  ///
  /// It used to belong to the Plan tab, which was fine while the way in was a
  /// dock bolted to that tab. The mark floats over all three now, so the
  /// conversation cannot be the property of one of them — and the transcript
  /// was never the screen's anyway.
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

  /// Reloads everything Home displays. The body is Home's ([_ShellToday]);
  /// it is declared here because nearly every part of the shell ends in it.
  Future<void> _refreshHome();
}
