import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../coaching/data/adaptation_service.dart';
import '../../coaching/data/coach_client.dart';
import '../../coaching/data/coach_memory_repository.dart';
import '../../coaching/data/plan_client.dart';
import '../../coaching/data/plan_repository.dart';
import '../../coaching/data/plan_store.dart';
import '../../legal/domain/disclaimer_store.dart';

import '../../coaching/domain/race_day.dart';
import '../../coaching/domain/readiness.dart';
import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/stored_plan.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/presentation/coach_flow.dart';
import '../../coaching/presentation/plan_screen.dart';
import '../../coaching/presentation/plan_block_screen.dart';
import '../../coaching/presentation/plan_calendar_screen.dart';
import '../../coaching/presentation/week_detail_screen.dart';
import '../../recording/domain/run_summary.dart';

/// The Plan tab: an empty state that launches the coach flow, then the plan arc.
///
/// The plan is **owned by the repository, not this widget** — it is read from
/// storage on first build and every change (a new plan, a week filled in, today
/// marked done) is written through before the UI reflects it. Force-quitting the
/// app loses nothing. The plan is built deterministically for now; the LLM
/// refinement lights up once the coach Edge Function is deployed.
class PlanTab extends StatefulWidget {
  const PlanTab({
    super.key,
    required this.plans,
    required this.unit,
    required this.onPlanChanged,
    required this.subscribed,
    this.coach,
    this.chat,
    this.runs,
    this.planClient,
    this.memory,
    this.summariser,
    this.onAskCoach,
    this.onPutToCoach,
    this.coachLine,
    this.coachIsOff = false,
    this.changed,
    this.onAdjustWeek,
    this.runnerName,
    this.ensureAccount,
    this.disclaimer,
  });

  /// Opens the way to bend this week. Owned by the shell, which holds the
  /// conversation it leads into. Null when there is nothing to bend.
  final VoidCallback? onAdjustWeek;

  /// Where the shell's gate records the medical disclaimer, handed to the plan
  /// flow so it does not ask again what the gate has just asked.
  final DisclaimerStore? disclaimer;

  /// Raises sign-up, the coach's permission and then the price when a plan is
  /// asked for, and reports whether the runner may actually have one. Null
  /// means do not gate, which is what a widget test wiring this tab directly
  /// wants.
  ///
  /// One callback rather than an account check and a tier flag, because the
  /// *order* of those two is a decision — see `_ensureCoachAccess` — and a tab
  /// holding both halves would be free to get it wrong again.
  final Future<bool> Function()? ensureAccount;

  /// Whether the coach has been paid for.
  ///
  /// **Required, not defaulted.** Adjusting a week is a model call, and it was
  /// gated on having an *account* rather than an entitlement, leaving the Edge
  /// Function's 402 to refuse it — and that 402 renders as "The coach hit a
  /// problem", the exact sentence `CoachGateSheet` exists to delete (ADR-0030).
  /// A default here would let the next caller reopen the hole by saying
  /// nothing, which is how four defects in this release already happened.
  final bool subscribed;

  final PlanRepository plans;
  final UnitSystem unit;

  /// What the coach calls this runner, from the intro. Passed down rather than
  /// re-read here so this tab keeps knowing nothing about auth; it is used for
  /// one line of dialogue at the front of the plan flow.
  final String? runnerName;

  /// Told whenever the plan is created, replaced or marked, so Home can reload.
  final Future<void> Function() onPlanChanged;
  final CoachClient? coach;

  /// The open conversation's backend. Null docks the chat as offline.
  final CoachChatClient? chat;

  /// The run log, read fresh for every brief. Not the shell's cached three:
  /// the brief counts the last seven days, and a coach that could only see
  /// three runs would tell a runner they had done less than they had.
  final Future<List<RunSummary>> Function()? runs;

  final PlanClient? planClient;

  /// Where the conversation and the rolling summary are kept. Null keeps the
  /// coach's memory to this session.
  final CoachMemoryRepository? memory;

