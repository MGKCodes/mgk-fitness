part of '../home_shell.dart';

/// The Today tab: what it shows, how that is loaded, and closing a race.
mixin _ShellToday
    on
        _ShellBase,
        _ShellAccess,
        _ShellCoach,
        _ShellBackup,
        _ShellWords,
        _ShellRuns {
  /// The session the most recent run answered, or null.
  ///
  /// **Matched by the day the run happened on, and only inside the week the
  /// plan currently holds.** A run from three weeks ago is not read against
  /// this Tuesday just because it was also a Tuesday — that would compare an
  /// effort to a session it was never set, and quietly, which is worse than
  /// showing nothing. The shell holds this week and not the whole block, so
  /// the honest range is exactly one week and anything older matches nothing.
  ///
  /// Null on all of: no plan, no runs, a rest day, and a run older than the
  /// current week. Every one of those means the same thing to the card — there
  /// is no comparison to draw — so they are one answer rather than four.
  PlannedAgainst? get _againstLastRun {
    final run = _allRuns.firstOrNull;
    final week = _thisWeek;
    if (run == null || week == null) return null;
    final now = widget.now();
    if (run.startedAt.isBefore(mondayOf(now))) return null;
    final session = week.runOn(run.startedAt.weekday);
    if (session == null) return null;
    final profile = _planProfile;
    // Derived in Dart from the profile's time trial, and null without one —
    // `pacesFor` answers null for a profile that has never done one, and a
    // pace row is dropped rather than guessed at.
    final paces = profile == null ? null : pacesFor(profile);
    return PlannedAgainst(
      session: session,
      targetPace: paces == null ? null : paceFor(session.kind, paces),
    );
  }

  /// What became of each prescribed day this week, derived from the run log.
  /// Held here for the same reason [_thisWeek] is: the ribbon and today's card
  /// must be describing one load of the store.
  Map<int, DayOutcome> _outcomes = const <int, DayOutcome>{};

  /// How far was run on each weekday of the calendar week, off the log.
  Map<int, double> _ranMeters = const <int, double>{};

  /// What Home should raise about days that went by without a run, if anything.
  @override
  MissedPrompt? _missed;

  /// The long view: weekly distance, and whether they have been turning up.
  /// Folded here with everything else Home draws, so the charts and the day
  /// above them are always one reading of the log.
  List<WeekVolume> _volumes = const <WeekVolume>[];
  List<List<RunDay>> _consistency = const <List<RunDay>>[];
  WeekStanding? _standing;

  /// The end of a block: what they ran, and the plan closing behind it.
  ///
  /// **The order matters and it is the runner's order, not the database's.**
  /// They are asked what happened, the answer is written, and only then are
  /// they shown the finish — so the screen that says the plan is over is
  /// standing on a plan that is already over on disk. Doing it the other way
  /// round would put a celebration in front of a write that might still fail.
  ///
  /// Backing out of the sheet changes nothing at all. The card keeps asking,
  /// which is the point of it asking for [kRaceGraceDays] rather than once.
  Future<void> _closeRace() async {
    final race = _todayView?.race;
    if (race == null) return;
    final plan = await _loadedPlan();
    if (plan == null || !mounted) return;

    // What the log says, so the sheet opens with the answer already in it
    // rather than with an empty form (ADR-0017 — completion is observed).
    final observed = raceResultFor(plan, _allRuns);
    final answer = await RaceResultSheet.show(
      context,
      race: race,
      observed: observed,
      unit: _unit,
    );
    if (answer == null || !mounted) return;

    try {
      await _plans.finish(plan, closure: answer.closure, raceTime: answer.time);
    } on PlanStoreException {
      // The plan could not be closed, so nothing is shown as though it had
      // been. The card is still there and still asking, which is a better
      // outcome than a finish screen over a plan that is still active.
      return;
    }

    // Rebuilt from the answer rather than from the log, so the screen shows the
    // figure the runner confirmed — including a chip time their phone
    // disagrees with, which is exactly the case the override exists for.
    final result = answer.closure == PlanClosure.raced
        ? raceResultFor(plan, _allRuns, entered: answer.time)
        : null;

    // **The race lands on the run as well** (ADR-0049), so the run in the log
    // is the race with its official time rather than an ordinary 42.6 km, and
    // the finish is the race's own screen: the time, how it was run and the
    // block behind it, in one place. Best effort, like the backup: the plan is
    // already closed, and a race that failed to mark is still a plan finished.
    final raced = answer.closure == PlanClosure.raced
        ? raceRunOn(_allRuns, plan.profile.eventDate!)
        : null;
    final editor = widget.runEditor;
    if (raced != null && raced.id != null && editor != null) {
      final time = answer.time;
      final race = RunRace(
        distanceMeters: plan.profile.goalDistanceMeters!,
        officialTime: time == null || time == raced.duration ? null : time,
        name: raced.race?.name,
      );
      try {
        await editor.markRace(raced.id!, race);
        await _refreshHome();
        if (!mounted) return;
        await _openSummary(raced.withRace(race), planFinished: true);
        return;
      } catch (_) {
        // Falls through to the plan's own finish screen, which needs no run.
      }
    }

    await _refreshHome();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (routeContext) => PlanFinishScreen(
          plan: plan,
          runs: _allRuns,
          result: result,
          unit: _unit,
          onAskCoach: _chat == null
              ? null
              : (opener) {
                  Navigator.of(routeContext).pop();
                  _askCoach(opener);
                },
          onDone: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
  }

  /// Reloads everything Home displays. Called on open, and whenever the plan
  /// changes underneath it, so the front page is never stale.
  @override
  Future<void> _refreshHome() async {
    // The log and the plan are independent sources, so a failure in one must
    // not cost the other. This read used to be bare, and a throwing history
    // source took the whole refresh with it from `initState` — Home kept its
    // empty state and never got as far as loading the plan, so a runner with a
    // block on disk was shown "No plan yet" because their *run log* was
    // offline. Home without its recent runs is still Home.
    List<RunSummary> runs;
    try {
      runs = await widget.historySource?.call() ?? const <RunSummary>[];
    } catch (_) {
      runs = const <RunSummary>[];
    }
    final sorted = <RunSummary>[...runs]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    TodayView? today;
    TrainingWeek? thisWeek;
    RunnerProfile? planProfile;
    var outcomes = const <int, DayOutcome>{};
    MissedPrompt? missed;
    WeekStanding? standing;
    // One reading of the clock for everything derived from it, the same reason
    // [PlanRepository.today] takes one: a countdown and a week number that
    // disagree about the day are worse than either being absent.
    final now = widget.now();
    try {
      var plan = await _plans.load();
      // **The runner who never races.** A block whose race is long past and
      // which nobody ever closed out is closed here, from the log, before
      // anything is derived from it — otherwise Home would spend the rest of
      // the year counting down to a marathon that happened in April. Done on
      // the refresh rather than inside [PlanRepository.load] because a read
      // that writes is a read nobody can reason about, and half a dozen other
      // callers of `load` have no business closing anything.
      if (plan != null && await _plans.closeIfOverdue(plan, sorted) != null) {
        plan = null;
      }
      if (plan != null) {
        planProfile = plan.profile;
        today = await _plans.today(plan, unit: _unit);
      }
      // **Before the plan's first Monday there is no plan week to count**
      // (ADR-0034). `today.slot` is week 1 on those days, so the week tile
      // counted "0 of 7" against sessions that start next Monday, the ribbon
      // lit next week's Wednesday as today, and a run recorded now was read
      // against a session set for a week later. Until it starts, the week is
      // answered off the log, the way it is for a runner with no plan.
      if (plan != null && today != null && today.startsOn == null) {
        thisWeek = await _plans.weekFor(plan, today.slot);
        // Computed here rather than in the widget, like every other line that
        // depends on the plan's shape (ADR-0011). Home takes two strings.
        // What actually became of the week, read off the run log rather than
        // off anything the runner asserted by tapping (ADR-0017).
        final weekStart = plan.dateFor(
          weekIndex: today.slot.index,
          weekday: 1,
          on: now,
        );
        outcomes = weekOutcomes(
          week: thisWeek,
          weekStart: weekStart,
          now: now,
          runs: sorted,
          since: today.slot.index == 1 ? now : plan.startDate,
        );
        // **Nothing is chased about during race week.** A taper is deliberately
        // small and deliberately easy to skip, and the morning after a marathon
        // is the single worst moment in the product to open with "3 sessions
        // missed this week — Tuesday, Thursday, Saturday". It is technically
        // true, it is about a week that ended at the finish line, and it sits
        // directly under a card asking how the race went (ADR-0027).
        //
        // Gated on the race being in view rather than on the phase being a
        // taper: `race` is null for a horizon, a rhythm and a log, and for
        // every ordinary day of a block, so this suppresses exactly the ten
        // days either side of a date and nothing else.
        missed = today.race != null
            ? null
            : missedPromptFor(
                week: thisWeek,
                weekStart: weekStart,
                now: now,
                runs: sorted,
                unit: _unit,
                // **A plan cannot be behind on days that predate it**, and in
                // its first week we cannot tell which those are: `startDate` is
                // the *Monday week 1 aligns to*, not the day the runner
                // committed, so a plan built on a Thursday claims Monday and
                // then reports three days it was never asked about. Nothing is
                // stored that would tell us which; until a creation timestamp
                // exists, week 1 raises nothing.
                //
                // Under-reporting on purpose. A genuine week-1 miss waits until
                // week 2 to be mentioned, which is a far smaller wrong than a
                // brand-new plan opening with a list of failures.
                since: today.slot.index == 1 ? now : plan.startDate,
              );
        standing = weekStanding(
          week: thisWeek,
          weekStart: weekStart,
          now: now,
          runs: sorted,
        );
      }
    } on PlanStoreException {
      today = null; // Home still stands without a plan.
      thisWeek = null;
      planProfile = null; // As does Profile — a goal is optional there.
      outcomes = const <int, DayOutcome>{};
      missed = null;
      standing = null;
    }

    // Off the log alone, so they survive a plan that cannot be read — a runner
    // whose plan row is corrupt has still been running, and the charts are the
    // part of Home that can still say so.
    //
    // **Except for a plan that does not build.** A rhythm holds the same week
    // forever by design, so its volume chart is seven identical bars — noise
    // with a title on it. Resolved here rather than in the widget, like every
    // other shape question (ADR-0011): Home draws the chart it is given and
    // asks nothing.
    final progresses = planProfile == null || shapeOf(planProfile).progresses;
    final volumes = progresses
        ? weeklyVolumes(runs: sorted, now: now)
        : const <WeekVolume>[];
    final consistency = consistencyGrid(runs: sorted, now: now);
    final monday = mondayOf(now);
    final ranMeters = <int, double>{};
    for (final run in sorted) {
      if (run.startedAt.isBefore(monday) || run.startedAt.isAfter(now)) {
        continue;
      }
      final day = run.startedAt.weekday;
      ranMeters[day] = (ranMeters[day] ?? 0) + run.distanceMeters;
    }
    // With no plan there is nothing prescribed to measure against, but the
    // distance is still true.
    standing ??= weekStanding(
      week: null,
      weekStart: mondayOf(now),
      now: now,
      runs: sorted,
    );
    // Read alongside the plan so the Profile tab and the coach's brief are
    // describing the same load. `history()` swallows a store failure itself, so
    // an unreadable old plan cannot take Home down with it.
    final history = await _plans.history();

    if (!mounted) return;
    setState(() {
      _allRuns = sorted;
      _note = CoachNote.forRuns(runs);
      _coachSeen = false;
      _todayView = today;
      _thisWeek = thisWeek;
      _planProfile = planProfile;
      _outcomes = outcomes;
      _ranMeters = ranMeters;
      _missed = missed;
      _volumes = volumes;
      _consistency = consistency;
      _standing = standing;
      // Only the ones behind them; the active plan is the Coach tab's subject.
      _pastPlans = history.where((p) => !p.record.isActive).toList();
    });

    // After the frame, never before it: the coming week's sessions are written
    // by the model while the runner reads this one. Deliberately not awaited by
    // anything on screen — if it fails, or they are offline, the week is simply
    // still unwritten and whoever needs it next builds it in Dart.
    unawaited(_fillNextWeek());
    // Here rather than in `_restoreThenLoad`, so it sees the log as it stands
    // *now*: the moment worth asking at is the one just after a run is saved,
    // which refreshes Home without going near the launch path.
    unawaited(_offerBackupIfEarned());
    _wordsDue();
  }

  /// Writes the coming week's sessions ahead of the runner reaching it.
  ///
  /// Runs on every load and costs nothing after the first: [PlanRepository
  /// .lookAhead] returns immediately once the week is on disk. That is what
  /// makes it safe to call from a refresh rather than from a scheduler.
  Future<void> _fillNextWeek() async {
    try {
      final plan = await _plans.load();
      if (plan == null) return;
      await _plans.lookAhead(plan);
    } on PlanStoreException {
      // Nothing to say: the runner did not ask for this and cannot see it.
    }
  }

  // No `_markToday` here any more. Completion is read off the run log, so the
  // shell has nothing to assert on the runner's behalf — `PlanRepository`
  // keeps `markToday`/`setStatusOn` for the explicit skip the coach records
  // for them, which is a thing the runner said rather than a button they
  // tapped (ADR-0017).

  // No `_currentWeekMeters` here any more. It read the week in progress off the
  // volume series for the in-run screen's THIS WEEK band; the band went, and a
  // getter computing an argument nothing takes is how a screen ends up with
  // dead parameters. Home's chart still folds the same series.

  /// Whole days to the race, for a plan aimed at one (ADR-0011: the shape is
  /// asked here, and the tab is handed a number).
  int? get _daysToRace {
    final profile = _planProfile;
    if (profile == null || shapeOf(profile) != PlanShape.block) return null;
    return daysBetweenDates(widget.now(), profile.eventDate!);
  }

  /// The Today tab, with everything it draws handed to it.
  Widget _buildHomeTab(BuildContext context, RunnerStats stats) {
    return HomeTab(
      // The shell's clock, as everything else Today is worked out from.
      now: widget.now(),
      access: _access,
      onRecord: () => _startRun(context, withSession: false),
      onStartSession: () => _startRun(context),
      onOpenPlan: () => _selectTab(HomeTabs.plan),
      // The same door the coach mark opens (ADR-0030), reached from
      // the other end. The locked last-run tile tells a free runner
      // to upgrade, and `onUpgrade` is what turns that sentence into
      // something tappable — null hides the offer, so until this was
      // passed the shipping app said "upgrade" and gave nobody a way
      // to. Only `last_run_test.dart` ever supplied one.
      onUpgrade: _showCoachGate,
      today: _todayView,
      thisWeek: _thisWeek,
      outcomes: _outcomes,
      ranMeters: _ranMeters,
      daysToRace: _daysToRace,
      volumes: _volumes,
      consistency: _consistency,
      standing: _standing,
      // The same fold Profile is given below, computed once here so
      // the two tabs cannot report different lifetime figures for the
      // same log.
      stats: stats,
      // Newest first — the shell sorts the log on load, so the head
      // of it is the last run. Home reads it to answer "have they run
      // today" and to fill the last-run tile.
      lastRun: _allRuns.firstOrNull,
      // What that run was measured against, when it answered a
      // session. Worked out here rather than on Home because it
      // needs the plan and the log together, and Home is handed one
      // of them.
      lastRunAgainst: _againstLastRun,
      hasRuns: _allRuns.isNotEmpty,
      missed: _missed,
      onOpenRun: _openRun,
      onAskCoach: _chat == null ? null : _askCoach,
      onPutToCoach: _chat == null ? null : _putToCoach,
      coachLine: _todayLine,
      coachIsOff: _coachIsOff,
      // Only with somewhere to write it.
      onAddTreadmillRun: widget.runEditor == null
          ? null
          : () => unawaited(_addRun(treadmill: true)),
      // Only when there is a race in view at all; the card decides
      // which of its states actually offers the door, since the run
      // up to a race has nothing to close out yet. Needs no coach
      // and no network behind it — a runner offline on the train
      // home from their marathon can still record what they ran,
      // because everything it writes is local (rule 1).
      onCloseRace: _todayView?.race == null ? null : _closeRace,
      unit: _unit,
    );
  }
}
