part of '../home_shell.dart';

/// The You tab, and Settings behind it.
mixin _ShellProfile
    on
        _ShellBase,
        _ShellTour,
        _ShellAccess,
        _ShellCoach,
        _ShellBackup,
        _ShellRuns {
  /// Where the name lives with no account. In memory when none is injected,
  /// which keeps an edit for the session rather than losing it outright.
  late final IntroStore _introStore =
      widget.introStore ?? InMemoryIntroStore(done: true);

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          unit: _unit,
          settings: _unitSettings,
          auth: widget.auth,
          // *Show me around*: the tour again, over this shell (ADR-0050).
          onShowAround: _showAround,
          spokenCues: _spokenCues,
          onSpokenCues: _onSpokenCues,
          // The first run on record: what "since" on the account means here.
          memberSince: RunnerStats.from(_allRuns).firstRunAt,
          // The name row edits both homes through this, so it works for a
          // runner with no account - which is now most of them.
          introStore: _introStore,
          onNameChanged: (name) {
            if (!mounted) return;
            setState(() => _runnerName = name);
          },
          // **The second gate an account sits at**, and the one this shell
          // already owns for the first. Backup is the entire thing an account
          // does for a database that already works offline, so switching it on
          // with nobody signed in is a promise with no server behind it.
          ensureAccount: _ensureAccount,
          consentStore: widget.consentStore,
          eraser: widget.eraser,
          deleter: const DeleterThatStopsUploads(AccountDeletionService()),
          // What "Also remove my data from this phone" does when signing out.
          eraseThisPhone: widget.localData?.erase,
          // The same backfill launch runs, from the other moment it matters.
          // Never throws (`RunEditor.backfill` guarantees it), and every push
          // inside reports its own failure where Settings already shows it.
          onBackupGranted: () async {
            unawaited(_catchUpCoaching());
            await widget.runEditor?.backfill();
          },
          onUnitChanged: (unit) {
            if (!mounted) return;
            setState(() => _unit = unit);
            // Home's headline is written in the display unit ("Building toward
            // a marathon" vs a distance), so it is re-derived rather than left
            // reading in the unit the runner just changed away from.
            unawaited(_refreshHome());
          },
        ),
      ),
    );
    // The coach's permission can be taken back in there.
    _wordsDue();
    // Backup is turned on and off in there.
    if (mounted && _index == HomeTabs.you) await _loadBackupState();
  }

  /// The runner and their record, on one page: totals, bests, the goal,
  /// then every run. Reads the shell's own log rather than calling the
  /// source again, so the totals and the rows they come from are always
  /// the same load.
  Widget _buildProfileTab(RunnerStats stats) {
    return ProfileScreen(
      stats: stats,
      // Null unless there is somewhere for the data to go: a runner
      // with no account or no consent has nothing to report, and an
      // empty status line is furniture on a page whose own rule is
      // that a zero is a claim.
      backup: _backupState,
      profile: _planProfile,
      // Derived here rather than cached, exactly like the stats above:
      // it reads the display unit, and a stored copy stayed in kilometres
      // after the runner switched to miles. Both are a fold over the log,
      // which is cheaper than a staleness bug.
      //
      // No plan goes in. Where they are in a block is the Plan tab's
      // subject and today is Home's; this is the long view of the runner.
      standing: TrainingStanding.read(runs: _allRuns, unit: _unit),
      // Computed either way — the card needs a standing to *be* a
      // card, and the locked copy replaces its two lines rather than
      // its existence. Nothing about it reaches the network, so this
      // costs a free runner no request and no wait.
      standingLocked: !_access.isSubscribed,
      // Past plans only: the current one is the Plan tab's subject.
      pastPlans: _pastPlans,
      runs: _allRuns,
      unit: _unit,
      onOpenRun: _openRun,
      onAddRun: widget.runEditor == null ? null : _addRun,
      onAskCoach: _chatClient == null ? null : _askCoach,
      onOpenSettings: _openSettings,
    );
  }
}