  /// Rewrites the rolling summary when the conversation sheet closes.
  final CoachSummariseClient? summariser;

  /// Opens the conversation with an opener already written — the hand-off from
  /// a session brief. Owned by the shell now that the coach floats over every
  /// tab rather than being docked to this one.
  final void Function(String opener)? onAskCoach;

  /// Opens the Coach tab with a question written and not sent: what the
  /// coach's line under the week does. Null draws no line.
  final void Function(String question)? onPutToCoach;

  /// See [PlanScreen.coachLine].
  final String? coachLine;

  /// See [PlanScreen.coachIsOff].
  final bool coachIsOff;

  /// What the shell last read, by identity: a different one means the log or
  /// the plan has changed, and this tab reads both again.
  ///
  /// The tab stays built while the runner is on another one, so without this
  /// it went on showing what it read when it was made. A run recorded since
  /// was missing from the week, and by the next day read as a missed session.
  final Object? changed;

  @override
  State<PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends State<PlanTab> {
  bool _loading = true;

  /// The run log, for the measures a plan cannot supply — how often a rhythm
  /// runner has actually turned up.
  List<RunSummary> _runLog = const <RunSummary>[];
  Map<int, TrainingWeek> _horizonWeeks = const <int, TrainingWeek>{};

  /// Set when the stored plan could not be read. Shown as a problem rather than
  /// as "no plan yet", which would invite the runner to build a second one over
  /// the top of a block that is still there.
  String? _error;

  StoredPlan? _plan;
  TodayView? _today;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(PlanTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Under what is on screen, with no spinner over it.
    if (!identical(widget.changed, oldWidget.changed)) unawaited(_load());
  }

  /// Which reading is the latest. One that finishes after a later one began is
  /// dropped, so an older plan or log is never put back over a newer one.
  int _reading = 0;

  /// Reads the plan from local storage. No network involved, so this works
  /// offline (CLAUDE.md rule 1).
  Future<void> _load() async {
    final int reading = ++_reading;
    // Loaded here rather than only per-brief: a rhythm's headline counts how
    // many times the runner has turned up, and that has to be on screen rather
    // than only in the coach's context.
    //
    // Guarded rather than bare: this read used to sit outside the try below, so
    // a failing run log threw straight out of `_load` and left `_loading` true
    // — the tab span for good because of a number in the headline, with the
    // plan it exists to show sitting readable on disk the whole time. The log
    // is context here, so losing it costs a count, not the screen.
    List<RunSummary> log;
    try {
      log = await widget.runs?.call() ?? const <RunSummary>[];
    } catch (_) {
      log = const <RunSummary>[];
    }
    if (!mounted || reading != _reading) return;
    setState(() => _runLog = log);
    try {
      final plan = await widget.plans.load();
      if (plan == null) {
        if (!mounted || reading != _reading) return;
        setState(() {
          _loading = false;
          _plan = null;
          _today = null;
          _error = null;
        });
        return;
      }
      await _show(plan, reading: reading);
    } on PlanStoreException catch (e) {
      if (reading == _reading) _fail(e.message);
    }
  }

  Future<void> _show(StoredPlan plan, {int? reading}) async {
    final int mine = reading ?? ++_reading;
    final today = await widget.plans.today(plan);

    // Only the weeks the calendar actually draws. Materialising the whole block
    // would generate sessions for weeks that are still going to move.
    //
    // From the plan's own start while it is still ahead (ADR-0034): a rhythm's
    // index wraps for a date before it, so this loaded the last week of the
    // cycle and left the tab waiting on week 1.
    final now = DateTime.now();
    final first = plan.weekIndexOn(
      plan.hasStartedBy(now) ? now : plan.startDate,
    );
    final last = (first + kPlannedWeekHorizon - 1).clamp(
      1,
      plan.skeleton.weeks.length,
    );
    final loaded = <int, TrainingWeek>{};
    for (var i = first; i <= last; i++) {
      loaded[i] = await widget.plans.weekFor(plan, plan.skeleton.weeks[i - 1]);
    }

    if (!mounted || mine != _reading) return;
    setState(() {
      _plan = plan;
      _today = today;
      _horizonWeeks = loaded;
      _loading = false;
      _error = null;
    });
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load();
  }

  /// The plan flow, behind the one gate an account still has to sit at.
  ///
  /// **This is where an account earns itself.** The app opens on a working
  /// tracker with nothing signed in, because the on-device database has always
  /// been the source of truth and asking for credentials to use it was asking
  /// for nothing in return. A plan is different: it is built by the coach, the
  /// coach is an Edge Function calling a model, and that costs money per
  /// request. There has to be somebody to attribute it to.
  ///
  /// So the ask lands here, where a runner has just said they want the thing it
  /// pays for, rather than ninety seconds after install when they have not.
  /// Backing out returns them to a Plan tab that still works.
  Future<void> _startCoaching() async {
    final coach = widget.coach;
    if (coach == null) return;
    // An account and then the price, both behind one call. This used to be the
    // account alone, and relied on the Edge Function refusing afterwards —
    // which reached the runner as a failure rather than as a price (ADR-0030).
    if (!await (widget.ensureAccount?.call() ?? Future<bool>.value(true))) {
      return;
    }
    // The gate above pushed a route and awaited it, so this state may have gone
    // away while somebody was signing up.
    if (!mounted) return;
    // The flow builds the plan itself and hands it back built, so there is no
    // spinner to own here any more: the wait belongs to the screen that
    // explains it, and a plan that arrives on this tab unannounced was the
    // whole reason onboarding had no ending (ADR-0019).
    //
    // `create` persists the plan (superseding any earlier one) and its current
    // week before returning, so nothing handed back here is unsaved.
    final plan = await Navigator.of(context).push<StoredPlan>(
      MaterialPageRoute<StoredPlan>(
        builder: (_) => CoachFlow(
          coach: coach,
          name: widget.runnerName,
          unit: widget.unit,
          buildPlan: widget.plans.create,
          planProgress: widget.plans.building,
          disclaimer: widget.disclaimer,
        ),
      ),
    );
    if (plan == null || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _show(plan);
    unawaited(widget.onPlanChanged());
  }

  /// Starts a fresh plan over the top of the current one. Confirmed first: the
  /// existing block is superseded and its recorded sessions stop being the plan
  /// the runner is following, so this is not a tap to make by accident.
  Future<void> _replacePlan() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Start a new plan?'),
        content: const Text(
          'Your current plan is replaced by the one your coach builds next. '
          'Runs you have already recorded are kept.',
        ),
        actions: <Widget>[
          AppTextButton(
            label: 'Keep it',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Start over'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _startCoaching();
  }

  /// Opens a week, filling it in from the skeleton and storing it the first time
  /// it is asked for, focused on the day the runner tapped.
  Future<void> _openWeek(
    StoredPlan plan,
    TrainingPaces paces,
    SkeletonWeek slot,
    int weekday,
  ) async {
    final TrainingWeek week;
    try {
      week = await widget.plans.weekFor(plan, slot);
    } on PlanStoreException {
      if (!mounted) return;
      // In the runner's words, never the store's. This printed the exception's
      // own message, which is written for a log ("plan p-1 week 5 day 3 has
      // unknown kind ..."), the same leak as the plan reveal's validator text.
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(kWeekUnopenedMessage)));
      return;
    }
    if (!mounted) return;
    final planClient = widget.planClient;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WeekDetailScreen(
          unit: widget.unit,
          week: week,
          slot: slot,
          paces: paces,
          focusedWeekday: weekday,
          profile: plan.profile,
          raceDay: raceDayIn(plan, slot),
          weekStart: plan.dateFor(
            weekIndex: slot.index,
            weekday: 1,
            on: plan.hasStartedBy(DateTime.now())
                ? DateTime.now()
                : plan.startDate,
          ),
          // **Without `soFar`, unlike the chat path, and knowingly so.** This
          // reaches `WeekAdjustSheet`, which holds a week, a slot and a
          // profile — no runs and no dates — so carrying what has already
          // happened means threading it through two more screens. The sheet is
          // also the surface `_adjustThisWeek` deliberately moved away from:
          // the conversation is where a change is asked for now, and that path
          // does refit. Written down rather than left to be discovered,
          // because an argument nobody passed is the shape of three separate
          // defects this release has already had.
          // Null for a free runner as well as for a shell with no client, so
          // `WeekDetailScreen` hides the control through the path it already
          // has rather than through a second gate. A model call is what this
          // reaches, and the coach is the paid half.
          adaptation: planClient == null || !widget.subscribed
              ? null
              : AdaptationService(client: planClient),
          // The same door as every other way into the coach: what is typed
          // into the adjust sheet is sent to it.
          beforeAdjust: widget.ensureAccount,
          onRevised: (revised) async {
            await widget.plans.saveRevisedWeek(plan, revised);
            // Today draws the same week, and had what it read before.
            unawaited(widget.onPlanChanged());
          },
        ),
      ),
    );
    // Today's card may name a session this week just revised, so re-read it
    // from the store rather than leaving a stale card behind.
    if (mounted) unawaited(_show(plan));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const PlanLoading();

