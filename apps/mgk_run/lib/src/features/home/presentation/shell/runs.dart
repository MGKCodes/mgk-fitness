part of '../home_shell.dart';

/// Recording a run, opening one, and adding or correcting one. Used by Home
/// and Profile both.
mixin _ShellRuns on _ShellBase, _ShellAccess, _ShellCoach, _ShellWords {
  /// Starts a run from Home. Recording is an action here, not a tab.
  /// Starts a run, with or without today's session attached.
  ///
  /// **The two are different runs and this is the seam.** A session start hands
  /// the recorder the prescription, so the in-run screen counts down what is
  /// left of it and the band judges the pace it asked for. A free start hands
  /// it nothing — deliberately, because a runner who chose not to do today's
  /// session should not spend the next half hour being measured against it, and
  /// a countdown to a distance nobody agreed to is worse than no countdown.
  void _startRun(BuildContext context, {bool withSession = true}) {
    final factory = widget.recorderFactory;
    if (factory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recording is unavailable here.')),
      );
      return;
    }
    // Read before the recorder exists, and kept for after it is gone: this is
    // how the finished run is found again. A run that ends from here on is the
    // run this screen recorded, and nothing else is — see
    // [RunDetailSource.runFinishedSince] for why it is not simply "the newest
    // run in the log".
    final openedAt = DateTime.now();
    final PlannedSession? session = withSession
        ? _thisWeek?.runOn(DateTime.now().weekday)
        : null;
    final profile = _planProfile;
    // **Race day starts on Race** (ADR-0049). The plan already knows the
    // distance, and a runner at the start line of the thing sixteen weeks were
    // aimed at should not have to find a chip to say so. Every other day opens
    // on an ordinary run, and the runner chooses.
    final RaceOutlook? outlook = _todayView?.race;
    final double? raceToday = outlook != null && outlook.daysAway == 0
        ? outlook.distanceMeters
        : null;
    // What the start screen last said; read when the count-in ends and again
    // when the run is finished.
    double? race = raceToday;
    // Asked here, while the runner is looking at the screen, rather than when
    // recording starts and the phone is on its way into a pocket.
    final LiveRunReadout? readout = widget.liveReadout;
    if (readout != null) unawaited(readout.prepare());
    // The same moment, for the same reason. The Health sheet shows only for
    // what has never been asked.
    final WorkoutWarmUp? warmUp = widget.workoutWarmUp;
    final Future<void>? healthAsked = warmUp?.ask();
    Navigator.of(context)
        .push<bool>(
          MaterialPageRoute<bool>(
            // **The clock no longer starts on the tap that opens the screen.**
            // It used to, so the first seconds of every run were spent putting
            // a phone away and were recorded as running — at whatever pace a
            // pocket happens to be. The count-in screen comes first now, and
            // `RecordingScreen` is pushed by it, replacing it so Back from a
            // run does not land on a Start button for the run still going.
            builder: (routeContext) => RunStartScreen(
              unit: _unit,
              plannedSession: session,
              // The same paces the in-run band is judged against, so the
              // target on this screen is the one the run will be held to.
              paces: profile == null ? null : pacesFor(profile),
              locate: widget.startLocator,
              spokenCues: _spokenCues,
              onSpokenCues: _onSpokenCues,
              initialRaceMeters: raceToday,
              // Only where a race can be written down afterwards: a build with
              // no editor would show a race it then forgets.
              onRaceChanged: widget.runEditor == null
                  ? null
                  : (meters) => race = meters,
              // The sheet covers the screen, so the count waits for it.
              countInAfter: healthAsked,
              onCountIn: warmUp == null
                  ? null
                  : () => unawaited(warmUp.prepare()),
              onCancel: () => Navigator.of(routeContext).pop(false),
              // **Pushed and forwarded, not replaced.** `pushReplacement`
              // completes the *replaced* route's future the moment it happens,
              // so the `.then` below fired with null at the end of the
              // count-in and the summary screen never opened at all. The run's
              // own result is carried back out through this route instead.
              onStart: () async {
                final bool? finished = await Navigator.of(routeContext)
                    .push<bool>(
                      MaterialPageRoute<bool>(
                        // The recorder is built here rather than above, so it
                        // starts when the count-in ends rather than when the
                        // screen opened.
                        builder: (recordContext) => _recordingScreen(
                          recordContext,
                          // A race replaces the session rather than sitting
                          // beside it: there is no band to hold in a race.
                          race == null ? session : null,
                          // The same recorder, also telling the lock screen
                          // how the run is going.
                          readout == null
                              ? factory()
                              : LiveReadoutRecorder(
                                  factory(),
                                  readout,
                                  unit: _unit,
                                ),
                          raceMeters: race,
                        ),
                      ),
                    );
                if (!routeContext.mounted) return;
                Navigator.of(routeContext).pop(finished ?? false);
              },
            ),
          ),
        )
        // A finished run changes the log, the note and possibly today's status.
        // Refreshed first either way, so the summary opens over a Home that
        // already knows about the run behind it.
        .then((finished) async {
          await _refreshHome();
          if (finished == true && mounted) {
            await _showFinishedRun(openedAt, raceMeters: race, ranFor: session);
          }
        });
  }

  /// The in-run screen itself, built once the count-in has finished.
  ///
  /// A method rather than an inline builder because it is now constructed from
  /// a *different* route than the one Home pushed — the count-in screen
  /// replaces itself with this — and the arguments it needs are the same ones
  /// they always were.
  Widget _recordingScreen(
    BuildContext routeContext,
    PlannedSession? session,
    RunRecorder recorder, {
    double? raceMeters,
  }) {
    final profile = _planProfile;
    return RecordingScreen(
      recorder: recorder,
      unit: _unit,
      // Today's prescribed run, so the in-run screen can show how far through
      // the coach's session they are. Null on a rest day, an unplanned day, or
      // with no plan at all — and then the block is simply absent rather than
      // an empty one.
      plannedSession: session,
      raceMeters: raceMeters,
      speaker: widget.speaker,
      spokenCues: _spokenCues,
      onSpokenCues: _keepSpokenCues,
      // The coach's numbers, so the screen can say whether the runner is inside
      // the band today's session asked for. Derived in Dart from the profile's
      // time trial and null without one, which the screen renders as no verdict
      // rather than a guessed one.
      paces: profile == null ? null : pacesFor(profile),
      // **Finished and discarded are not the same exit.** They both used to pop
      // with nothing, so the shell could not tell an hour of running from a
      // mistap on the close button — which is part of why finishing led
      // nowhere. The result says which happened.
      onFinish: () => Navigator.of(routeContext).pop(true),
      onCancel: () => Navigator.of(routeContext).pop(false),
    );
  }

  /// The run just recorded, on the screen built to receive it.
  ///
  /// **This is the whole of what Phase 1 was about.** `onFinish` popped, so an
  /// hour of effort ended with the display going away and the runner back on
  /// Home with nothing to look at — the first field test's own words for it
  /// were that the run "was recorded, displayed, and then disappeared".
  ///
  /// Read back out of the database rather than handed along in memory, which is
  /// deliberate and is the cheap end-to-end check ADR-0023 says the log stopped
  /// being: if the write path is broken, the completion screen is the first
  /// thing to say so, in front of the person who just ran.
  ///
  /// Silent when there is nothing to show. A recorder that never started —
  /// permission refused, location off — finishes without a run, and there is no
  /// summary to open for a run that did not happen.
  ///
  /// [ranFor] is the session it was started as, or null for a free run.
  Future<void> _showFinishedRun(
    DateTime openedAt, {
    double? raceMeters,
    PlannedSession? ranFor,
  }) async {
    final reads = _runDetails;
    RunSummary? run;
    if (reads != null) {
      try {
        run = await reads.runFinishedSince(openedAt);
      } catch (_) {
        run = null; // Handled below, along with "there was no run".
      }
    }
    // No detail source — a build with no editor, which is the preview and most
    // widget tests. The log has just been reloaded, so fall back to it, still
    // asking the same question: a run that started before this screen opened is
    // not the run that was recorded on it.
    run ??= _allRuns.where((r) => !r.startedAt.isBefore(openedAt)).firstOrNull;
    if (run == null || !mounted) return;
    run = raceMeters == null
        ? await _markPlanRace(run)
        : await _markRace(run, raceMeters);
    if (!mounted) return;
    await _openSummary(run, justFinished: true, ranFor: ranFor);
  }

  /// The run just finished, marked as the race the runner chose on the start
  /// screen (ADR-0049).
  ///
  /// The runner said so before they set off, so there is nothing to infer and
  /// no half-distance floor to apply: a race abandoned at 8 km is still the
  /// race they started, and the race screen says what the phone recorded.
  /// Marking it as not a race is one tap on that screen if it was a mistake.
  /// No official time, which comes out later. Any failure leaves the run as
  /// it was.
  Future<RunSummary> _markRace(RunSummary run, double meters) async {
    final editor = widget.runEditor;
    final id = run.id;
    if (editor == null || id == null || run.race != null) return run;
    final race = RunRace(distanceMeters: meters);
    try {
      await editor.markRace(id, race);
    } catch (_) {
      return run;
    }
    unawaited(_refreshHome());
    return run.withRace(race);
  }

  /// The run just finished, marked as the race when it is the race the plan
  /// was aimed at (ADR-0049).
  ///
  /// **Marked, not closed.** The distance is the plan's goal and there is no
  /// official time yet: that comes out hours later, and the runner adds it on
  /// the race screen or answers Home's card, either of which closes the plan.
  /// Arriving at the finish to a screen that already knows it was the race is
  /// the whole point; filing a result nobody has confirmed is not.
  ///
  /// Any failure leaves the run as it was. It is still a run, and the
  /// runner can mark it themselves from the same screen.
  Future<RunSummary> _markPlanRace(RunSummary run) async {
    final editor = widget.runEditor;
    final id = run.id;
    if (editor == null || id == null || run.race != null) return run;
    final plan = await _loadedPlan();
    if (plan == null || !isPlanRaceRun(plan, run, _allRuns)) return run;
    final race = RunRace(distanceMeters: plan.profile.goalDistanceMeters!);
    try {
      await editor.markRace(id, race);
    } catch (_) {
      return run;
    }
    unawaited(_refreshHome());
    return run.withRace(race);
  }

  /// Writes a run's race from its summary screen, and closes the plan when it
  /// was the plan's race.
  ///
  /// **Saving the sheet on the plan's race is the runner answering Home's
  /// card**, from the screen they are already on. ADR-0027 closes a plan when
  /// the runner says how the race went, and the sheet is exactly that: a time
  /// they confirmed (official, or the phone's left as it was). Asking again
  /// the next morning would be the app not listening.
  ///
  /// Clearing a race never reopens a plan. A plan closed in error is a
  /// conversation, not a toggle, and the closure was the runner's own answer.
  Future<RaceSaveOutcome?> _saveRace(
    RunSummary run,
    RunRace? race, {
    RunReview? review,
  }) async {
    final editor = widget.runEditor;
    final id = run.id;
    if (editor == null || id == null) return null;
    try {
      await editor.markRace(id, race);
    } catch (_) {
      return null;
    }
    var outcome = RaceSaveOutcome.saved;
    if (race != null) {
      final plan = await _loadedPlan();
      if (plan != null && isPlanRaceRun(plan, run, _allRuns)) {
        try {
          await _plans.finish(
            plan,
            closure: PlanClosure.raced,
            raceTime: race.timeFor(run.duration),
          );
          outcome = RaceSaveOutcome.savedAndPlanFinished;
        } on PlanStoreException {
          // The race is saved; the plan stays open and Home keeps asking.
        }
      }
    }
    await _refreshHome();
    // A different run to the coach, which may be asked about it once more.
    if (review != null) {
      unawaited(
        _askForReview(
          review,
          run.withRace(race),
          session: null,
          justFinished: false,
        ),
      );
    }
    return outcome;
  }

  /// The plan aimed at [run]'s day, for the race screen's training section.
  /// History is local and cheap; a store that cannot answer leaves the
  /// section out rather than the screen.
  Future<LabelledPlan?> _planBehind(RunSummary run) async =>
      planBehindRace(await _plans.history(), run);

  /// The run set for the day of [run], in the plan that is loaded. Null where
  /// that day is outside it, where the week was never written down, and where
  /// its sessions are no longer the ones it had ([keepsWhatWasSet]): the same
  /// three refusals the look back on last week makes.
  ///
  /// A run from an older plan has none. Its weeks are not read here, and a run
  /// that reads "Outdoor run" is true.
  Future<PlannedSession?> _sessionBehind(RunSummary run) async {
    final DateTime day = run.startedAt;
    try {
      final plan = await _loadedPlan();
      if (plan == null ||
          !plan.hasStartedBy(day) ||
          plan.hasEndedBy(day) ||
          !keepsWhatWasSet(plan, day, DateTime.now())) {
        return null;
      }
      return (await _plans.storedWeek(
        plan,
        plan.weekOn(day),
      ))?.runOn(day.weekday);
    } on PlanStoreException {
      return null;
    }
  }

  /// Opens one run's summary. Shared by Home's recent list and the Profile
  /// tab's log: both hand the whole log along, because the summary's note has
  /// to compare the run against everything to call it a record.
  void _openRun(RunSummary run) => unawaited(_openSummary(run));

  /// The summary screen, for a run from the log or a run just finished.
  ///
  /// One method for both, because it is one screen: the difference is
  /// [RunSummaryScreen.justFinished] and what there is to do afterwards.
  Future<void> _openSummary(
    RunSummary run, {
    bool justFinished = false,
    bool planFinished = false,
    PlannedSession? ranFor,
  }) async {
    // The trace, when it is not already loaded. A run opened from the log has
    // only ever been a summary — `fetchRuns` reads the columns and leaves the
    // thousands of trace rows alone, which is right for a list — so the map on
    // the screen below had nothing to draw. Loaded on the way in rather than
    // inside the screen, so the route is there in the first frame instead of
    // appearing under the reader a moment later.
    final loaded = run.hasRoute ? run : await _withTrace(run);
    // The trace read comes from the row, and the row may hold a race the
    // caller marked a moment ago; what the caller handed in wins.
    final full = run.race == null ? loaded : loaded.withRace(run.race);
    final racePlan = await _planBehind(full);
    final feel = await _feelOf(full);
    // What was asked for on the day, so the page can name the session and the
    // note can say whether this was it. This week's is loaded; an older run's
    // week is read.
    final PlannedSession? asked = justFinished
        ? _thisWeek?.runOn(full.startedAt.weekday)
        : await _sessionBehind(full);
    if (!mounted) return;
    final review = _reviewOf(full);
    // Beside the screen: what the app says by itself is there from the first
    // frame, and this takes its place if it comes.
    if (review != null) {
      unawaited(
        _askForReview(
          review,
          full,
          session: ranFor,
          justFinished: justFinished,
        ),
      );
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (routeContext) => RunSummaryScreen(
          summary: full,
          unit: _unit,
          history: _allRuns,
          justFinished: justFinished,
          racePlan: racePlan,
          planFinished: planFinished,
          feel: feel,
          review: review,
          // Only for a row: seeded data and a run in progress have nowhere to
          // write a race to, the rule [onEdit] below already follows.
          onSaveRace: widget.runEditor == null || full.id == null
              ? null
              : (race) => _saveRace(full, race, review: review),
          plannedSession: asked,
          // Somewhere for it to go, which is the rule this button already had:
          // a summary opened from the log is dismissed with back, and its Done
          // was a dead control.
          onDone: justFinished ? () => Navigator.of(routeContext).pop() : null,
          // No id means nothing to edit: a summary built from a recording in
          // progress or from seeded demo data is not a row yet.
          onEdit: widget.runEditor == null || full.id == null
              ? null
              : () => _editRun(
                  full,
                  summary: routeContext,
                  feel: feel,
                  review: review,
                ),
          coachIsOff: _coachIsOff,
          onAskCoach: _chat == null
              ? null
              : () => _askAboutRun(full, justFinished: justFinished),
        ),
      ),
    );
  }

  /// How [run] felt, and the way to say so, or null for a run with no row.
  ///
  /// **The effort the run form saves, saved the way the form saves it**: the
  /// run is read back as it stands, given the answer, and corrected.
  ///
  /// A run the form would refuse, such as one of a few metres, is not asked
  /// about: every answer would come back as a failure.
  Future<RunFeelAnswer?> _feelOf(RunSummary run) async {
    final editor = widget.runEditor;
    final id = run.id;
    if (editor == null || id == null) return null;
    try {
      final stored = await editor.draftOf(id);
      if (stored == null) return null;
      return RunFeelAnswer(
        effort: stored.rpe,
        save: !stored.isValid(DateTime.now())
            ? null
            : (effort) async {
                final now = await editor.draftOf(id);
                if (now == null) return false;
                await editor.edit(id, now.withEffort(effort));
                return true;
              },
      );
    } catch (_) {
      return null; // A summary without it, not a summary that will not open.
    }
  }

  /// One run in full, or the summary unchanged when the trace cannot be had.
  ///
  /// Failure here costs a map and nothing else: every figure on the screen came
  /// from the row that is already loaded, so a summary without its route is a
  /// poorer screen rather than a broken one — the same call the log makes when
  /// it cannot read (`_refreshHome`), for the same reason.
  Future<RunSummary> _withTrace(RunSummary run) async {
    final reads = _runDetails;
    final id = run.id;
    if (reads == null || id == null) return run;
    try {
      return await reads.runDetail(id) ?? run;
    } catch (_) {
      return run;
    }
  }

  /// Reading one run in full, when the injected editor can also do it.
  ///
  /// Found by cast, the same way the coach's seams are: `RunEditor` implements
  /// it and the preview's stand-ins do not, so a build without a database gets
  /// null and the screens fall back to what they were handed rather than to an
  /// error.
  RunDetailSource? get _runDetails {
    final editor = widget.runEditor;
    return editor is RunDetailSource ? editor as RunDetailSource : null;
  }

  /// Takes the run on screen to the coach.
  ///
  /// The sentence carries the run's own numbers and, for a run out of the log,
  /// **the day it happened on**. The coach is never told a run's id and reads
  /// one endless transcript, which is how it once answered a question about a
  /// week-old 10 km by placing it yesterday. Naming the date in the question is
  /// the cheap half of that fix, and it costs nothing while the other half —
  /// conversations with ends, Phase 4 of the 1.0.0 plan — is unbuilt.
  ///
  /// **Written, not sent.** The coach's line on a finished run reads like a
  /// remark, and pressing a remark should not spend a request. The same as its
  /// line on Today and on Plan.
  void _askAboutRun(RunSummary run, {required bool justFinished}) {
    final distance = Distance.meters(run.distanceMeters).format(_unit);
    final time = run.duration.hoursMinutesSeconds;
    _putToCoach(
      justFinished
          ? 'I have just finished a run: $distance in $time. '
                'What do you make of it?'
          : 'About my run on '
                '${shortRunDate(run.startedAt, today: DateTime.now())}, '
                '$distance in $time. What do you make of it?',
    );
  }

  /// A run the runner did somewhere this app was not: a treadmill session, a
  /// race, anything the phone did not see.
  ///
  /// [treadmill] opens the form already saying so, which is Home's way in. The
  /// log's own "Add a run" leaves it on Outdoor, where most added runs are.
  Future<void> _addRun({bool treadmill = false}) async {
    final editor = widget.runEditor;
    if (editor == null) return;
    final saved = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => RunFormScreen(
          editor: editor,
          unit: _unit,
          initial: treadmill ? const RunDraft(type: kTypeTreadmill) : null,
        ),
      ),
    );
    // Only reload on a real save. Backing out of the form should not cost a
    // round trip through the database and a rebuild of every tab.
    if (saved != null) await _refreshHome();
  }

  /// [summary] is the run's own screen, when the edit was opened from it. A
  /// run that has just been deleted must not be left on screen behind the
  /// form, so that screen closes with it.
  ///
  /// [feel] is how that screen has the run, which the form may have changed.
  Future<void> _editRun(
    RunSummary run, {
    BuildContext? summary,
    RunFeelAnswer? feel,
    RunReview? review,
  }) async {
    final editor = widget.runEditor;
    final id = run.id;
    if (editor == null || id == null) return;
    final draft = await editor.draftOf(id);
    if (!mounted || draft == null) return;
    final saved = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => RunFormScreen(
          editor: editor,
          runId: id,
          initial: draft,
          unit: _unit,
        ),
      ),
    );
    if (saved == null) return;
    if (saved == RunFormScreen.deleted && summary != null && summary.mounted) {
      Navigator.of(summary).pop();
    }
    if (saved != RunFormScreen.deleted && feel != null) {
      feel.reload((await editor.draftOf(id))?.rpe);
    }
    await _refreshHome();
    // What was written about the run as it was goes from its screen. The run as
    // it is now is asked about when it is next opened, on a page that shows it.
    final now = _allRuns.where((r) => r.id == id).firstOrNull;
    if (now != null) review?.isNowAbout(reviewedRun(now));
  }
}
