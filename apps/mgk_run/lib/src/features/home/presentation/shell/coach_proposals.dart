part of '../home_shell.dart';

/// What a runner asks for in conversation: each request read into a validated
/// proposal, and written only once they have agreed to it.
mixin _ShellCoachProposals on _ShellBase {
  /// The edit-run seam, when the injected coach can do it.
  CoachEditRunClient? get _editRunClient {
    final coach = widget.coach;
    return coach is CoachEditRunClient ? coach as CoachEditRunClient : null;
  }

  /// The log-run seam, when the injected coach can do it. Null in a build that
  /// ships chat without it, and the intent is then ignored rather than
  /// half-honoured — the coach would otherwise acknowledge a run and nothing
  /// would appear.
  CoachLogRunClient? get _logRunClient {
    final coach = widget.coach;
    return coach is CoachLogRunClient ? coach as CoachLogRunClient : null;
  }

  /// The set-goal seam, when the injected coach can do it. Null in a build that
  /// ships chat without it — the safe half to be missing, since honouring the
  /// intent supersedes a plan.
  CoachSetGoalClient? get _setGoalClient {
    final coach = widget.coach;
    return coach is CoachSetGoalClient ? coach as CoachSetGoalClient : null;
  }

  /// A change the runner asked for in conversation, routed into the **existing**
  /// adaptation path: propose, validate against the relaxed adaptation rules,
  /// show the diff, apply only on approval.
  ///
  /// The chat's whole job here is to carry the sentence over. Nothing about the
  /// plan is decided by the model or by this method — the validator disposes
  /// (CLAUDE.md rule 2), and the runner has the last word after that.
  /// A change the runner asked for in conversation → a **validated** revision,
  /// handed back to the dock to offer inside the conversation.
  ///
  /// This used to throw a modal sheet over the screen. A runner who asked for a
  /// change in a sentence had to leave the conversation to agree to it, and the
  /// transcript kept no record of what they agreed — so next week, when they
  /// wondered why Sunday moved, there was nothing to look at. It proposes only:
  /// nothing reaches disk until [_applyRevision].
  Future<ChatProposal?> _proposeFromChat(String request) async {
    if (!mounted) return null;
    final same = _plans.sameRunner();
    final plan = await _loadedPlan();
    final client = widget.planClient;
    if (plan == null || client == null) return null;

    final slot = plan.weekOn(DateTime.now());
    final TrainingWeek week;
    try {
      week = await _plans.weekFor(plan, slot);
    } on PlanStoreException {
      return null;
    }
    // This runner's week, which does not go to the coach as somebody else.
    if (!same()) return null;

    // **What has already happened this week, so the revision refits rather
    // than reshuffles.** Without this the adaptation is handed a prescription
    // and a sentence and nothing else, so it rearranges seven days as though
    // none of them had been lived — which is what the build 12 field test
    // meant by "it just reshuffles the week generically". A run that happened
    // on a rest day was invisible to it, and a session already completed could
    // be moved out from under the runner who ran it.
    //
    // `since` is decided here rather than inside the service because this is
    // where the week-1 rule lives. It used to be that a plan's first week was
    // anchored to `mondayOf(now)`, so its earlier days predated the plan and
    // could not have been missed. Since ADR-0034 a plan starts on the coming
    // Monday, so week 1 has no such days at all — the rule is simpler, and the
    // reason for deciding it in one place is unchanged: a second opinion about
    // it in the service would be a second place for it to be wrong.
    final now = DateTime.now();
    final proposal = await AdaptationService(client: client).propose(
      week: week,
      slot: slot,
      profile: plan.profile,
      request: request,
      // EDGE-17: without a calendar, validateWeek's date rules (race day,
      // a day already gone) never ran on a revision at all.
      weekStart: plan.dateFor(weekIndex: slot.index, weekday: 1, on: now),
      now: now,
      soFar: weekAsRun(
        week: week,
        weekStart: plan.dateFor(weekIndex: slot.index, weekday: 1, on: now),
        now: now,
        runs: _allRuns,
        since: slot.index == 1 ? now : plan.startDate,
      ),
    );
    if (proposal == null) return null;
    return ChatProposal(week: proposal.week, changes: proposal.changes);
  }

  /// A run the runner mentioned in conversation → a **validated** draft, handed
  /// back to the dock to confirm inside the conversation.
  ///
  /// Proposes only. Nothing reaches the log until [_applyRun], because "I did
  /// 5k in 26 minutes" is a sentence a model can mishear, and a run nobody
  /// agreed to is indistinguishable from one they reported once it is stored.
  ///
  /// An invalid draft returns null rather than a proposal the runner cannot
  /// accept. The dock then says it could not make a run out of that, which is
  /// the honest answer — a card offering to save 5 km in two minutes would ask
  /// them to approve something the editor is about to refuse anyway.
  Future<RunProposal?> _proposeRunFromChat(String request) async {
    final coach = _logRunClient;
    if (!mounted || coach == null) return null;

    final draft = await coach.logRun(request);
    if (draft == null || !draft.isValid(DateTime.now())) return null;
    return RunProposal(draft: draft);
  }

  /// A correction the runner mentioned → a **validated** run to confirm.
  ///
  /// The resolution step is the safety here, and it is deliberately strict.
  /// The coach identifies a run by the day it happened on, because it is never
  /// told a run's id. Two runs on one day is ordinary — an easy morning run and
  /// an evening parkrun — so [soleRunOn] refuses unless exactly one matches. A
  /// wrong choice would rewrite a run the runner never mentioned, and the log
  /// would look entirely normal afterwards.
  Future<RunProposal?> _proposeEditFromChat(String request) async {
    final coach = _editRunClient;
    final editor = widget.runEditor;
    if (!mounted || coach == null || editor == null) return null;

    final correction = await coach.editRun(request);
    if (correction == null || !correction.isUsable) return null;

    final run = soleRunOn<RunSummary>(
      _allRuns,
      correction.on!,
      startedAt: (r) => r.startedAt,
    );
    final id = run?.id;
    if (id == null) return null;

    final existing = await editor.draftOf(id);
    if (existing == null) return null;

    final changed = correction.changes.onto(existing);
    if (!changed.isValid(DateTime.now())) return null;
    return RunProposal(draft: changed, runId: id);
  }

  /// A new target the runner named → a **validated** goal to confirm.
  ///
  /// Starts from what they already have rather than from nothing, because most
  /// of these are partial: "move it to 12 April" restates a date and no
  /// distance, and a draft built from the sentence alone would silently drop
  /// the marathon it was moving.
  ///
  /// Refuses three ways, and all three are the runner being protected from a
  /// misheard sentence rather than from themselves: nothing usable read, a
  /// target the validator rejects, or a target identical to the one they have.
  /// The last matters because accepting it would throw away a block in exchange
  /// for the same block.
  Future<GoalProposal?> _proposeGoalFromChat(String request) async {
    final coach = _setGoalClient;
    if (!mounted || coach == null) return null;

    final change = await coach.setGoal(request);
    if (change == null || !change.isSomething) return null;

    // No plan means no profile, and a profile is not something to invent: how
    // many days they can run and what they are already doing are answers only
    // they have. A runner with a goal and no plan wants onboarding, which is
    // the "Build a plan" the Coach tab is already showing them.
    final plan = await _loadedPlan();
    if (plan == null) return null;

    final draft = change.onto(GoalDraft.from(plan.profile));
    if (!draft.isValid(DateTime.now())) return null;
    // Same target as they already have. Offering it would ask them to approve
    // throwing away a block in exchange for the block they are already in.
    if (!draft.changes(plan.profile)) return null;

    return GoalProposal(
      draft: draft,
      shape: draft.shape,
      // Weeks already worked through, not weeks in the block: what they are
      // losing is the training behind them, and the ones ahead were never
      // theirs yet.
      supersedes: plan
          .weekIndexOn(DateTime.now())
          .clamp(0, plan.skeleton.weeks.length),
    );
  }

  /// Rebuilds the plan around a target the runner confirmed.
  ///
  /// Through [PlanRepository.create], the same path onboarding uses, so a plan
  /// made in conversation is the same object as a plan made on the way in — it
  /// supersedes the old one, validates its skeleton before storing, and pushes
  /// to the backup. A second route would be a second set of rules about what a
  /// legal plan is, and the one that got skipped would be this one.
  Future<bool> _applyGoal(GoalProposal proposal) async {
    try {
      final same = _plans.sameRunner();
      final plan = await _loadedPlan();
      if (plan == null || !same()) return false;

      // Everything about the runner except the target survives: their days,
      // their volume, their time trial. They changed a race, not themselves.
      await _plans.create(proposal.draft.onto(plan.profile));
      if (!mounted) return true;
      await _refreshHome();
      return true;
    } catch (_) {
      // Returning false rather than swallowing quietly: the card stays on
      // "that didn't save" and the runner can try again. A goal card that said
      // "done" over an unchanged plan would leave them training for the wrong
      // race with nothing on screen disagreeing.
      return false;
    }
  }

  /// Writes a run the runner confirmed in the conversation.
  ///
  /// Straight through [RunEditor], the same path the manual form uses, so the
  /// rules about what a legal run is live in one place and the conversational
  /// route cannot drift from the typed one (ADR-0016).
  Future<bool> _applyRun(RunProposal proposal) async {
    final editor = widget.runEditor;
    if (editor == null) return false;
    try {
      final id = proposal.runId;
      // The same two paths the manual form uses, chosen by whether there is
      // already a run to correct.
      if (id == null) {
        await editor.add(proposal.draft);
      } else {
        await editor.edit(id, proposal.draft);
      }
    } on Object {
      // Includes RunDraftInvalid, which should be unreachable — the draft was
      // checked before it was offered — but a refusal here must read as "not
      // saved" rather than as an exception through the dock.
      return false;
    }
    await _refreshHome();
    return true;
  }

  /// Writes a revision the runner approved in the conversation.
  Future<bool> _applyRevision(TrainingWeek week) async {
    final same = _plans.sameRunner();
    final plan = await _loadedPlan();
    if (plan == null || !same()) return false;
    try {
      await _plans.saveRevisedWeek(plan, week);
    } on PlanStoreException {
      return false;
    }
    await _refreshHome();
    return true;
  }
}
