part of '../home_shell.dart';

/// The Plan tab's side of the shell. The tab itself is [PlanTab].
mixin _ShellPlan on _ShellBase, _ShellAccess, _ShellCoach, _ShellWords {
  /// The way to bend this week, or null when there is nothing to bend.
  VoidCallback? get _adjustWeek =>
      _weekCanBend ? () => unawaited(_adjustThisWeek()) : null;

  /// Bends this week from a situation the runner **picked** rather than typed.
  ///
  /// Plans that will not move are the loudest complaint in this category, and
  /// Runio could already move them — [AdaptationService] proposes, the
  /// validator disposes, the runner approves. It was only ever reachable by
  /// writing a paragraph at the coach, which is the last thing someone does
  /// when they are ill or sore. This is the same path with the sentence
  /// pre-written; nothing reaches disk until the diff has been approved
  /// (CLAUDE.md rule 2).
  Future<void> _adjustThisWeek() async {
    // Before the reasons: nobody should pick one for a coach that is off.
    if (_coachIsOff && !await _ensureCoachAccess()) return;
    if (!mounted) return;
    final request = await AdjustReasonsSheet.show(context);
    if (request == null || !mounted) return;
    // Into the **conversation**, not a modal. The first version of this opened
    // `WeekAdjustSheet` — the sheet the codebase had already moved away from,
    // because a runner who asked for a change in a sentence had to leave the
    // conversation to agree to it and the transcript kept no record of what
    // they agreed. These reasons are pre-written sentences, so they belong in
    // the same place a typed one does (ADR-0017).
    _askCoach(request);
  }

  /// The Plan tab, wired to the shell that owns the plan and the coach.
  Widget _buildPlanTab() {
    return PlanTab(
      plans: _plans,
      coach: widget.coach,
      chat: _chatClient,
      runs: widget.historySource,
      planClient: widget.planClient,
      memory: _memory,
      summariser: _summariser,
      unit: _unit,
      onPlanChanged: _refreshHome,
      // A new list at the end of every refresh, and at no other time.
      changed: _allRuns,
      onAskCoach: _askCoach,
      onPutToCoach: _chat == null ? null : _putToCoach,
      coachLine: _planLine,
      coachIsOff: _coachIsOff,
      onAdjustWeek: _adjustWeek,
      runnerName: _runnerName,
      ensureAccount: _ensureCoachAccess,
      disclaimer: _disclaimer,
      subscribed: _access.isSubscribed,
    );
  }
}
