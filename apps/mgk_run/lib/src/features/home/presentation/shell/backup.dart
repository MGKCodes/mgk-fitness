part of '../home_shell.dart';

/// Moving training between this phone and the server: the restore, the
/// backfill, and asking before either.
mixin _ShellBackup on _ShellBase, _ShellAccess {
  /// What the backup last did, and whether it was asked for. Both local reads,
  /// both cheap, both refreshed whenever something might have changed them.
  BackupHealth _backupHealth = const BackupHealth();
  BackupConsent _backupConsent = BackupConsent.unknown;

  /// Backup is off here because another phone turned it off, and that has not
  /// been read yet (ADR-0054).
  bool _backupOffElsewhere = false;

  /// Runs the last backfill pushed. Zero is the ordinary state and says
  /// nothing; a positive number is the only line on the card that reports an
  /// event rather than a condition.
  int _justSent = 0;

  /// Reads the two local records Profile's backup line is built from.
  ///
  /// **Only ever called for the Profile tab**, which is the only place the line
  /// appears. That is worth doing on merit — a runner who never opens Profile
  /// should not pay for two file reads at launch — and it is load-bearing for a
  /// second reason: `onboarding_flow_test.dart` counts reads of the consent
  /// store to prove that finishing sign-up asks nothing about backing up data
  /// that does not exist yet (ADR-0012). A status read is not that question,
  /// but a store that has been read is indistinguishable from one that has
  /// been, so keeping the read where the line is keeps the proof honest.
  Future<void> _loadBackupState() async {
    final health = await widget.backupHealth?.read();
    final store = widget.consentStore;
    final consent = await store?.read();
    final off =
        store is AccountBackupConsent && await store.turnedOffElsewhere();
    if (!mounted) return;
    setState(() {
      _backupOffElsewhere = off;
      if (health != null) _backupHealth = health;
      if (consent != null) _backupConsent = consent;
    });
  }

  /// Learns whether backup was turned off on another phone, and stops here if
  /// it was (ADR-0054). One small read, and none for a phone with no yes.
  ///
  /// Not before we know whose phone this is (ADR-0035). Never throws, and with
  /// no signal changes nothing.
  Future<void> _checkBackupAnswer() async {
    final store = widget.consentStore;
    if (store is! AccountBackupConsent || !widget.auth.isSignedIn) return;
    final account = widget.auth.currentUserId;
    if (!await _mayUseLocalData()) return;
    if (widget.auth.currentUserId != account) return;
    switch (await store.check()) {
      case BackupAnswerCheck.nothing:
        return;
      case BackupAnswerCheck.turnedOff:
        await _loadBackupState();
      case BackupAnswerCheck.deleteOwed:
        // Turned off here, and what is stored may still be there. Asked for
        // again at the next look if it does not work this time.
        await _loadBackupState();
        final eraser = widget.eraser;
        if (eraser == null || widget.auth.currentUserId != account) return;
        await store.deleteStored(eraser.eraseAll);
        // Turned on again meanwhile, when nothing could go up.
        if (mounted && (await store.read()).allowsBackup) {
          unawaited(_backfillAndReport());
        }
    }
  }

  /// Pushes whatever the server is missing, and **keeps the count**.
  ///
  /// `SupabaseRunBackup.backfill` has always returned how many runs it sent,
  /// and both callers threw it away with `.catchError((_) => 0)`. It is the one
  /// figure Profile's backup line has that says something happened.
  ///
  /// Still not awaited by the caller — it pushes every run the server lacks and
  /// Home has no business waiting behind that — but no longer fired into the
  /// void: an unhandled async error here is how a backup fails in silence
  /// (ADR-0023).
  Future<void> _backfillAndReport() async {
    unawaited(_catchUpCoaching());
    final editor = widget.runEditor;
    if (editor == null) return;
    int sent = 0;
    try {
      sent = await editor.backfill();
    } on Object {
      // Already written down where Settings will show it, by
      // `ReportedRunBackup`. Nothing to add here.
    }
    await _loadBackupState();
    if (mounted && sent > 0) setState(() => _justSent = sent);
  }

  /// Sends what the server is missing of the plan and the coach's memory, as
  /// [RunEditor.backfill] does for the runs, and beside it: a long log can take
  /// minutes to go up and these are a few small rows. Neither throws.
  ///
  /// Not before we know whose they are (ADR-0035).
  Future<void> _catchUpCoaching() async {
    final account = widget.auth.currentUserId;
    if (account == null || !await _mayUseLocalData()) return;
    if (!mounted || widget.auth.currentUserId != account) return;
    _plans.catchUp();
    await _memory.catchUp();
  }

  /// What Profile is told about the backup, or null to say nothing.
  ProfileBackupState? get _backupState {
    final bool signedIn = widget.auth.isSignedIn;
    final bool consented = _backupConsent.allowsBackup;
    if (!signedIn || !(consented || _backupOffElsewhere)) return null;
    return ProfileBackupState(
      signedIn: signedIn,
      consented: consented,
      // The restore and the backfill are the two things that move data, and
      // `_restoring` is already the flag for one of them.
      syncing: _restoring != null,
      justSent: _justSent,
      offElsewhere: _backupOffElsewhere && !consented,
      health: _backupHealth,
    );
  }

  /// The restore in flight, or null.
  ///
  /// **Structural rather than a boolean**, for two reasons.
  /// [_doRestoreThenLoad] has four exit paths and a flag has to be cleared on
  /// every one of them; and a second caller arriving mid-pull should *join* the
  /// one already running rather than be turned away, which a flag cannot
  /// express. Both matter on the launch path, where `initState` and the auth
  /// stream's `initialSession` reach here within a frame of each other -- which
  /// is how build 13 stacked two restores, and behind them two consent dialogs.
  ///
  /// **Joined only by the account it is for.** A restore stops when its account
  /// goes, so another runner who joined it was given nothing.
  Future<void>? _restoring;
  String? _restoringFor;

  /// Loads what the phone already holds, then restores what it does not.
  ///
  /// **The local read comes first, and that is the whole of the ordering.** It
  /// used to come last, behind a modal consent dialog and an unbounded network
  /// call -- so a runner with three years of running on the device watched a
  /// blank Profile until the server answered, or indefinitely if it did not.
  /// Everything Profile and the log draw comes from `_allRuns`, which only
  /// [_refreshHome] fills.
  ///
  /// The argument this replaces was that painting twice "reads as data
  /// appearing out of nowhere". That is true, and it is now only *reached* when
  /// data genuinely did appear out of nowhere -- the second paint happens only
  /// if the restore actually inserted something.
  Future<void> _restoreThenLoad({bool askConsent = true}) {
    final account = widget.auth.currentUserId;
    final running = _restoring;
    if (running != null && _restoringFor == account) return running;
    _restoringFor = account;
    late final Future<void> mine;
    mine = _doRestoreThenLoad(account, askConsent: askConsent).whenComplete(() {
      if (identical(_restoring, mine)) _restoring = null;
    });
    return _restoring = mine;
  }

  Future<void> _doRestoreThenLoad(
    String? account, {
    required bool askConsent,
  }) async {
    // The phone's own log, before anything that can block or fail.
    await _refreshHome();

    // **A new account takes a different road.** There is nothing on the server
    // to restore — the account was made seconds ago — so the restore is a
    // no-op, and the consent question in front of it would be asking permission
    // to store data that does not exist yet, before the runner had seen the app
    // do anything at all (ADR-0012).
    //
    // Nothing else happens here any more. This used to push the plan flow the
    // instant the shell mounted, which made a plan the price of finishing
    // sign-up; a plan is now something a runner goes and asks for (ADR-0019).
    //
    // The consent question is therefore not asked in this session at all. It is
    // picked up by the ordinary path on the next launch, by which time they
    // have had a chance to use the app — which is what ADR-0012 wanted in the
    // first place. Asking it after the first *recorded run* would be better
    // still, and wants a hook that does not exist yet.
    if (widget.justSignedUp) return;

    // **Not before we know whose training this is.** A second account signing
    // in used to reach the restore and the backfill straight away, and the
    // backfill pushed every local run the server lacked into *their* account,
    // traces and all. Until the phone's training is theirs -- claimed, or
    // erased and handed over -- nothing moves in either direction, and they
    // are not asked about backing up training that is not theirs to back up.
    if (!await _mayUseLocalData()) return;

    // Ask before anything moves. The answer decides whether there is a restore
    // at all, and asking afterwards would mean either uploading first and
    // apologising, or restoring nothing and never saying why.
    if (askConsent) await _askConsentIfNeeded();
    await _checkBackupAnswer();
    if (widget.auth.currentUserId != account) return;

    final RestoreResult? restored = await widget.restore?.restoreAll();
    // Somebody else's by now, and they have a restore of their own.
    if (widget.auth.currentUserId != account) return;
    // **Said out loud, because a silent restore and a broken one look the
    // same.** The result used to be discarded here, and every step inside
    // `SupabaseRestore` swallows its own throws by design -- so a runner
    // signing in on a new phone watched an empty log and had no way to tell
    // whether their history was gone, still coming, or never asked for.
    if (mounted && restored != null && restored.restoredAnything) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_restoredSentence(restored))));
    }
    // Then send anything this phone has that the backup does not: runs from
    // before the mirror existed, or from a spell with backup switched off.
    // After the restore, so a run that just came down is not pushed back up.
    //
    // Not awaited — it pushes every run the server is missing, and Home has no
    // business waiting behind that — but not fired into the void either. This
    // was a bare `unawaited(...)` with no error handler, which makes a throwing
    // backfill an unhandled async error: nobody catches it, nothing records it,
    // and the runner is simply never backed up (ADR-0023 counts this as one of
    // the three ways a run used to go missing in silence).
    //
    // Nothing is reported from here because there is nothing left to report by
    // the time it arrives: every push inside a backfill goes through
    // `ReportedRunBackup`, so the failure is already written down where
    // Settings will show it. This handler exists so the error ends somewhere
    // deliberate rather than in the zone.
    unawaited(_backfillAndReport());
    // Only when something arrived. `_refreshHome` already ran at the top, so
    // this is the repaint for new data rather than the first paint.
    if (mounted && (restored?.restoredAnything ?? false)) await _refreshHome();
  }

  /// What came back, in the runner's terms rather than a row count per table.
  String _restoredSentence(RestoreResult r) {
    final parts = <String>[
      if (r.runs > 0) '${r.runs} ${r.runs == 1 ? 'run' : 'runs'}',
      if (r.plans > 0) 'your plan',
      if (r.turns > 0) 'what the coach remembers',
    ];
    if (parts.length == 1) return 'Restored ${parts.first}.';
    final last = parts.removeLast();
    return 'Restored ${parts.join(', ')} and $last.';
  }

  Future<void> _askConsentIfNeeded() async {
    final store = widget.consentStore;
    if (store == null) return;
    // **Not asked of somebody with no account.** The question is what to do
    // with data leaving the phone, and there is nowhere for it to go until
    // there is a user to attribute it to — so a yes here could not be honoured,
    // and honouring it would mean raising a sign-up at launch, which is the
    // exact intrusion the app stopped making when it stopped requiring an
    // account. They are asked by [_offerBackupIfEarned] instead, once they have
    // something worth keeping.
    if (!widget.auth.isSignedIn) return;
    if (!(await store.read()).needsAsking) return;
    if (!mounted) return;
    final answer = await askBackupConsent(context);
    // A null answer cannot happen (the dialog is not dismissible), but writing
    // only a real answer keeps "unknown" meaning "still unasked" if it ever does.
    if (answer != null) await store.write(answer);
  }

  /// How many recorded runs it takes before backup is worth raising.
  ///
  /// **Two, not one.** A single run is a trial — somebody walking to the end of
  /// the road to see whether the app works — and interrupting it with a
  /// consent dialog and a sign-up is how a tracker becomes a thing that wants
  /// something. By the second run there is a log rather than an experiment, and
  /// the sentence "lose the phone and they go with it" is about something the
  /// runner would actually mind.
  static const int _runsBeforeOfferingBackup = 2;

  /// Whether this session has already put the question, so a *later* refresh
  /// does not raise it twice.
  ///
  /// The consent store is the durable record — a decline writes [BackupConsent
  /// .declined] and `needsAsking` is false forever after — but the store is
  /// written *after* the dialog closes, and [_refreshHome] can easily run again
  /// while it is still open.
  ///
  /// **This flag cannot answer for two refreshes that overlap**, and that is
  /// what [_offering] is for. It is set after `await store.read()`, so two
  /// callers arriving together both passed it and both opened a dialog — E1 on
  /// the build 13 sheet, and a guaranteed pair once the launch path was running
  /// the restore twice.
  bool _offeredBackup = false;

  /// The offer in flight, or null. The concurrent half of the guard; see
  /// [_offeredBackup] for the sequential half, and [_restoring] for why this
  /// shape rather than another boolean.
  Future<void>? _offering;

  /// Offers backup to a runner with no account, once they have a log worth
  /// keeping.
  ///
  /// **This is the prompt the account removal left owing.** Taking the sign-in
  /// wall down meant a runner could record for months with everything on one
  /// phone and never be told, because the only consent question in the app was
  /// asked at launch to people who were already signed in. The obligation did
  /// not go away with the wall: ADR-0012 wants the question asked once the
  /// runner has seen the app do something, and this is that moment.
  ///
  /// Saying yes raises sign-up, because the mirror needs somebody to attribute
  /// rows to. Abandoning that sign-up writes nothing at all: the question stays
  /// unanswered and is put again next time, which is right — they did not
  /// decline, they were interrupted.
  Future<void> _offerBackupIfEarned() => _offering ??= _doOfferBackupIfEarned()
      .whenComplete(() => _offering = null);

  Future<void> _doOfferBackupIfEarned() async {
    final store = widget.consentStore;
    if (store == null || _offeredBackup) return;
    if (widget.auth.isSignedIn) return;
    if (_allRuns.length < _runsBeforeOfferingBackup) return;
    if (!(await store.read()).needsAsking) return;
    if (!mounted) return;

    _offeredBackup = true;
    final answer = await askKeepRunsSafe(context, runs: _allRuns.length);
    if (answer == null || !mounted) return;

    if (answer == BackupConsent.declined) {
      // Recorded as the decision it is. "Not now" was never offered, so this
      // is a considered no and must not come back next launch.
      await store.write(answer);
      return;
    }

    // Consent given; now the account it needs. Nothing is written unless one
    // arrives — consent to store data somewhere that does not exist is not a
    // state worth persisting, and it would leave the switch reading On.
    //
    // **The question stays open, but it is not asked again in this session.**
    // Backing out of the sign-up used to clear [_offeredBackup], which meant
    // every later [_refreshHome] raised the dialog afresh — after a finished
    // run, after an edit, after a unit change — and `_refreshHome` runs often.
    // That is E1 on the build 13 sheet: "the backup prompt appears repeatedly".
    // Writing nothing to the store is what keeps it open for next launch, which
    // is the whole of ADR-0012's "they did not decline, they were interrupted";
    // re-raising it thirty seconds later is badgering, not asking.
    if (!await _ensureAccount()) return;
    await store.write(BackupConsent.granted);
    // The account is new, so this phone's runs are the only copy there is.
    // Pushing them is the thing the runner just said yes to; without it the
    // switch reads On and the server stays empty until the next launch.
    if (!mounted) return;
    unawaited(_backfillAndReport());
    setState(() {});
  }
}
