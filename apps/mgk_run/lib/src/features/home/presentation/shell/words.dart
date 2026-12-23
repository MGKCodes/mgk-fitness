part of '../home_shell.dart';

/// What the coach writes on Run's own screens: the review of a finished run, a
/// line on Today, a line on Plan and the check-in when a week ends.
///
/// [ScreenWordsKeeper] holds the rules. This knows what is on each screen, and
/// when it is worth asking: Today's line with Today open, Plan's with Plan
/// open, the check-in with the Coach tab open. Everything here happens beside
/// the screens and never in front of them, and every way it can fail leaves the
/// app's own words where they were.
mixin _ShellWords on _ShellBase, _ShellAccess, _ShellCoach {
  /// Null in a build with nobody to ask or nowhere to keep it, which shows what
  /// the app says by itself.
  late final ScreenWordsKeeper? _words = switch ((
    widget.screenWords,
    widget.screenWordsStore,
  )) {
    (final ScreenWordsClient client, final ScreenWordsStore store) =>
      ScreenWordsKeeper(
        client: client,
        store: store,
        consent: _aiConsent,
        account: () => widget.auth.currentUserId,
        mayAsk: _mayWriteWords,
        now: widget.now,
      ),
    _ => null,
  };

  /// The day these were worked out for. A line belongs to its day, so an app
  /// left open overnight reads everything again.
  DateTime? _wordsDay;

  ({DateTime day, String about, String line})? _todayWords;
  ({DateTime day, String about, String line})? _planWords;
  ({DateTime monday, String about, ScreenWords words})? _checkIn;

  /// Goes up when the runner changes, so that what was being read for the last
  /// one is not shown to this one.
  int _wordsVisit = 0;

  Future<bool> _mayWriteWords() async =>
      mounted &&
      _chat != null &&
      widget.auth.isSignedIn &&
      _access.isSubscribed &&
      await _mayUseLocalData();

  /// Shows what is kept, and asks for what the open tab still wants. Called
  /// after every refresh of Home, and when a tab is opened.
  @override
  void _wordsDue() {
    final words = _words;
    if (words == null || !mounted) return;
    _wordsDay = widget.now();
    unawaited(_readWords(words));
  }

  Future<void> _readWords(ScreenWordsKeeper words) async {
    // One read of them says which tab was open when this began.
    final tab = _index;
    final since = await words.openSince();
    if (!mounted) return;
    await _readTodayLine(words, ask: since != null && tab == HomeTabs.today);
    if (!mounted) return;
    await _readPlanLine(words, ask: since != null && tab == HomeTabs.plan);
    if (!mounted) return;
    await _readCheckIn(words, since: tab == HomeTabs.coach ? since : null);
  }

  @override
  void _accessChanged() {
    super._accessChanged();
    _wordsDue();
  }

  /// Somebody else, or nobody: nothing kept for the last runner stays.
  void _wordsAccountChanged() {
    final words = _words;
    if (words == null) return;
    _wordsVisit++;
    setState(() {
      _todayWords = null;
      _planWords = null;
      _checkIn = null;
    });
    unawaited(words.forgetOthers());
  }

  /// A new day since the words were read, which a phone brought back from the
  /// night before has.
  bool get _wordsAreOld {
    final day = _wordsDay;
    return day != null && daysBetweenDates(day, widget.now()) != 0;
  }

  // ---- Today -----------------------------------------------------------------

  /// What today's line is about, or null on a day it has no place: no plan, a
  /// plan not begun, race day, a missed session asking its own question, or a
  /// day already run.
  String? get _todayAbout {
    final view = _todayView;
    final week = _thisWeek;
    if (view == null || week == null || view.startsOn != null) return null;
    if (_missed != null || view.status.isSkipped) return null;
    final phase = view.race?.phase;
    if (phase != null && phase != RacePhase.approaching) return null;
    if (runsOn(widget.now(), _allRuns).isNotEmpty) return null;
    return todayAskedFor(view.session, strength: _strengthToday);
  }

  bool get _strengthToday {
    final weekday = widget.now().weekday;
    return _thisWeek?.support.any((s) => s.weekday == weekday) ?? false;
  }

  /// The coach's line for Today, once there is one for this day and this
  /// session.
  String? get _todayLine {
    final kept = _todayWords;
    return kept != null &&
            daysBetweenDates(kept.day, widget.now()) == 0 &&
            kept.about == _todayAbout
        ? kept.line
        : null;
  }

  Future<void> _readTodayLine(
    ScreenWordsKeeper words, {
    required bool ask,
  }) async {
    final about = _todayAbout;
    if (about == null || _todayLine != null) return;
    final visit = _wordsVisit;
    final now = widget.now();
    final session = _todayView?.session;
    final strength = _strengthToday;
    final runs = _allRuns;
    final unit = _unit;
    final subject = isoDate(now);
    var found = await words.kept(
      ScreenSurface.todayLine,
      subject: subject,
      about: about,
    );
    if (found == null && ask) {
      final efforts = await _effortsOf(
        runs.where((r) => daysBetweenDates(r.startedAt, now) <= 4),
      );
      found = await words.wordsFor(
        todayLineRequest(
          session: session,
          strength: strength,
          runs: runs,
          today: now,
          efforts: efforts,
          unit: unit,
        ),
        subject: subject,
        about: about,
      );
    }
    if (found == null || !mounted || visit != _wordsVisit) return;
    setState(() => _todayWords = (day: now, about: about, line: found!.text));
  }

  // ---- Plan ------------------------------------------------------------------

  String? get _planLine {
    final kept = _planWords;
    return kept != null && daysBetweenDates(kept.day, widget.now()) == 0
        ? kept.line
        : null;
  }

  Future<void> _readPlanLine(
    ScreenWordsKeeper words, {
    required bool ask,
  }) async {
    final visit = _wordsVisit;
    final now = widget.now();
    final week = _thisWeek;
    final runs = _allRuns;
    final plan = await _loadedPlan();
    if (!mounted || visit != _wordsVisit) return;

    ScreenRequest? about;
    ScreenRequest? request;
    // Only where the screen has a line to put it in place of.
    if (plan != null &&
        week != null &&
        planCoachLine(plan, week: week, today: now, runs: runs) != null) {
      ScreenRequest? of(UnitSystem unit) => planLineRequest(
        plan: plan,
        week: week,
        runs: runs,
        today: now,
        unit: unit,
      );
      about = of(UnitSystem.metric);
      request = of(_unit);
    }
    final text = about?.fields['week'];
    // The week has moved on under it: a run added, or the week adjusted.
    if (_planWords != null && _planWords!.about != text) {
      setState(() => _planWords = null);
    }
    if (text == null || request == null || _planLine != null) return;

    final subject = isoDate(now);
    var found = await words.kept(
      ScreenSurface.planLine,
      subject: subject,
      about: text,
    );
    if (found == null && ask) {
      found = await words.wordsFor(request, subject: subject, about: text);
    }
    if (found == null || !mounted || visit != _wordsVisit) return;
    setState(() => _planWords = (day: now, about: text, line: found!.text));
  }

  // ---- The check-in ----------------------------------------------------------

  /// The check-in on the week that ended on Sunday, shown until the next one
  /// does.
  @override
  ScreenWords? get _shownCheckIn {
    final kept = _checkIn;
    return kept != null &&
            daysBetweenDates(kept.monday, mondayOf(widget.now())) == 0
        ? kept.words
        : null;
  }

  Future<void> _readCheckIn(
    ScreenWordsKeeper words, {
    required DateTime? since,
  }) async {
    final visit = _wordsVisit;
    final now = widget.now();
    final monday = mondayOf(now);
    final last = addDays(monday, -7);
    final runs = _allRuns;
    final unit = _unit;
    final plan = await _loadedPlan();
    if (plan == null ||
        !plan.hasStartedBy(last) ||
        plan.hasEndedBy(last) ||
        !keepsWhatWasSet(plan, last, now)) {
      return;
    }
    final TrainingWeek? week;
    final TrainingWeek? next;
    try {
      // Never built for this: a week nobody wrote down is not one to look back
      // on.
      week = await _plans.storedWeek(plan, plan.weekOn(last));
      next = plan.hasEndedBy(now)
          ? null
          : await _plans.storedWeek(plan, plan.weekOn(now));
    } on PlanStoreException {
      return;
    }
    if (week == null || !mounted || visit != _wordsVisit) return;

    // Without the efforts: giving one is not a reason to ask again.
    final about = checkInRequest(
      plan: plan,
      monday: last,
      week: week,
      next: null,
      runs: runs,
      today: now,
    ).fields['week']!;
    final subject = '${plan.id} ${isoDate(last)}';
    var found = await words.kept(
      ScreenSurface.checkIn,
      subject: subject,
      about: about,
    );
    // A week that was over before the coach could write here is let lie.
    if (found == null && since != null && !since.isAfter(monday)) {
      final efforts = await _effortsOf(
        runs.where((r) {
          final day = daysBetweenDates(last, r.startedAt);
          return day >= 0 && day < 7;
        }),
      );
      found = await words.wordsFor(
        checkInRequest(
          plan: plan,
          monday: last,
          week: week,
          next: next,
          runs: runs,
          today: now,
          efforts: efforts,
          unit: unit,
        ),
        subject: subject,
        about: about,
      );
    }
    if (!mounted || visit != _wordsVisit) return;
    setState(
      () => _checkIn = found == null
          ? null
          : (monday: monday, about: about, words: found),
    );
  }

  /// Opens the way to change this week from the check-in: the sheet a week's
  /// own page opens, **with nothing written in it**. What the coach wrote is
  /// never turned into a request; the runner says what they want.
  Future<void> _adjustFromCheckIn() async {
    final client = widget.planClient;
    if (client == null || !await _ensureCoachAccess()) return;
    final plan = await _loadedPlan();
    final now = widget.now();
    if (plan == null || !plan.hasStartedBy(now) || plan.hasEndedBy(now)) return;
    final slot = plan.weekOn(now);
    final TrainingWeek week;
    try {
      week = await _plans.weekFor(plan, slot);
    } on PlanStoreException {
      _say(kWeekUnopenedMessage);
      return;
    }
    if (!mounted) return;
    final revised = await WeekAdjustSheet.show(
      context,
      adaptation: AdaptationService(client: client),
      week: week,
      slot: slot,
      profile: plan.profile,
      unit: _unit,
    );
    if (revised == null || !mounted) return;
    try {
      await _plans.saveRevisedWeek(plan, revised);
    } catch (_) {
      _say("Couldn't save that change. The week is unchanged.");
      return;
    }
    _say('Week updated.');
    await _refreshHome();
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Only with a week to change and somebody to change it.
  @override
  VoidCallback? get _onCheckInAdjust {
    final offered = _shownCheckIn?.offerChange ?? false;
    return offered && _weekCanBend
        ? () => unawaited(_adjustFromCheckIn())
        : null;
  }

  // ---- A run -----------------------------------------------------------------

  /// What the coach has written about [run] already, ready for the first frame
  /// of its screen. Null where nothing could ever be written.
  Future<RunReview?> _reviewOf(RunSummary run) async {
    final words = _words;
    final id = run.id;
    if (words == null || id == null) return null;
    final about = reviewedRun(run);
    return RunReview(
      about,
      await words.kept(ScreenSurface.runReview, subject: id, about: about),
    );
  }

  /// Asks for the review of [run], and puts it on its screen when it comes.
  ///
  /// [session] is the one it was run for. [justFinished] is a run recorded on
  /// this phone seconds ago; any other is asked about only if it was before and
  /// is owed an answer ([ScreenWordsKeeper.wordsFor]).
  Future<void> _askForReview(
    RunReview review,
    RunSummary run, {
    required PlannedSession? session,
    required bool justFinished,
  }) async {
    final words = _words;
    final id = run.id;
    if (words == null || id == null) return;
    final visit = _wordsVisit;
    final about = reviewedRun(run);
    review.isNowAbout(about);
    if (review.words != null || await words.openSince() == null) return;

    var splits = run.splits;
    if (splits.isEmpty) {
      try {
        if (widget.runEditor case final RunDetailSource details) {
          splits = await details.splitsOf(id);
        }
      } catch (_) {
        // Asked with less.
      }
    }
    final efforts = await _effortsOf(<RunSummary>[run]);
    if (!mounted || visit != _wordsVisit) return;
    final found = await words.wordsFor(
      runReviewRequest(
        run,
        history: _allRuns,
        splits: splits,
        effort: efforts[id],
        session: session ?? _sessionAnswered(run),
        unit: _unit,
      ),
      subject: id,
      about: about,
      onlyIfOwed: !justFinished,
    );
    if (visit == _wordsVisit) review.show(about, found);
  }

  /// The session [run] was the distance of, on a day of this week. Null for a
  /// run that answered none: the coach is then told of no session, and says
  /// nothing about a plan.
  PlannedSession? _sessionAnswered(RunSummary run) {
    if (daysBetweenDates(mondayOf(widget.now()), run.startedAt) < 0) {
      return null;
    }
    final session = _thisWeek?.runOn(run.startedAt.weekday);
    return session != null && fulfils(session, run.distanceMeters, unit: _unit)
        ? session
        : null;
  }

  /// Out of 10, by run id. One that will not load is left out.
  Future<Map<String, int>> _effortsOf(Iterable<RunSummary> runs) async {
    final editor = widget.runEditor;
    final efforts = <String, int>{};
    if (editor == null) return efforts;
    for (final run in runs) {
      final id = run.id;
      if (id == null) continue;
      try {
        if ((await editor.draftOf(id))?.rpe case final int effort) {
          efforts[id] = effort;
        }
      } catch (_) {
        // Said without it.
      }
    }
    return efforts;
  }
}
