import 'dart:async';

import 'package:flutter/rendering.dart' show RenderOffstage;
import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/sign_in_screen.dart';
import '../../coaching/data/adaptation_service.dart';
import '../../coaching/data/brief_training.dart';
import '../../coaching/data/coach_client.dart';
import '../../coaching/data/coach_lookup_reader.dart';
import '../../coaching/data/coach_memory_repository.dart';
import '../../coaching/data/coach_memory_store.dart';
import '../../coaching/domain/coach_memory.dart';
import '../../coaching/data/plan_client.dart';
import '../../coaching/data/plan_repository.dart';
import '../../coaching/data/plan_service.dart';
import '../../coaching/data/plan_store.dart';
import '../../coaching/data/screen_words_client.dart';
import '../../coaching/data/screen_words_keeper.dart';
import '../../coaching/data/screen_words_store.dart';
import '../../coaching/data/entitlement_repository.dart';
import '../../coaching/data/purchase_client.dart';
import '../../coaching/data/ai_consent_factory.dart';
import '../../coaching/domain/ai_consent.dart';
import '../../coaching/presentation/ai_consent_sheet.dart';
import '../../legal/data/account_deletion_service.dart';
import '../../legal/data/disclaimer_store_factory.dart';
import '../../legal/domain/disclaimer_store.dart';

import '../../coaching/domain/coach_access.dart';
import '../../coaching/domain/coach_brief.dart';
import '../../coaching/domain/coach_lookup.dart';
import '../../coaching/domain/coach_lookup_answers.dart' show keepsWhatWasSet;
import '../../coaching/domain/coach_note.dart';
import '../../coaching/domain/coach_off.dart';
import '../../coaching/domain/coach_subscription.dart';
import '../../coaching/domain/prescribed_distance.dart' show fulfils;
import '../../coaching/domain/screen_prose.dart';
import '../../coaching/domain/screen_words.dart';
import '../../coaching/domain/training_prose.dart' show runsOn;
import '../../coaching/domain/plan_shape.dart';
import '../../coaching/domain/race_day.dart';
import '../../coaching/domain/race_finish.dart';
import '../../coaching/domain/training_history.dart';
import '../../coaching/domain/week_progress.dart';
import '../../coaching/domain/goal_draft.dart';
import '../../coaching/domain/plan_history.dart';
import 'home_tab.dart';
import 'home_last_run.dart';
import 'keyboard_watch.dart';
import 'plan_tab.dart';
import '../../coaching/presentation/session_labels.dart';
import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/runner_profile.dart';
import '../../coaching/domain/stored_plan.dart';
import '../../coaching/domain/training_plan.dart';
import '../../coaching/domain/training_standing.dart';
import '../../profile/domain/runner_stats.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../settings/domain/unit_settings.dart';
import '../../coaching/presentation/adjust_reasons_sheet.dart';
import '../../coaching/presentation/chat_controller.dart';
import '../../coaching/presentation/chat_entry.dart';
import '../../coaching/presentation/coach_gate_sheet.dart';
import '../../coaching/presentation/coach_tab.dart';
import '../../coaching/presentation/plan_coach_line.dart';
import '../../coaching/presentation/plan_finish_screen.dart';
import '../../coaching/presentation/purchase_screen.dart';
import '../../coaching/presentation/race_result_sheet.dart';
import '../../coaching/presentation/week_adjust_sheet.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../recording/domain/run_recorder.dart';
import '../../recording/data/live_readout_recorder.dart';
import '../../recording/domain/live_readout.dart';
import '../../health/domain/run_workout.dart';
import '../../recording/domain/run_summary.dart';
import '../../recording/presentation/finished_feel.dart';
import '../../recording/presentation/finished_review.dart';
import '../../recording/presentation/recording_screen.dart';
import '../../history/domain/run_writer.dart';
import '../../history/domain/run_draft.dart';
import '../../settings/domain/account_backup.dart';
import '../../settings/domain/backup_consent.dart';
import '../../settings/domain/backup_health.dart';
import 'package:mgk_auth/mgk_auth.dart';
import '../../profile/domain/backup_state.dart';
import '../../settings/presentation/backup_consent_prompt.dart';
import '../../onboarding/domain/intro_store.dart';
import '../../onboarding/domain/walkthrough_script.dart';
import '../../onboarding/presentation/walkthrough.dart';
import '../../history/presentation/run_form_screen.dart';
import '../../history/presentation/run_tile.dart' show shortRunDate;
import '../../settings/data/backup_eraser.dart';
import '../../recording/presentation/run_start_screen.dart';
import '../../recording/domain/run_race.dart';
import '../../recording/presentation/run_summary_screen.dart';
import '../../voice/domain/cue_words.dart';
import '../../voice/domain/run_speaker.dart';
import '../../voice/domain/voice_setting.dart';
import '../../voice/presentation/cue_voice.dart';