    final error = _error;
    if (error != null) return PlanUnreadable(onRetry: _retry);

    final plan = _plan;
    final today = _today;

    // No plan is a normal state, not an error — the coach is still available.
    if (plan == null) {
      return PlanScreen(
        unit: widget.unit,
        subscribed: widget.subscribed,
        onBuildPlan: widget.coach == null
            ? null
            : () => unawaited(_startCoaching()),
      );
    }

    final paces = pacesFor(plan.profile);
    return PlanScreen(
      unit: widget.unit,
      plan: plan,
      paces: paces,
      onAskAboutSession: widget.onAskCoach,
      onPutToCoach: widget.onPutToCoach,
      coachIsOff: widget.coachIsOff,
      coachLine: widget.coachLine,
      onAdjustWeek: widget.onAdjustWeek,
      // Every run, not a cached handful: a rhythm counts how many times the
      // runner has turned up since the plan began, and a short list would
      // undercount it.
      runs: _runLog,
      weeks: _horizonWeeks,
      statusFor: (weekday) => today != null && today.session?.weekday == weekday
          ? today.status
          : null,
      onOpenWeek: paces == null
          ? null
          : (slot, weekday) => unawaited(_openWeek(plan, paces, slot, weekday)),
      onReplacePlan: widget.coach == null
          ? null
          : () => unawaited(_replacePlan()),
      onOpenCalendar: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlanCalendarScreen(
            plan: plan,
            weeks: _horizonWeeks,
            unit: widget.unit,
            statusFor: (weekday) =>
                today != null && today.session?.weekday == weekday
                ? today.status
                : null,
            onOpenWeek: paces == null
                ? null
                : (slot, weekday) =>
                      unawaited(_openWeek(plan, paces, slot, weekday)),
          ),
        ),
      ),
      onOpenBlock: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlanBlockScreen(
            plan: plan,
            weeks: _horizonWeeks,
            unit: widget.unit,
            // The shell is the side that holds the log, so it is the side that
            // can answer this. Read here rather than inside the screen for the
            // reason the screen's own comment gives: readiness is a fact about
            // what the runner has actually done, and a screen handed only a
            // plan would have to fall back on the profile, which ages.
            readiness: assessReadiness(
              plan.profile,
              _runLog,
              now: DateTime.now(),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the Plan tab says when a week it was asked to open cannot be read.
///
/// The plan itself is fine (it is on screen), so this says that, and that
/// trying again is worth it: a store read that failed once usually does not
/// fail twice.
const String kWeekUnopenedMessage =
    'That week could not be opened. Your plan is still saved, so try again '
    'in a moment.';