part 'shell/access.dart';
part 'shell/backup.dart';
part 'shell/base.dart';
part 'shell/coach.dart';
part 'shell/coach_proposals.dart';
part 'shell/plan.dart';
part 'shell/profile.dart';
part 'shell/runs.dart';
part 'shell/today.dart';
part 'shell/tour.dart';
part 'shell/words.dart';

/// The shell's tabs, by name rather than by number: a re-order would otherwise
/// silently send a runner to the wrong page.
abstract final class HomeTabs {
  static const int today = 0;
  static const int plan = 1;
  static const int coach = 2;
  static const int you = 3;
}

/// The authenticated app: the Today, Plan, Coach and You tabs.
///
/// The recorder, history data, coach and plan storage are **injected** so the
/// real Drift + geolocator + Supabase stack lives only in the iOS build (see
/// lib/main.dart), while the preview and tests pass fakes. A null
/// [recorderFactory] disables recording; a null [historySource] yields an empty
/// training log; a null [planStore] keeps the plan in memory for the session.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.auth = const AuthRepository(),
    this.recorderFactory,
    this.startLocator,
    this.liveReadout,
    this.workoutWarmUp,
    this.speaker,
    this.voiceSetting,
    this.historySource,
    this.coach,
    this.chatClient,
    this.planClient,
    this.planStore,
    this.planBackup,
    this.memoryStore,
    this.memoryMirror,
    this.screenWords,
    this.screenWordsStore,
    this.screenWordsOpen = kScreenWordsOpen,
    this.unitSettings,
    this.runEditor,
    this.restore,
    this.consentStore,
    this.backupHealth,
    this.eraser,
    this.initialTab = HomeTabs.today,
    this.justSignedUp = false,
    this.access,
    this.entitlements,
    this.purchases,
    this.runnerName,
    this.introStore,
    this.localData,
    this.aiConsent,
    this.disclaimer,
    this.walkthroughOnOpen = false,
    this.onWalkthroughEnded,
    this.walkthroughFrom = TourStep.today,
    this.now = DateTime.now,
  });

  final AuthRepository auth;

  /// Creates a fresh recorder for a new run.
  final RunRecorder Function()? recorderFactory;

  /// Where the runner is, as the start screen asks it. Null uses the phone's
  /// own answer; a plate or a test passes a fixed one, having no phone.
  final StartLocator? startLocator;

  /// Where a run's distance, time and pace are shown while the phone is
  /// locked. Null shows them nowhere but the in-run screen, which is what a
  /// test and the preview want.
  final LiveRunReadout? liveReadout;

  /// Readies the workout that measures heart rate beside a run. Null does
  /// without, as on Android.
  final WorkoutWarmUp? workoutWarmUp;

  /// The phone's voice, for cues during a run. Null hides the choice, as in a
  /// test and the preview.
  final RunSpeaker? speaker;

  /// Whether the runner has turned the cues on. Null keeps the answer for the
  /// session.
  final VoiceSetting? voiceSetting;

  /// Loads the runs shown in History.
  final Future<List<RunSummary>> Function()? historySource;

  /// Adds and corrects runs. Null hides both affordances, which is the right
  /// behaviour for a build with no on-device database rather than an error —
  /// the log still reads, it just cannot be written to.
  final RunWriter? runEditor;

  /// Pulls anything this device is missing before the first load, so a
  /// reinstalled phone paints its own data rather than an empty log.
  final DataRestore? restore;

  /// Where the backup answer lives. Null skips the prompt, which is what the
  /// preview harness and tests want.
  final BackupConsentStore? consentStore;

  /// The local record of what the backup last did.
  ///
  /// **Threaded now, and `main.dart` used to say why it was not.** Its comment
  /// read: "Nothing else reads it here — it is for Settings… threading it
  /// through the shell would mean four widgets holding a dependency only the
  /// last of them uses." True until Profile grew a line about where the
  /// runner's training actually is, which is the question the record answers.
  final BackupHealthStore? backupHealth;

  /// Erases what is already on the server when backup is switched off.
  ///
  /// **Was declared on `SettingsScreen` and never passed.** The switch
  /// therefore stopped future uploads and deleted nothing, while the
  /// published privacy policy said withdrawal "deletes what is already
  /// there" -- a false statement about a UK GDPR right, on special-category
  /// data. Found by the build 12 field test, 2026-09-04.
  final BackupErasure? eraser;

  /// The coach for onboarding. Null hides the Plan tab's build-a-plan action
  /// (e.g. a build with no backend).
  final CoachClient? coach;

  /// The coach for the open conversation. Defaults to [coach] when the injected
  /// coach also speaks the chat surface — [CoachService] does, and so does the
  /// preview's fake, so one injected coach lights up both. Exists as its own
  /// parameter so a test can drive the conversation without also standing up an
  /// intake double.
  final CoachChatClient? chatClient;

  /// The plan client for week adaptation. Null hides the week's "Adjust" action.
  final PlanClient? planClient;

  /// Where the plan is persisted. The real app injects the on-device database
  /// ([DriftPlanStore]); null falls back to an in-memory store, which keeps the
  /// plan for the session but not across launches.
  final PlanStore? planStore;

  /// Optional off-device mirror of the plan. Best-effort only — the plan is
  /// owned by [planStore] (CLAUDE.md rule 1).
  final PlanBackup? planBackup;

  /// Where the coach's memory lives — the transcript and the rolling summary.
  /// The real app injects the on-device database; null falls back to memory for
  /// the session, which is what the preview and widget tests want.
  final CoachMemoryStore? memoryStore;

  /// Optional off-device mirror of that memory. Best-effort only, exactly like
  /// [planBackup]: the coach's memory is owned by the device.
  final CoachMemoryMirror? memoryMirror;

  /// Writes the few words the coach has on the app's own screens. Null, and
  /// without [screenWordsStore] too, those screens say what the app says.
  final ScreenWordsClient? screenWords;

  /// Where those words are kept, on this phone only.
  final ScreenWordsStore? screenWordsStore;

  /// [kScreenWordsOpen], which a test opens to try them.
  @visibleForTesting
  final bool screenWordsOpen;

  /// Where the display unit is read and written. Null keeps it in memory for
  /// the session, which is what the preview and widget tests want.
  final UnitSettings? unitSettings;

  /// Which tab to open on. Exists so the preview harness can address a tab by
  /// URL — Playwright cannot reliably tap Flutter's canvas to switch tabs.
  /// The tier to draw with, when a caller wants to pin it.
  ///
  /// Left null in the app, where [entitlements] resolves it from
  /// `core.entitlements` on launch. Passed by tests and the plate board, which
  /// need a tier without a Supabase session behind them.
  final CoachAccess? access;

  /// Where the drawn tier comes from, and **not** where it is enforced — the
  /// Edge Function refuses an unentitled request regardless (ADR-0030). This
  /// exists so a runner is told the coach is part of the subscription instead
  /// of tapping into a sheet that then fails.
  ///
  /// Null falls back to [access], and then to [CoachAccess.free].
  final EntitlementRepository? entitlements;

  /// Presents and performs a purchase. Null in a build with no RevenueCat key,
  /// which leaves the coach gate a statement rather than a shop.
  ///
  /// Deliberately separate from [entitlements]: this one asks for money, that
  /// one asks the server what was bought, and only the second is ever believed
  /// ([ADR-0030](../../../../docs/decisions/0030-the-coach-is-the-paid-half.md)).
  final PurchaseClient? purchases;

  /// What the coach calls this runner.
  ///
  /// Passed in rather than read off [auth], because the name no longer
  /// necessarily lives on an account: the intro asks for it and the app does
  /// not make an account at all until one buys something, so for a new runner
  /// it lives in `IntroStore`. Null falls back to the profile, which is right
  /// for anybody signed in.
  final String? runnerName;

  /// Where that name is kept when there is no account to keep it on.
  ///
  /// Here so **Settings can change it**. The name row wrote to auth metadata
  /// and nowhere else, which meant that for the ordinary new runner - no
  /// account - it displayed nothing and saved nothing: the one thing the intro
  /// gathers was uneditable by exactly the people who had just given it.
  ///
  /// Null keeps the edit in memory for the session, which is what the preview
  /// harness and widget tests want.
  final IntroStore? introStore;

  /// Whether the signed-in runner has agreed to their training going to the AI
  /// provider. Asked at every way into the coach, after the account and before
  /// the price.
  ///
  /// **Null is the real store, not a pass.** A null backup store skips its
  /// prompt, because a skipped prompt uploads nothing; skipping this one would
  /// send health data nobody agreed to send. A test that wants the coach open
  /// says so by passing `InMemoryAiConsentStore.granted()`.
  final AiConsentStore? aiConsent;

  /// Where the medical-disclaimer acknowledgement is kept, shared with the plan
  /// flow so a disclaimer accepted at the coach's door is not asked again one
  /// screen later. Null is the platform store.
  final DisclaimerStore? disclaimer;

  /// One of [HomeTabs].
  final int initialTab;

  /// Whose training is on this phone. The restore and the backfill wait on its
  /// answer for whoever is signed in, and do nothing if the training belongs
  /// to another account -- `AuthGate` is asking them what to do about it.
  /// Null skips the check, which is what the preview harness and tests that
  /// are not about it want.
  final LocalDataGuard? localData;

  /// True when this shell was reached by **creating an account** rather than by
  /// signing back into one.
  ///
  /// It no longer sends anybody into the plan flow. A new runner lands on Home
  /// with a working run tracker, and a plan is something they go and ask for
  /// (ADR-0019). What this still decides is that there is nothing on the server
  /// worth restoring, because the account was made seconds ago.
  ///
  /// **Read from the account since 1.0.2** (ADR-0047): `AuthGate` passes
  /// `AuthRepository.accountIsNew` for a sign-in it watched happen, by any way
  /// in. It used to be what the sign-in screen said the runner meant to do.
  final bool justSignedUp;

  /// Opens with the tour playing over the shell (ADR-0050): what the intro
  /// leads to on the *Get started* path, and nowhere else. Read once, when
  /// the shell is built; afterwards Settings' *Show me around* plays it again.
  final bool walkthroughOnOpen;

  /// Told when a tour ends, by *Done*, *Skip* or back.
  final VoidCallback? onWalkthroughEnded;

  /// The step [walkthroughOnOpen] starts at. The top in the app; a later one
  /// for the plates, which show one step each.
  @visibleForTesting
  final TourStep walkthroughFrom;

  /// The shell's clock: the day Today is worked out for, and the one the
  /// coach's brief and its lines on the screens are written by. A test sets
  /// its own.
  final DateTime Function() now;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends _ShellBase
    with
        WidgetsBindingObserver,
        _ShellTour,
        _ShellAccess,
        _ShellCoach,
        _ShellCoachProposals,
        _ShellBackup,
        _ShellWords,
        _ShellRuns,
        _ShellToday,
        _ShellPlan,
        _ShellProfile {
  /// Watches for a sign-in that happens while this shell stays mounted.
  StreamSubscription<AuthChange>? _authWatch;

  /// Who the last handled `signedIn` was for, so gotrue re-announcing the
  /// session already in hand is not mistaken for somebody arriving.
  String? _lastAuthUserId;

  @override
  void initState() {
    super.initState();
    // Watched for the coach's session boundary, and only for that: a
    // conversation that has been left alone for longer than the window is over,
    // whether the app was killed in between or merely put down. See ADR-0025.
    WidgetsBinding.instance.addObserver(this);
    // Best-effort: ensure the shared profile row exists (covers a restored
    // session, not just a fresh sign-in).
    unawaited(widget.auth.ensureProfile());
    // And the name Run kept under `name` copied to `display_name`, once,
    // before a Google sign-in can write over it (ADR-0047). A restored
    // session is the ordinary case: everybody updating to 1.0.2 is signed in.
    unawaited(widget.auth.keepNameBestEffort());
    unawaited(_loadUnit());
    unawaited(_loadSpokenCues());
    if (_index == HomeTabs.you) unawaited(_loadBackupState());
    unawaited(_restoreThenLoad());
    if (widget.walkthroughOnOpen) {
      // After the first frame, when the tabs it points at have been laid out.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _startTour(from: widget.walkthroughFrom),
      );
    }

    unawaited(_resolveAccess());
    unawaited(_identifyForPurchases());
    // **Signing in does not rebuild this shell.** `_ensureAccount` and the
    // Settings row both push a route over a shell that stays mounted, and
    // `AuthGate` returns `_shell(auth)` from both branches at the same position
    // so Flutter reuses the element -- `initState` never runs again. Three
    // things depended on it and all three were wrong afterwards: the tier
    // stayed `free` for somebody who had just signed in as a subscriber (which
    // is why build 12 needed a relaunch before the coach appeared), RevenueCat
    // stayed on an anonymous id so a purchase could not be attributed, and the
    // restore never ran. Re-running them on the auth stream is what makes
    // signing in mid-session mean anything.
    //
    // **Reacted to by identity, not by event.** Seeded here so the
    // `initialSession` that arrives moments from now for the person already
    // signed in is recognised as the one `initState` has just handled, rather
    // than as news. Two *different* people signing in must both restore; the
    // same one arriving twice must not, and on build 13 it did -- repeatedly,
    // because a token refresh also announced itself as a change.
    _lastAuthUserId = widget.auth.currentUserId;
    // Whoever left without this shell to see it.
    unawaited(_words?.forgetOthers() ?? Future<void>.value());
    _authWatch = widget.auth.authChanges().listen((change) {
      final String? id = widget.auth.currentUserId;
      switch (change) {
        case AuthChange.signedIn:
          if (id != null && id == _lastAuthUserId) return;
          _lastAuthUserId = id;
          _wordsAccountChanged();
          unawaited(_coachAccountChanged());
          unawaited(_refreshAccess());
          unawaited(_identifyForPurchases());
          // A returning account signing in on this phone may still have its
          // name only under the old key; see `keepNameBestEffort`.
          unawaited(widget.auth.keepNameBestEffort());
          // Signing in is the moment a restore becomes possible: before it
          // there is no user to attribute rows to, and the runner's history is
          // sitting on the server behind an id the app did not have.
          //
          // **Without asking.** Every mid-session sign-in arrives out of a flow
          // that has already settled consent -- the Home prompt asks and then
          // fetches the account, and the Settings switch writes the answer
          // itself. Asking again here puts a second dialog on top of the first
          // and steals the answer to it, which is what happened the moment this
          // listener was added: the prompt's grant was still unwritten, so
          // `needsAsking` was true and the runner met the same question twice.
          unawaited(_restoreThenLoad(askConsent: false));
        case AuthChange.signedOut:
          _lastAuthUserId = null;
          _wordsAccountChanged();
          unawaited(_coachAccountChanged());
          // Drops to free. Nothing to restore and nobody to identify.
          unawaited(_refreshAccess());
        case AuthChange.userUpdated:
          // A rename, which the gate above re-reads, or an answer about the
          // coach that was given on another phone.
          _wordsDue();
      }
    });

    final client = _chatClient;
    if (client != null) {
      _chat = ChatController(
        client: client,
        brief: _writeCoachBrief,
        onAdaptRequest: _proposeFromChat,
        onApplyRevision: _applyRevision,
        onLogRunRequest: _proposeRunFromChat,
        onEditRunRequest: _proposeEditFromChat,
        onSetGoalRequest: _proposeGoalFromChat,
        onApplyRun: _applyRun,
        onApplyGoal: _applyGoal,
        memory: _memory,
        summariser: _summariser,
        maySummarise: _aiConsent.isGranted,
        lookUp: _answerLookup,
      );
      // Picks a conversation back up only if it is still open — within the
      // session window. A launch after longer than that opens on nothing, and
      // what was said is under Previous conversations rather than in front of
      // the model as though it were this morning.
      unawaited(_chat!.restore());
      if (_index == HomeTabs.coach) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_enterCoach()),
        );
      }
    }
  }

  @override
  void _selectTab(int tab) {
    final from = _index;
    setState(() => _index = tab);
    // Refreshed on arrival rather than held current: the record changes
    // underneath this screen every time a run is pushed.
    if (tab == HomeTabs.you) unawaited(_loadBackupState());
    if (from == HomeTabs.coach && tab != HomeTabs.coach) _leaveCoach();
    if (tab == HomeTabs.coach) unawaited(_enterCoach());
    _wordsDue();
  }

  @override
  void didUpdateWidget(HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The gate above re-reads the name whenever auth changes, so a rename that
    // *did* travel through an account arrives this way. Adopted only when it
    // actually changed, so a rebuild for any other reason cannot undo an edit
    // this shell is holding for a runner who has no account to carry it.
    if (widget.runnerName != oldWidget.runnerName) {
      _runnerName = widget.runnerName ?? widget.auth.currentName;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Resumed only. The gap is what decides, not the fact of having been away:
    // a runner who checks a notification and comes straight back keeps their
    // conversation, and one who comes back after the school run does not.
    if (state != AppLifecycleState.resumed) return;
    unawaited(_chat?.endStaleConversation() ?? Future<bool>.value(false));

    // **The tier is re-read on resume, and this is D14.**
    //
    // It used to be a launch-time snapshot: resolved once in `initState`, and
    // otherwise only after an auth event or a purchase. So a subscription that
    // lapsed, was refunded or was revoked kept working until the app was killed
    // — and on the build 13 sheet that showed up as the coach opening for a
    // free account, because the entitlement row had been deleted while the
    // shell stayed mounted. A tier the server has withdrawn is not something to
    // keep drawing with.
    //
    // Through [_resolveAccess] rather than [_refreshAccess], so a caller that
    // pinned a tier deliberately still wins.
    //
    // **Not throttled on a clock, deliberately.** Android hands `resumed` back
    // for something as small as a notification-shade pull, so a time window was
    // the obvious guard — and the only thing it buys is a saved round trip on
    // one indexed row, against the risk of drawing a tier the server has
    // already withdrawn. Staleness is the defect being fixed here; erring
    // toward freshness is the whole point. Single-flight instead, so a burst of
    // resumes coalesces into one read rather than stacking.
    //
    // **The log is deliberately not refreshed here.** `_refreshHome` offers
    // backup, so doing that on resume would put the consent dialog on screen
    // every time the app came back.
    unawaited(_resolveAccess());
    // Backup may have been turned off on another phone meanwhile.
    unawaited(_checkBackupAnswer());
    // Yesterday's line is not today's.
    if (_wordsAreOld) {
      unawaited(_refreshHome());
    } else {
      _wordsDue();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authWatch?.cancel());
    _tour?.dispose();
    _coachDraft.dispose();
    _chat?.dispose();
    _plans.dispose();
    _memory.accountChanged();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // One fold over the log for the whole shell. Home's tiles and Profile's
    // lifetime card are the same figures at two depths, and deriving them twice
    // is how they end up disagreeing.
    final stats = RunnerStats.from(_allRuns);

    // Back, while the tour is over the shell, is its Skip: the shell is the
    // first route, so back would otherwise leave the app from the middle of
    // it.
    return PopScope<Object?>(
      canPop: _tour == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _tour?.skip();
      },
      child: WalkthroughScope(
        targets: _tourTargets,
        child: KeyboardWatch(child: _scaffold(context, stats)),
      ),
    );
  }

  Widget _scaffold(BuildContext context, RunnerStats stats) {
    return Scaffold(
      body: Stack(
        children: <Widget>[
          // **No bottom reserve injected here.** The shell once added fake
          // `MediaQuery` bottom padding around this stack, and on Plan it cut
          // the last card in half above a black band (IMG_4700). Each tab pads
          // the foot of its own scroll instead (ADR-0033).
          //
          // A `TabStack`, which is an `IndexedStack` that moves: every tab is
          // still built and kept, so a scroll position and a half-written
          // message survive leaving the tab, and a change of tab slides and
          // fades rather than cutting.
          TabStack(
            index: _index,
            children: <Widget>[
              _buildHomeTab(context, stats),
              _buildPlanTab(),
              _buildCoachTab(),
              _buildProfileTab(stats),
            ],
          ),
          // **Floating, not `Scaffold.bottomNavigationBar`** (ADR-0033).
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ShellTabs(
              selectedIndex: _index,
              onSelected: _selectTab,
              hasCoach: _chat != null,
              coachUnread: _coachUnread,
            ),
          ),
        ],
      ),
    );
  }
}

/// The four tabs, and the ground they stand on.
///
/// Public so a plate of one tab can be drawn on a fixed day under the shell's
/// own tabs, and not a copy of them.
class ShellTabs extends StatelessWidget {
  const ShellTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.hasCoach,
    required this.coachUnread,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// False in a build with no coach behind it, where the tour has nothing to
  /// introduce.
  final bool hasCoach;

  /// The coach has noticed something the runner has not been shown.
  final bool coachUnread;

  /// How far above the tabs a page starts to fade.
  static const double _fade = 28;

  /// The same over Today, whose first screen ends this far above them.
  static const double _fadeToday = 18;

  @override
  Widget build(BuildContext context) {
    // The keyboard takes the tabs' place. Riding up with it, they would sit
    // between the keyboard and the message being written.
    if (KeyboardWatch.isUp(context)) return const SizedBox.shrink();

    final bar = IconTabBar(
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      // A dot beside the icon, and "New" after the name for a screen reader:
      // a changed icon alone was shown and never said.
      unread: <int>{if (coachUnread) HomeTabs.coach},
      destinations: <NavPillDestination>[
        const NavPillDestination(
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_outlined,
          label: 'Today',
        ),
        const NavPillDestination(
          icon: Icons.calendar_month_outlined,
          selectedIcon: Icons.calendar_month_outlined,
          label: 'Plan',
          walkthroughId: TourSpot.planTab,
        ),
        NavPillDestination(
          icon: Icons.forum_outlined,
          selectedIcon: Icons.forum_outlined,
          label: 'Coach',
          walkthroughId: hasCoach ? TourSpot.coach : null,
        ),
        const NavPillDestination(
          icon: Icons.person_outline,
          selectedIcon: Icons.person_outline,
          label: 'You',
          walkthroughId: TourSpot.profileTab,
        ),
      ],
    );
    // The coach's page ends above the tabs and stands on its own ground.
    if (selectedIndex == HomeTabs.coach) return bar;

    // The other pages scroll behind the tabs, which have nothing of their own
    // behind them, so the page fades out before it reaches them, into the
    // ground it stands on.
    final bool today = selectedIndex == HomeTabs.today;
    final Color ground = switch (selectedIndex) {
      HomeTabs.today => AppColors.groundPhoto,
      HomeTabs.plan || HomeTabs.you => AppColors.ground,
      _ => AppColors.bg,
    };
    final double fade = today ? _fadeToday : _fade;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[ground.withValues(alpha: 0), ground, ground],
                  stops: <double>[
                    0,
                    fade / (fade + IconTabBar.heightOf(context)),
                    1,
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: fade),
          child: bar,
        ),
      ],
    );
  }
}
