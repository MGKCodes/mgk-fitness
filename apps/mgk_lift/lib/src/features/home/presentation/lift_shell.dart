import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mgk_auth/mgk_auth.dart' show LocalDataGuard;
import 'package:mgk_ui/mgk_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../design/confirm_sheet.dart';
import '../../../design/lift_theme.dart';
import '../../auth/domain/account.dart';
import '../../auth/presentation/sign_in_screen.dart';
import '../../coaching/domain/ai_consent.dart';
import '../../coaching/domain/coach.dart';
import '../../coaching/domain/coach_note.dart';
import '../../coaching/domain/coach_questions.dart';
import '../../coaching/domain/consent_gate.dart';
import '../../entitlement/domain/entitlement.dart';
import '../../purchases/domain/manage_subscription.dart';
import '../../purchases/domain/purchases.dart';
import '../../purchases/presentation/sales_screen.dart';
import '../../coaching/domain/coach_memory.dart';
import '../../coaching/presentation/ai_consent_sheet.dart';
import '../../coaching/presentation/coach_door.dart';
import '../../coaching/presentation/coach_screen.dart';
import '../../coaching/presentation/coach_sheet.dart';
import '../../coaching/presentation/plan_surface.dart';
import '../../health/domain/health_access.dart';
import '../../legal/domain/account_deleter.dart';
import '../../legal/domain/disclaimer_store.dart';
import '../../legal/presentation/medical_disclaimer_screen.dart';
import '../../onboarding/domain/walkthrough_script.dart';
import '../../onboarding/domain/walkthrough_spot.dart';
import '../../onboarding/presentation/walkthrough.dart';
import '../../settings/domain/coach_preference.dart';
import '../../planning/domain/intake_flow.dart';
import '../../planning/domain/moved_day.dart';
import '../../planning/domain/plan_intake.dart';
import '../../planning/domain/plan_builder.dart';
import '../../planning/domain/session_prescription.dart';
import '../../planning/domain/coach_planner.dart';
import '../../planning/domain/plan_template.dart';
import '../../planning/domain/slot_history.dart';
import '../../planning/domain/standing_plan.dart';
import '../../planning/domain/standing_plan_store.dart';
import '../../planning/domain/week_of_workouts.dart';
import '../../planning/domain/routine_week.dart';
import '../../planning/presentation/plan_intake_screen.dart';
import '../../planning/presentation/plan_options_screen.dart';
import '../../planning/presentation/swap_sheet.dart';
import '../../planning/presentation/week_editor_screen.dart';
import '../../profile/presentation/profile_surface.dart';
import '../../settings/domain/unit_preferences.dart';
import '../../photos/domain/photo_backup.dart';
import '../../photos/domain/progress_photo.dart';
import '../../photos/presentation/photos_surface.dart';
import '../../settings/presentation/account_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../sync/domain/sync_status.dart';
import '../../sync/presentation/backup_messages.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../../stats/domain/session_history.dart';
import '../../stats/presentation/exercise_stats_screen.dart';
import '../../stats/presentation/history_screen.dart';
import '../../tracking/domain/rest_alerts.dart';
import '../../tracking/domain/rest_lengths.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/domain/session_recorder.dart';
import '../../tracking/domain/workout_library.dart';
import '../../tracking/presentation/active_session_screen.dart';
import '../../tracking/presentation/session_summary_screen.dart';
import '../../tracking/presentation/track_controller.dart';
import '../../tracking/presentation/track_surface.dart';
import '../../tracking/presentation/workout_editor_screen.dart';
import '../../tracking/data/exercise_lookup.dart';
import '../../tracking/presentation/workout_library_screen.dart';
import '../domain/lift_tab.dart';

/// The app: Today, Plan, Coach and You (decision 0013).
///
/// Deliberately the same shape as `mgk_run`'s `HomeShell`, because the two apps
/// are one product rather than two apps sharing a palette:
///
///   Today  now     the session you are in, or the one you are about to do
///   Plan   ahead   what you are working toward
///   Coach          the conversation, or the door to it
///   You    behind  the log, progress photos, settings
///
/// **The coach is a tab, and was a mark floating over the other three.** It is
/// still one tap from anywhere: a line from the coach on Today opens the tab
/// with its question asked. Only from a screen pushed over the shell, where
/// the tabs are covered, does it come up as a sheet. See [_LiftShellState._openCoach].
///
/// Everything is injected. The real Drift + Supabase stack is wired only in
/// `main.dart`, so tests and previews pass fakes and this file stays free of
/// both.
class LiftShell extends StatefulWidget {
  const LiftShell({
    super.key,
    this.recorder,
    this.editorFor,
    this.library,
    this.units,
    this.history,
    this.coach,
    this.transcript,
    this.coachMemory,
    this.coachPreference,
    this.aiConsent,
    this.disclaimers,
    this.deleter,
    this.planner,
    this.plans,
    this.movedDays,
    this.isEntitled = false,
    this.entitlements,
    this.purchases,
    this.hasCoachNote = false,
    this.photos,
    this.photoSource,
    this.photoBackup,
    this.sync,
    this.auth,
    this.localData,
    this.restAlerts,
    this.restLengths,
    this.health,
    this.initialTab = LiftTab.today,
    this.today,
    this.clock = DateTime.now,
    this.walkthroughOnOpen = false,
    this.onWalkthroughEnded,
    this.walkthroughFrom = WalkthroughStep.today,
  });

  /// Opens with the walkthrough playing over the shell (ADR-0006): what
  /// *Get started* on the welcome leads to. Read once, when the shell is
  /// built; afterwards Settings' *Show me around* plays it again.
  final bool walkthroughOnOpen;

  /// Told when a walkthrough ends, by *Start training*, *Skip* or back,
  /// whichever started it. The gate records that this phone has met it.
  final VoidCallback? onWalkthroughEnded;

  /// The step [walkthroughOnOpen] starts at. The top in the app; a later one
  /// for the preview harness and the plates, which show one step each.
  @visibleForTesting
  final WalkthroughStep walkthroughFrom;

  /// What the three surfaces should treat as today. Null is the wall clock,
  /// which is what the app wants and what every caller but one passes.
  ///
  /// The exception is the preview harness, and it is not a small one: all three
  /// surfaces already took a date for exactly this reason, and the shell was the
  /// one link in the chain that did not pass it on. That made every shell
  /// screenshot drift with the day it was taken — a plan that has something for
  /// today on Thursday and nothing on Saturday — so the harness rendered the
  /// surfaces bare to keep them still, and lost the nav bar doing it. One
  /// parameter buys it back.
  final DateTime? today;

  /// What the time is, for how long the Coach tab has been left. Only a test
  /// that needs half an hour to pass gives another.
  @visibleForTesting
  final DateTime Function() clock;

  /// Owns a session while it is happening. **Null disables starting one**,
  /// which is the right behaviour for a build with no on-device database — the
  /// app still runs and the action reads as unavailable rather than erroring.
  final SessionRecorder? recorder;

  /// A recorder aimed at one finished session, for fixing it afterwards.
  /// **Null hides Edit** on a past session — a build with no database.
  final SessionRecorder Function(String workoutId)? editorFor;

  /// The lifter's saved workouts, which a session's empty state offers and a
  /// finished session can be added to. **Null hides both**, which is the right
  /// behaviour for a build with no on-device database — the same rule
  /// [recorder] follows, and for the same reason: the two are stored in the
  /// same three tables.
  final WorkoutLibrary? library;

  /// Where the lifter's chosen units come from. Null keeps them for the session
  /// at the defaults, which is what tests and previews want.
  final UnitPreferencesStore? units;

  /// The finished sessions Profile reports on. Null reads as an empty log,
  /// which is a real state (a new account) rather than an error.
  final SessionHistory? history;

  /// The conversation. **Null leaves the Coach tab out entirely** rather than
  /// showing one that cannot open anything.
  final CoachService? coach;

  /// What was said before, so opening the coach resumes rather than restarts.
  /// Null is a build that can talk but not remember out loud — a preview, or a
  /// session with no server — and the screen falls back to its empty state.
  final CoachTranscript? transcript;

  /// What the coach remembers, for Settings to show and clear. Separate from
  /// [coach] because it needs neither the Edge Function nor an entitlement:
  /// somebody who has stopped paying should still be able to read what was
  /// stored about them and delete it.
  final CoachMemoryStore? coachMemory;

  /// Whether the lifter wants the coach at all, and where that is kept.
  ///
  /// Null hides the switch and leaves the coach on, which is what a build
  /// with no store wired up should do: a switch that cannot persist an answer
  /// is worse than none. The consent itself is [aiConsent].
  final CoachPreferenceStore? coachPreference;

  /// Whether the signed-in lifter has agreed to their training going to the
  /// AI provider, kept on the account (issue #10). Asked before the coach,
  /// the planner or a swap sends anything; see [ConsentGatedCoach].
  ///
  /// Null asks nothing, which is what the widget tests and the preview want:
  /// they are not about consent, and their coaches are fakes that send
  /// nothing. The app always passes one, and the same one its coach clients
  /// check before every request.
  final AiConsentStore? aiConsent;

  /// Whether this phone has accepted the medical disclaimer, which is asked
  /// once before the coach answers anything or builds a plan (5 October 2026,
  /// as Run's coach asks it). Null asks nothing: the widget tests and the
  /// preview, which are not about the disclaimer. The app always passes one.
  final DisclaimerStore? disclaimers;

  /// Erases the account. Null hides the deletion row — a build with no
  /// server cannot delete anything, and offering to would be a button that
  /// fails at the moment somebody most needs it to work.
  final AccountDeleter? deleter;

  /// Builds and adapts plans. Null hides the entry point rather than showing
  /// one that cannot work — the same rule every other optional dependency here
  /// follows.
  final CoachPlanner? planner;

  /// Where the block lives between sessions.
  final StandingPlanStore? plans;

  /// Whether this account has the paid tier for Lift.
  ///
  /// Read from `core.entitlements`, which is client-read-only - the server
  /// decides, and the edge function checks again before spending anything. This
  /// only decides what the app *shows*: Plan was hardcoded to the sales pitch,
  /// so somebody who had just paid still saw the offer.
  final bool isEntitled;

  /// Where the live answer comes from. **Null keeps [isEntitled] as given**,
  /// which is what the preview and the widget tests rely on — they state the
  /// tier they want to render rather than standing up a server to be told it.
  ///
  /// Non-null makes [isEntitled] the *starting* value and this the truth after
  /// the first resolve. Production passes one; before 2026-09-02 nothing did,
  /// which is why every account in production took the `false` default no
  /// matter what `core.entitlements` said about them.
  final EntitlementGate? entitlements;

  /// The store. **Null hides every purchase affordance**, which is the honest
  /// state for a build without one — both paywalls already say so out loud
  /// rather than showing a button that does nothing.
  ///
  /// Paired with [entitlements] rather than used alone: a purchase that cannot
  /// be reconciled against `core.entitlements` is a charge with nothing to show
  /// for it, so one without the other buys nothing.
  final Purchases? purchases;

  /// The buzz for a rest that ends with the phone locked, handed to every
  /// session screen. Null keeps the timer on screen only.
  final RestAlerts? restAlerts;

  /// Each movement's remembered rest length. Null starts every rest at the
  /// session's length.
  final RestLengths? restLengths;

  /// The Health question and its row in Settings. Null is a phone with no
  /// Apple Health, which is shown neither.
  final HealthAccess? health;

  /// Whether the coach has an observation the lifter has not seen: the dot on
  /// the Coach tab, and nothing else.
  final bool hasCoachNote;

  /// Where progress photos are stored. **Null hides the entry point** rather
  /// than opening an empty screen — a build with no on-device database has
  /// nowhere to put a photo.
  final PhotoLibrary? photos;

  /// The camera. Null leaves photos readable but not addable, which is the
  /// honest state in a preview.
  final PhotoSource? photoSource;

  /// Photos to the bucket and back. Null means this build cannot upload one,
  /// which is the state with no server — and the state the screen describes
  /// rather than hides.
  ///
  /// **Run separately from [sync], and only when entitled.** A photo is
  /// megabytes over a storage API and a session is a few text rows; folding
  /// them into one call would let a stalled image upload take the training
  /// backup down with it, which is the wrong thing to sacrifice.
  final PhotoBackup? photoBackup;

  /// Backup. **Null means this build has no server**, which Settings reports as
  /// "this device only" rather than hiding the section — somebody whose
  /// training exists in one place should be told so while the phone still
  /// exists.
  final BackupService? sync;

  /// Signing in and out. **Null means this build has no account system**, which
  /// Settings reports as "this device only". Nothing in the app requires it:
  /// tracking works signed out and always will.
  final AuthService? auth;

  /// Where *Do it today* is kept: another day's session brought forward to
  /// today (R8, O4). Null keeps the choice in memory, which is what the
  /// preview and the tests want.
  final MovedDayStore? movedDays;

  /// Whose training is on this phone, and the only way to hand it to another
  /// account. **Null skips the question**, which is what the preview harness
  /// and tests that are not about it want, and what a build with no server
  /// has no need of.
  ///
  /// With it, an account that is not the phone's owner is asked to erase the
  /// training here or sign out before anything backs up — the leak Run fixed
  /// in `ab02080`, which Lift had in the same shape: backup pushes whatever is
  /// unsent into whoever signs in, and pulls theirs down beside it.
  final LocalDataGuard? localData;

  /// Which surface to open on. Exists so a preview can address a tab directly —
  /// tapping Flutter's canvas from an automation harness is unreliable.
  final LiftTab initialTab;

  @override
  State<LiftShell> createState() => _LiftShellState();
}

class _LiftShellState extends State<LiftShell> with WidgetsBindingObserver {
  /// The tab asked for. What is on screen is [_shown].
  late LiftTab _tab = widget.initialTab;

  /// Whether there is a Coach tab. **Off means absent, not inert**: with the
  /// coach switched off, or no server behind it, there are three tabs.
  bool get _hasCoach => _useCoach && widget.coach != null;

  /// The tabs on the bar, in order.
  List<LiftTab> get _tabs => <LiftTab>[
    for (final tab in LiftTab.values)
      if (tab != LiftTab.coach || _hasCoach) tab,
  ];

  /// The tab on screen: [_tab], or Today when that one has gone.
  LiftTab get _shown =>
      _tab == LiftTab.coach && !_hasCoach ? LiftTab.today : _tab;

  /// Whether the Coach tab has been opened since launch. The conversation is
  /// not built before it is, because building it reads the stored one from the
  /// server, and most launches are to log a session.
  late bool _coachOpened = widget.initialTab == LiftTab.coach;

  /// Which building of the conversation is on the Coach tab. Raised to build
  /// it again from what is stored; see [_rereadConversation].
  int _conversation = 0;

  /// When the Coach tab was last left, for [coachSessionWindow].
  DateTime? _leftCoachAt;

  /// Questions asked on other tabs, on their way to the conversation.
  final CoachQuestions _questions = CoachQuestions();

  /// What is written on the Coach tab and not sent. Held here because the
  /// conversation is built again under it; see [_rereadConversation].
  final TextEditingController _draft = TextEditingController();

  /// Whether this phone has accepted the medical disclaimer, for the Coach tab
  /// to know which of its two faces to show. With no store nothing is asked.
  late bool _disclaimed = widget.disclaimers == null;

  /// The controls the walkthrough can light, by name. Handed down from the
  /// shell, so the tabs and the surfaces register here; and to the
  /// practice session the walkthrough pushes, which is not below the shell.
  final WalkthroughTargets _walkthroughTargets = WalkthroughTargets();

  /// The walkthrough, while it is running over the shell.
  LiftWalkthrough? _walkthrough;

  /// Held at the shell rather than on a surface, because Track logs in these
  /// units and Profile reports in them — one load, so the two cannot disagree.
  UnitPreferences _units = const UnitPreferences();

  /// Whether a session is already open, so Track can offer to resume rather
  /// than to start. Refreshed whenever a session ends.

  /// The open session itself, so Track can say what they were doing rather
  /// than only that something was open.
  Session? _openSessionDetail;

  /// The finished log, held at the shell because Profile reports on it and
  /// finishing a session on Track changes it.
  List<Session> _log = const <Session>[];

  /// The same log, for screens pushed above the shell — the history list —
  /// which a `setState` here does not reach.
  final ValueNotifier<List<Session>> _logFeed = ValueNotifier<List<Session>>(
    const <Session>[],
  );

  /// When backup runs, and where it stands — read by Track's pill, the
  /// summary, the library's rows and Settings, so no two can disagree. Null
  /// is a build with no server.
  BackupScheduler? _backup;

  /// Who is signed in. Kept in step with the service rather than read on demand,
  /// so a session restored at launch or expiring mid-use both reach the UI.
  Account? _account;
  StreamSubscription<Account?>? _authSub;

  /// Whether [_account] may use the training on this phone: true to carry on,
  /// false to ask, null while it is being worked out. Only meaningful with a
  /// [LiftShell.localData] and somebody signed in.
  bool? _mayUse;

  /// Which account [_mayUse] answers for, so a slow answer about an account
  /// that has since signed out cannot land on the next one.
  String? _checkedFor;

  /// A change to the library, whichever screen made it — the summary teaching
  /// a workout included — is a checkpoint for backup. See
  /// [WorkoutLibrary.changes].
  StreamSubscription<void>? _librarySub;

  /// The live block, held at the shell because Track shows today's session and
  /// Plan shows the week — one load, so the two cannot disagree.
  ///
  /// As the store gave it, with no history on its slots. Everything that shows
  /// it reads [_planAsLifted] instead.
  StandingPlan? _plan;

  /// The lifter's saved workouts, held here because a plan's day is one of
  /// them: [_planAsLifted] reads each day's movements from this list.
  /// Reloaded whenever the library says it changed.
  List<SavedWorkout> _saved = const <SavedWorkout>[];

  /// [_plan] with each day read from the saved workout behind it, and each
  /// slot's history read off [_log] (#4): what Track and Plan show, and what
  /// a planned session is prescribed from. One call for all three, so "last
  /// time 90 kg × 5" on Plan and the 92.5 the session opens with cannot
  /// disagree, and a workout edited a moment ago is the day that shows.
  ///
  /// Kept until any of the three changes rather than worked out on every
  /// build, because it reads the whole log once per slot. Finishing a session
  /// refreshes the log, which is what moves the next one on.
  StandingPlan? get _planAsLifted {
    final plan = _plan;
    if (plan == null) return null;
    final kept = _lifted;
    if (kept != null &&
        identical(kept.from, plan) &&
        identical(kept.log, _log) &&
        identical(kept.saved, _saved)) {
      return kept.plan;
    }
    final lifted = planWithHistory(
      planWithWorkouts(plan, _saved, roleOf: _roleOf),
      _log,
    );
    _lifted = (from: plan, log: _log, saved: _saved, plan: lifted);
    return lifted;
  }

  ({
    StandingPlan from,
    List<Session> log,
    List<SavedWorkout> saved,
    StandingPlan plan,
  })?
  _lifted;

  /// What a movement is for, where a plan has to say: its muscle group.
  static String? _roleOf(String movement) =>
      _catalogue.find(movement)?.muscleGroup;

  Future<void> _refreshSaved() async {
    final library = widget.library;
    if (library == null) return;
    final saved = await library.all();
    if (!mounted) return;
    setState(() => _saved = saved);
  }

  /// When the server last gave [_plan], and whether the latest attempt to ask
  /// it failed. Plan says both, so a lifter with no signal knows the week on
  /// screen is the one saved on the phone.
  DateTime? _planCheckedAt;
  bool _planOffline = false;

  /// Which [_refreshPlan] is current. See there.
  int _planReads = 0;

  /// Another day's session, brought forward to today from Plan. Held here for
  /// the same reason as [_plan]: Track shows it and Plan marks it.
  String? _movedDay;
  late final MovedDayStore _movedDays = widget.movedDays ?? InMemoryMovedDay();
  bool _buildingPlan = false;

  /// What the lifter answered for a plan that then failed to build or save.
  ///
  /// **Kept so the next attempt does not start from nothing.** A failure used
  /// to throw every answer away, so trying again meant the whole conversation
  /// again — which, while every save was failing, was every attempt. Held for
  /// this run of the app only; a plan that does save keeps its answers in
  /// `lift.plans`.
  PlanIntake? _unbuiltIntake;

  /// Whether the coach is switched on. Held here rather than in Settings
  /// because it governs whether there is a Coach tab and whether Plan can
  /// build anything — both of which outlive the screen that flips it.
  ///
  /// Starts true and is corrected by the load. The window is a frame or two
  /// on a device that has already opted out, and it costs nothing: the tab
  /// being briefly present sends nothing, and every path that would send is
  /// behind a tap that cannot happen that fast.
  bool _useCoach = true;

  /// Whether the account holds a yes to the coach sending, for Settings to say
  /// what is happening now and the Coach tab to know whether it is open. Null
  /// until read, and with no store to read.
  bool? _coachConsented;

  /// What the paid surfaces are rendered against. Starts at whatever was passed
  /// and is corrected by the first resolve, on the same reasoning [_useCoach]
  /// gives for starting optimistic: the window is a frame or two, and nothing
  /// behind the gate can be reached inside it.
  late bool _entitled = widget.isEntitled;

  /// What the store will sell, for the paywall to price itself from. Empty
  /// until the store answers, which the tier block renders as "not known yet"
  /// rather than as a guess.
  List<PurchaseOffer> _offers = const <PurchaseOffer>[];

  @override
  void initState() {
    super.initState();
    unawaited(_loadUnits());
    unawaited(_loadCoachPreference());
    unawaited(_readDisclaimer());
    unawaited(_refreshSession());
    unawaited(_refreshLog());
    unawaited(_refreshSaved());
    _librarySub = widget.library?.changes.listen((_) {
      // A saved workout changed — saved, edited, taught at Finish, deleted.
      _backup?.checkpoint();
      // And a plan's day is one of them, so the plan changed with it.
      unawaited(_refreshSaved());
    });
    WidgetsBinding.instance.addObserver(this);
    final sync = widget.sync;
    if (sync != null) {
      _backup = BackupScheduler(run: _runBackup, pending: sync.pending);
      unawaited(_backup!.refresh());
      // Launch is a checkpoint: whatever a killed app left unsent goes now.
      // With somebody already signed in and a guard to ask, it waits for the
      // answer instead — see [_check].
      if (widget.localData == null || widget.auth?.current == null) {
        _backup!.checkpoint();
      }
    }
    unawaited(_refreshPlan());
    unawaited(_loadMovedDay());
    unawaited(_refreshEntitlement());
    unawaited(_loadOffers());
    if (widget.walkthroughOnOpen) {
      // After the first frame, when the tabs it points at have been laid out.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _startWalkthrough(from: widget.walkthroughFrom),
      );
    }

    final auth = widget.auth;
    if (auth != null) {
      _account = auth.current;
      // A session restored at launch is an account the store has to know
      // about before the first paywall, not after the first sign-in.
      if (_account case final account?) {
        unawaited(_identifyCustomer(account));
        unawaited(_check(account));
      }
      _authSub = auth.changes.listen((account) {
        if (!mounted) return;
        setState(() {
          // Answers kept from a failed build belong to whoever gave them: a
          // goal and an injury are not to be offered to the next account.
          if (account?.id != _account?.id) {
            _unbuiltIntake = null;
            // Nor is a yes to the coach, which is read again below.
            _coachConsented = null;
            // Nor is what they were writing to it.
            _draft.clear();
          }
          _account = account;
          if (account == null) {
            _mayUse = null;
            _checkedFor = null;
          }
        });
        unawaited(_identifyCustomer(account));
        // The answer is the account's, so a different account has its own.
        unawaited(_readCoachConsent());
        // Signing in is the moment there is somewhere to put the backlog, and
        // signing out the moment backup has to say it has stopped. **Not
        // before the phone's training is known to be this account's**, which
        // [_check] works out and then runs it.
        if (account != null && widget.localData != null) {
          unawaited(_check(account));
        } else {
          unawaited(_backup?.runNow());
        }
        // ...and the moment the account's units become readable. The load in
        // initState runs before Supabase has restored a session, so without
        // this the shared choice is only ever picked up on the launch *after*
        // signing in. Runs on sign-out too: the device value is then the only
        // answer, and it should be the one on screen.
        unawaited(_loadUnits());
        // The plan is the account's too. It used to load at launch only, so
        // signing in showed no plan until the next launch, and signing out
        // left the last account's week on Track.
        unawaited(_refreshPlan());
        // Entitlements are per account, so both directions matter. Signing in
        // is when the paid half can appear; signing out is when it must stop,
        // and must stop for the *device* rather than only for this frame.
        unawaited(_refreshEntitlement(signedOut: account == null));
      });
    }
    // After the account is known, since the answer is that account's.
    unawaited(_readCoachConsent());
  }

  @override
  void dispose() {
    _walkthrough?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSub?.cancel());
    unawaited(_librarySub?.cancel());
    _backup?.dispose();
    _logFeed.dispose();
    _questions.dispose();
    _draft.dispose();
    super.dispose();
  }

  /// Back in the foreground is a checkpoint — and, with no connectivity
  /// listener in the app, one of the two ways a returned connection is found.
  /// The plan is asked for again for the same reason: launched at home and
  /// opened again at the gym, it is the same app run.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _backup?.checkpoint();
    unawaited(_refreshPlan());
  }

  /// Works out whether [account] may use the training on this phone, then lets
  /// backup run for it — or, when the training is somebody else's, asks.
  Future<void> _check(Account account) async {
    final guard = widget.localData;
    if (guard == null) return;
    _checkedFor = account.id;
    final ok = await guard.mayUse(account.id);
    if (!mounted || _checkedFor != account.id) return;
    setState(() => _mayUse = ok);
    if (ok) {
      unawaited(_backup?.runNow());
      return;
    }
    // Whatever was pushed over the shell — the sign-in screen that has just
    // closed itself, Settings, a sheet — would sit over the question holding
    // the other account's training. Clear the way to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  /// The first answer to "this phone has another account's training on it":
  /// erase it, keep the account that just signed in, and start again from
  /// what that account has backed up. Throws when the training could not be
  /// erased, which the question reports.
  Future<void> _eraseForAccount() async {
    final guard = widget.localData;
    final account = _account;
    if (guard == null || account == null) return;
    await guard.eraseFor(account.id);
    if (!mounted) return;
    setState(() => _mayUse = true);
    // Everything held in memory was the erased training.
    await Future.wait(<Future<void>>[_refreshSession(), _refreshLog()]);
    unawaited(_backup?.refresh());
    // And the account's own training comes down.
    unawaited(_backup?.runNow());
  }

  Future<void> _loadMovedDay() async {
    final day = await _movedDays.read(widget.today ?? DateTime.now());
    if (!mounted || day == _movedDay) return;
    setState(() => _movedDay = day);
  }

  /// *Do it today*: [day]'s session becomes Today's, and Today is
  /// where the lifter is taken, because that is where it starts.
  Future<void> _doToday(String day) async {
    await _movedDays.write(day, widget.today ?? DateTime.now());
    if (!mounted) return;
    setState(() => _movedDay = day);
    _go(LiftTab.today);
    unawaited(AppHaptics.selection());
    _say('$day is on Today.');
  }

  /// Resolves what the paid surfaces should show.
  ///
  /// No gate means the caller stated the answer — the preview and the widget
  /// tests — so this does nothing rather than overwriting them with a `false`
  /// obtained from a server neither of them has.
  Future<void> _refreshEntitlement({bool signedOut = false}) async {
    final gate = widget.entitlements;
    if (gate == null) return;
    if (signedOut) await gate.forget();
    final entitled = await gate.isEntitled();
    if (!mounted || entitled == _entitled) return;
    setState(() => _entitled = entitled);
  }

  /// Buying and restoring, or null when either half is missing.
  PurchaseFlow? get _flow {
    final store = widget.purchases;
    final gate = widget.entitlements;
    if (store == null || gate == null) return null;
    return PurchaseFlow(purchases: store, gate: gate);
  }

  Future<void> _loadOffers() async {
    final store = widget.purchases;
    if (store == null) return;
    final offers = await store.offers();
    if (!mounted || offers.isEmpty) return;
    setState(() => _offers = offers);
  }

  /// Opens the sales screen, the one door to paying (R6), and answers whether
  /// this account is entitled once it closes — so the door it was opened from
  /// can open onto what was just bought.
  ///
  /// Signed out is fine: the offer shows in full, and choosing a tier asks for
  /// the account on the way to the store.
  Future<bool> _startPurchase() async {
    final flow = _flow;
    if (flow == null) return _entitled;
    final result = await SalesScreen.open(
      context,
      flow: flow,
      offers: _offers,
      auth: widget.auth,
    );
    if (result != null) await _report(result);
    return _entitled;
  }

  /// Tells the store who is buying, so the webhook can say whose purchase it
  /// was. Both directions: a sign-out detaches the customer, or the next
  /// person to sign in on this phone buys on the previous account.
  Future<void> _identifyCustomer(Account? account) async {
    final store = widget.purchases;
    if (store == null) return;
    if (account == null) {
      await store.forget();
    } else {
      await store.identify(account.id);
    }
  }

  Future<void> _restorePurchases() async {
    final flow = _flow;
    if (flow == null) return;
    await _report(await flow.restore(), restoring: true);
  }

  /// The store's own page for the subscription: where it is managed and
  /// cancelled, which neither store lets an app do itself. Offered on the
  /// account screen and beside deleting, only to somebody subscribed.
  Future<void> _manageSubscription() async {
    final platform = defaultTargetPlatform;
    final uri = manageSubscriptionUri(platform);
    bool opened;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    // Says where it is when nothing will open it: a dead link to the way out
    // of a subscription is worse than a long one.
    if (!opened) _say('Could not open ${storeName(platform)}. It is at $uri');
  }

  /// Says what happened, and makes the screen agree with it.
  Future<void> _report(PurchaseResult result, {bool restoring = false}) async {
    // Refreshed regardless of outcome: a restore that found nothing still
    // settles the screen onto the truth, and the gate is cheap.
    await _refreshEntitlement();
    if (!mounted) return;

    switch (result.status) {
      case PurchaseStatus.entitled:
        _say(restoring ? 'Your subscription is back.' : 'You are all set.');
      case PurchaseStatus.pending:
        // Charged, and the webhook has not landed. Neither "done" nor "failed"
        // is true, and saying either would be the wrong kind of wrong.
        _say(
          'Payment went through. It can take a moment to appear — '
          'reopen the app if it has not.',
        );
      case PurchaseStatus.nothingToRestore:
        _say('There is no subscription on this account to restore.');
      case PurchaseStatus.notSignedIn:
        // Reached from Settings' Restore, which has no sheet to say it on.
        _say(
          'Sign in first. A subscription belongs to your account, so that is '
          'where it is restored to.',
        );
      case PurchaseStatus.failed:
        _say(result.message ?? 'That did not go through.');
      case PurchaseStatus.cancelled:
        // Deliberately silent. Backing out of a store sheet is not an event
        // worth narrating, and a message would read as a failure.
        break;
    }
  }

  void _say(String message) {
    if (!mounted) return;
    AppToast.show(context, message);
  }

  Future<void> _openSignIn() async {
    final auth = widget.auth;
    if (auth == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SignInScreen(
          auth: auth,
          pendingWorkouts: _backup?.status.value.pending.workouts ?? 0,
        ),
      ),
    );
  }

  /// One backup run, as the scheduler calls it.
  ///
  /// Nothing about this blocks logging: it runs at checkpoints, it can fail,
  /// and failing costs nothing — the local database still has everything and
  /// the rows stay pending.
  Future<SyncReport> _runBackup() async {
    final sync = widget.sync;
    if (sync == null) return const SyncReport.signedOut();
    // Nothing moves for an account the phone's training may not belong to:
    // not while that is being worked out, and not while it is being asked.
    // Reported as signed out because, for backup, it is — and the question
    // is on screen in place of anything that would show it.
    //
    // Asked of the service, not of [_account]: at launch Supabase can restore
    // a session a moment after this shell has read "nobody", and a checkpoint
    // in that moment would otherwise back up into an account nobody checked.
    final signedIn = widget.auth?.current;
    if (widget.localData != null &&
        signedIn != null &&
        !(_mayUse == true && _checkedFor == signedIn.id)) {
      return const SyncReport.signedOut();
    }
    final report = await sync.run();

    // Photos second, and only for an account that has them. The training log
    // is the half that cannot be re-derived from anywhere, so it goes first
    // and its result is the one reported — a photo upload that stalls must not
    // make a successful log backup look like a failure.
    final photos = widget.photoBackup;
    if (photos != null && _entitled && !report.isFailure) {
      await photos.run();
    }

    // What came down from another phone is written straight to the database,
    // so the log is read again. The saved workouts are read by their own
    // screen each time it opens.
    if (report.pulled > 0 && mounted) {
      await _refreshLog();
    }
    return report;
  }

  /// *Sync now*, pressed. The one failure that buzzes: somebody asked and is
  /// looking. A background failure never does.
  Future<void> _syncNow() async {
    final report = await _backup?.runNow();
    if (report != null && report.isFailure) unawaited(AppHaptics.problem());
  }

  /// What a backup message's action does, wherever the message is.
  void _onBackupAction(BackupAction action) {
    switch (action) {
      case BackupAction.retry:
        unawaited(_syncNow());
      case BackupAction.signIn:
        unawaited(_openSignIn());
      case BackupAction.review:
        // Where each refusal is listed. That was the card on Settings; it is
        // on the account screen now, so this goes there and not one tap short.
        unawaited(_openAccount());
      case BackupAction.none:
        break;
    }
  }

  /// For the session and summary screens, which sit on routes above this one.
  BackupHooks? get _backupHooks {
    final backup = _backup;
    if (backup == null) return null;
    return BackupHooks(
      status: backup.status,
      onRetry: () => unawaited(_syncNow()),
      onSignIn: widget.auth == null ? null : () => unawaited(_openSignIn()),
    );
  }

  Future<void> _loadUnits() async {
    final store = widget.units;
    if (store == null) return;
    final loaded = await store.load();
    if (!mounted || loaded == _units) return;
    setState(() => _units = loaded);
  }

  Future<void> _refreshLog() async {
    final source = widget.history;
    if (source == null) return;
    final loaded = await source.all();
    if (!mounted) return;
    setState(() => _log = loaded);
    _logFeed.value = loaded;
  }

  Future<void> _refreshSession() async {
    final recorder = widget.recorder;
    if (recorder == null) return;
    final session = await recorder.current();
    if (!mounted) return;
    // The session itself, not only whether there is one: Track says what they
    // were doing, and a bare bool cannot. There was briefly both, assigned on
    // this line from the same value, which let Track branch on two things that
    // were always equal.
    setState(() => _openSessionDetail = session);
  }

  Future<void> _loadCoachPreference() async {
    final store = widget.coachPreference;
    if (store == null) return;
    final enabled = await store.load();
    if (!mounted) return;
    setState(() => _useCoach = enabled);
  }

  /// Turning the coach off also takes the account's yes back.
  ///
  /// **Off is a withdrawal, on is not a yes.** The switch has always promised
  /// that off means nothing leaves the app, and since 2.0.1 the promise is
  /// kept where the server can check it too. On only brings the tab back:
  /// agreeing is a decision made in front of what is sent, which is the sheet
  /// the coach shows before its first request, not a switch flicked in a list.
  Future<void> _setUseCoach(bool enabled) async {
    // Applied immediately, not after the write — the same call the units
    // control makes, and more clearly right here: somebody turning the
    // coach off wants the tab gone now, not once a plugin has answered.
    setState(() => _useCoach = enabled);
    await widget.coachPreference?.save(enabled: enabled);
    final consent = widget.aiConsent;
    if (!enabled && consent != null) {
      try {
        await consent.withdraw();
      } on Object {
        // Read back below: what Settings says is what the store says.
      }
      await _readCoachConsent();
    }
  }

  Future<void> _readCoachConsent() async {
    final consent = widget.aiConsent;
    if (consent == null) return;
    final asked = _account?.id;
    final granted = await consentGiven(consent);
    // An answer about an account that has since gone is not the next one's.
    if (!mounted || asked != _account?.id) return;
    setState(() => _coachConsented = granted);
  }

  Future<void> _readDisclaimer() async {
    final store = widget.disclaimers;
    if (store == null) return;
    final accepted = await store.isAcknowledged();
    if (mounted && accepted) setState(() => _disclaimed = true);
  }

  /// Whether the Coach tab holds the conversation. The gates of [_openCoach],
  /// all of them already passed; otherwise the tab is the door to them.
  bool get _coachReady =>
      _coached &&
      _disclaimed &&
      (widget.aiConsent == null || _coachConsented == true);

  /// The coach's permission, asked when there is none: true to carry on.
  ///
  /// **Only with an account.** The answer is kept on one, and with nobody
  /// signed in nothing can be sent anyway: the Coach tab opens the sales
  /// screen, which signs them in, and the next request asks. Answering true
  /// there is not a yes; it leaves the refusal to the clients, which refuse
  /// a signed-out request on their own.
  Future<bool> _askedFirst() async {
    final consent = widget.aiConsent;
    if (consent == null || _account == null) return true;
    if (!mounted) return false;
    final granted = await ensureCoachConsent(context, consent: consent);
    if (granted && _coachConsented != true) await _readCoachConsent();
    return granted;
  }

  /// The coach as the shell hands it out: asking first, wherever a message
  /// comes from. See [ConsentGatedCoach].
  CoachService? get _gatedCoach {
    final coach = widget.coach;
    if (coach == null) return null;
    return widget.aiConsent == null
        ? coach
        : ConsentGatedCoach(coach, askFirst: _askedFirst);
  }

  /// The planner as the shell hands it out, asking first. **Null with the
  /// coach switched off**, so a session's swap falls back to choosing by hand:
  /// it used to be handed the planner either way, and a swap sent the session
  /// to OpenRouter with the switch that promised nothing would be sent turned
  /// off.
  CoachPlanner? get _gatedPlanner {
    final planner = widget.planner;
    if (planner == null || !_useCoach) return null;
    return widget.aiConsent == null
        ? planner
        : ConsentGatedPlanner(planner, askFirst: _askedFirst);
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account != null && _mayUse == false) {
      // Drawn and worded in mgk_ui for both apps, and set in Lift's type.
      return LiftTheme(
        child: AnotherAccountScreen(
          email: account.email,
          whatIsHere: 'The sessions, workouts and photos',
          onErase: _eraseForAccount,
          onSignOut: _signOut,
        ),
      );
    }
    // Back, while the walkthrough is over the shell, is its Skip: the shell is
    // the first route, so back would otherwise leave the app from the middle
    // of it.
    return PopScope<Object?>(
      canPop: _walkthrough == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _walkthrough?.skip();
      },
      child: WalkthroughScope(
        targets: _walkthroughTargets,
        child: _scaffold(context, account: account),
      ),
    );
  }

  Widget _scaffold(BuildContext context, {required Account? account}) {
    final media = MediaQuery.of(context);
    // The keyboard takes the tabs' place. Riding up with it, they would sit
    // between the keyboard and the message being written.
    final typing = media.viewInsets.bottom > 0;
    final shown = _shown;
    return Scaffold(
      body: Stack(
        children: <Widget>[
          // The tabs float over the surfaces, so the room they take is
          // reserved here, as the bottom inset every surface already clears.
          // It holds the phone's own inset too, which the bar pads for.
          MediaQuery(
            data: media
                // The Scaffold has already made room for the keyboard.
                .removeViewInsets(removeBottom: true)
                .copyWith(
                  padding: media.padding.copyWith(
                    bottom: typing ? 0 : IconTabBar.heightOf(context),
                  ),
                ),
            // Every tab kept alive, as an IndexedStack keeps them, and the
            // change between them drawn: a short shift and a fade, in step
            // with the bar. Shared with Run.
            //
            // **Always all four, in their own places**, the coach's empty
            // when there is none: a tab that left the list would hand its
            // place, and the state kept in it, to the one after.
            child: TabStack(
              index: shown.index,
              children: <Widget>[
                _withBackup(
                  (backup) => TrackSurface(
                    backup: backup,
                    onBackupAction: _onBackupAction,
                    openSession: _openSessionDetail,
                    log: _log,
                    onStartSession: widget.recorder == null
                        ? null
                        : _openSession,
                    // *Start a session* opens the workouts, where a saved one
                    // or a blank session is one more tap. With no library
                    // there is nothing to choose, and it starts blank.
                    onOpenLibrary: widget.library == null ? null : _openLibrary,
                    plan: _planAsLifted,
                    movedDay: _movedDay,
                    today: widget.today,
                    onStartPlanned: widget.recorder == null
                        ? null
                        : _openPlannedSession,
                    onOpenSession: _openPastSession,
                    onOpenPlan: () => _go(LiftTab.plan),
                    // So the first session's line promises a backup only to
                    // somebody who has an account to back up to.
                    isSignedIn: account != null,
                    opensWith: _opensWith,
                    massUnit: _units.mass,
                    noteFor: _coached ? _noteBefore : null,
                    onAskCoach: _askCoach,
                  ),
                ),
                PlanSurface(
                  isEntitled: _entitled,
                  onSubscribe: _flow == null ? null : _startPurchase,
                  onRestore: _flow == null ? null : _restorePurchases,
                  plan: _planAsLifted,
                  planCheckedAt: _planCheckedAt,
                  planOffline: _planOffline,
                  today: widget.today,
                  unit: _units.mass,
                  onBuildPlan: _canPlan && !_buildingPlan ? _buildPlan : null,
                  isBuilding: _buildingPlan,
                  // So the note under a disabled button names the real
                  // reason. Only when a planner exists: with no server
                  // the connection line is the true one.
                  coachIsOff: !_useCoach && widget.planner != null,
                  onGoToTrack: () => _go(LiftTab.today),
                  onDoToday: _doToday,
                  movedDay: _movedDay,
                  // Both need somewhere to save to and workouts to save.
                  onEditDay: _canEditWeek ? _editDay : null,
                  onEditWeek: _canEditWeek ? _editWeek : null,
                  // An AI request that changes the plan, so it needs the coach
                  // on as well as somewhere to save the answer.
                  onSwapSlot: _gatedPlanner != null && _canEditWeek
                      ? (slot) => unawaited(_swapSlot(slot))
                      : null,
                  // The same log and the same openings Today is given, so the
                  // two tabs cannot disagree about the week or a weight.
                  log: _log,
                  opensWith: _opensWith,
                  onOpenCoach: _hasCoach ? () => unawaited(_openCoach()) : null,
                  // Adapting a WEEK no longer has a subject: a standing plan
                  // has no weeks. What the feature was for is real and moves to
                  // the post-session review, where the coach reads what
                  // happened and the lifter's own answer changes the next
                  // session. See docs/plan-model.md.
                ),
                if (_hasCoach) _coachTab() else const SizedBox.shrink(),
                ProfileSurface(
                  log: _log,
                  plan: _planAsLifted,
                  onOpenSession: _openPastSession,
                  onOpenHistory: _openHistory,
                  onOpenMovement: _openMovement,
                  now: widget.today,
                  massUnit: _units.mass,
                  onOpenSettings: _openSettings,
                  // Shown whether or not the account is entitled. A lapsed
                  // lifter has to be able to reach photos they already took, and
                  // somebody who has never had it should meet the offer rather than
                  // a tab that is not there.
                  onOpenPhotos: widget.photos == null ? null : _openPhotos,
                ),
              ],
            ),
          ),
          // **Floating, not `Scaffold.bottomNavigationBar`** (ADR-0033), so a
          // surface scrolls behind the tabs and fades out under them.
          if (!typing)
            Positioned(left: 0, right: 0, bottom: 0, child: _bar(shown)),
        ],
      ),
    );
  }

  /// How far above the tabs a surface starts to fade.
  static const double _fade = 28;

  /// The tabs, on a fade into the ground: the bar has nothing of its own
  /// behind it, and a list would otherwise run through its names.
  Widget _bar(LiftTab shown) {
    final tabs = _tabs;
    final bar = IconTabBar(
      selectedIndex: tabs.indexOf(shown),
      onSelected: (i) => _go(tabs[i]),
      unread: <int>{
        if (widget.hasCoachNote && _hasCoach) tabs.indexOf(LiftTab.coach),
      },
      destinations: <NavPillDestination>[
        for (final tab in tabs)
          switch (tab) {
            LiftTab.today => const NavPillDestination(
              icon: Icons.fitness_center_outlined,
              selectedIcon: Icons.fitness_center_outlined,
              label: 'Today',
            ),
            LiftTab.plan => const NavPillDestination(
              icon: Icons.calendar_month_outlined,
              selectedIcon: Icons.calendar_month_outlined,
              label: 'Plan',
              walkthroughId: WalkthroughSpot.planTab,
            ),
            LiftTab.coach => const NavPillDestination(
              icon: Icons.forum_outlined,
              selectedIcon: Icons.forum_outlined,
              label: 'Coach',
              walkthroughId: WalkthroughSpot.coachTab,
            ),
            LiftTab.you => const NavPillDestination(
              icon: Icons.person_outline,
              selectedIcon: Icons.person_outline,
              label: 'You',
              walkthroughId: WalkthroughSpot.youTab,
            ),
          },
      ],
    );
    // The Coach tab ends above the bar, on its own ground: its field and its
    // button are there, and a fade would dim them.
    if (shown == LiftTab.coach) return bar;
    return Stack(
      children: <Widget>[
        // Drawn over the surface and not in its way: what shows through the
        // fade can still be tapped.
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: PhotoGround.gradient(
                  AppColors.ground,
                  <ScrimStop>[
                    (0, 0),
                    (_fade / (_fade + IconTabBar.heightOf(context)), 1),
                    (1, 1),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: _fade),
          child: bar,
        ),
      ],
    );
  }

  /// The Coach tab: the conversation once every gate is behind the lifter,
  /// and until then the door to them.
  Widget _coachTab() {
    final coach = _gatedCoach;
    if (coach == null || !_coachOpened) return const SizedBox.shrink();
    if (!_coachReady) {
      return CoachDoor(
        owned: _entitled && _account != null,
        onOpen: () => unawaited(_openCoach()),
      );
    }
    return ColoredBox(
      color: AppColors.ground,
      child: SafeArea(
        bottom: false,
        child: CoachScreen(
          // Another account's conversation is another conversation.
          key: ValueKey<(String?, int)>((_account?.id, _conversation)),
          coach: coach,
          transcript: widget.transcript,
          questions: _questions,
          draft: _draft,
          now: widget.today,
          asTab: true,
          massUnit: _units.mass,
        ),
      ),
    );
  }

  /// Builds the conversation on the Coach tab again, from what is stored.
  ///
  /// The tab stays built, and what it shows can go out of date behind it: a
  /// question asked from the sheet over a session is not on it, and a
  /// conversation left for longer than [coachSessionWindow] is over. What was
  /// being written stays: it is held in [_draft].
  void _rereadConversation() => setState(() => _conversation++);

  /// Shows [tab]. Does nothing for one that is not on the bar.
  void _go(LiftTab tab) {
    if (tab == _shown || !_tabs.contains(tab)) return;
    if (_shown == LiftTab.coach) _leftCoachAt = widget.clock();
    setState(() {
      _tab = tab;
      if (tab == LiftTab.coach) _coachOpened = true;
    });
    if (tab != LiftTab.coach) return;
    // The permission may have been taken back on another phone since.
    if (_account != null) unawaited(_readCoachConsent());
    final left = _leftCoachAt;
    if (left != null && widget.clock().difference(left) > coachSessionWindow) {
      _rereadConversation();
    }
  }

  /// Plays the walkthrough over the shell, from [from].
  ///
  /// Not over the question about another account's training, which stands
  /// in the shell's place: none of what the walkthrough points at is there.
  void _startWalkthrough({WalkthroughStep from = WalkthroughStep.today}) {
    if (!mounted || _walkthrough != null) return;
    if (_account != null && _mayUse == false) return;
    final walkthrough = LiftWalkthrough(
      navigator: Navigator.of(context),
      overlay: Overlay.of(context, rootOverlay: true),
      targets: _walkthroughTargets,
      goTo: (place) => _go(switch (place) {
        WalkthroughPlace.plan => LiftTab.plan,
        WalkthroughPlace.coach => LiftTab.coach,
        WalkthroughPlace.you => LiftTab.you,
        WalkthroughPlace.today || WalkthroughPlace.practice => LiftTab.today,
      }),
      massUnit: () => _units.mass,
      isSignedIn: () => _account != null,
      // Whether a swap mid-session asks the coach, which is what the step
      // about swapping promises: subscribed, with the coach on.
      isCoached: () => _entitled && _gatedPlanner != null,
      onEnded: _walkthroughEnded,
      from: from,
    );
    setState(() => _walkthrough = walkthrough);
    walkthrough.start();
  }

  void _walkthroughEnded() {
    if (mounted) setState(() => _walkthrough = null);
    widget.onWalkthroughEnded?.call();
  }

  /// Settings' *Show me around*: Settings closes, and the walkthrough plays
  /// from the top over the shell. Back to the shell's own route rather than
  /// the first, since the preview harness pushes the shell over an index.
  void _showAround() {
    final shell = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == shell || route.isFirst);
    _startWalkthrough();
  }

  /// Opens Settings, applying unit changes as they happen rather than on close.
  ///
  /// The shell holds the units, so a change here reaches Track and Profile
  /// without either of them reloading — one source, so the two cannot disagree
  /// about what a lifter works in.
  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          initial: _units,
          store: widget.units,
          onChanged: (prefs) => setState(() => _units = prefs),
          backup: _backup?.status,
          isSignedIn: _account != null,
          email: _account?.email,
          name: _account?.name,
          // On the profile card. Only in a build that can sell: with no
          // store there is no plan to have or not have.
          planLabel: _flow == null ? null : (_entitled ? 'Subscribed' : 'Free'),
          onSyncNow: _backup == null ? null : _syncNow,
          onSignIn: widget.auth == null ? null : _openSignIn,
          onSignOut: _account == null ? null : _signOut,
          coachMemory: widget.coachMemory,
          auth: widget.auth,
          deleter: widget.deleter,
          onAccountGone: widget.localData?.release,
          eraseThisPhone: widget.localData == null ? null : _eraseThisPhone,
          onManageSubscription: _entitled ? _manageSubscription : null,
          onRestorePurchases: _flow == null ? null : _restorePurchases,
          restAlerts: widget.restAlerts,
          useCoach: widget.coachPreference == null ? null : _useCoach,
          coachConsented: _coachConsented,
          onUseCoachChanged: widget.coachPreference == null
              ? null
              : _setUseCoach,
          onShowAround: _showAround,
          health: widget.health,
        ),
      ),
    );
  }

  /// Opens the account screen straight from Track, for a backup message whose
  /// answer is on it. Settings opens the same screen from its profile card,
  /// with the same values.
  Future<void> _openAccount() async {
    final account = _account;
    // A refusal needs an account to have been refused, so this is only ever
    // a lifter who has signed out since. Settings says where they stand.
    if (account == null) return _openSettings();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(
          email: account.email,
          name: account.name,
          backup: _backup?.status,
          planLabel: _flow == null ? null : (_entitled ? 'Subscribed' : 'Free'),
          onSyncNow: _backup == null ? null : _syncNow,
          onSignIn: widget.auth == null ? null : _openSignIn,
          onRestorePurchases: _flow == null ? null : _restorePurchases,
          onSignOut: _signOut,
          auth: widget.auth,
          deleter: widget.deleter,
          onAccountGone: widget.localData?.release,
          eraseThisPhone: widget.localData == null ? null : _eraseThisPhone,
          onManageSubscription: _entitled ? _manageSubscription : null,
        ),
      ),
    );
  }

  /// "Also erase this phone's copy", from deleting the account: the training
  /// goes, the phone is left unclaimed, and everything this shell holds in
  /// memory was that training, so it is read again. Throws only when the
  /// erase itself failed, which the delete screen reports.
  Future<void> _eraseThisPhone() async {
    final guard = widget.localData;
    if (guard == null) return;
    await guard.erase();
    if (!mounted) return;
    try {
      await Future.wait(<Future<void>>[
        _refreshSession(),
        _refreshLog(),
        _refreshPlan(),
      ]);
    } on Object {
      // The phone is erased, which is what was asked. A read that fails here
      // is read again at the next launch, not a failed erase.
    }
    unawaited(_backup?.refresh());
  }

  /// The medical disclaimer, once on this phone: true to carry on.
  ///
  /// Pushed over the shell rather than shown on the tab, because it is a
  /// page to read and accept, and a full page is how Run asks it. "Not now"
  /// opens nothing and records nothing, so the next tap asks again.
  Future<bool> _acceptedDisclaimer() async {
    final store = widget.disclaimers;
    if (store == null) return true;
    if (await store.isAcknowledged()) {
      if (mounted && !_disclaimed) setState(() => _disclaimed = true);
      return true;
    }
    if (!mounted) return false;
    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (context) => MedicalDisclaimerScreen(
          onAcknowledge: () => Navigator.of(context).pop(true),
          onDecline: () => Navigator.of(context).pop(false),
        ),
      ),
    );
    if (accepted != true) return false;
    await store.acknowledge();
    if (mounted) setState(() => _disclaimed = true);
    return true;
  }

  /// Opens the coach, or the thing that has to happen first, and sends [ask]
  /// as the lifter's own question once it is open.
  ///
  /// **The tab, or a sheet over whatever covers the tabs.** From one of the
  /// shell's own tabs, and from a summary, which closes itself first, this
  /// goes to the Coach tab. From inside a session it stays a sheet, so the
  /// session is still under it.
  ///
  /// **Checked before the message, not after it.** Sending a question and
  /// getting "sign in" or "that is a paid feature" back means the lifter typed
  /// something for nothing, and the refusal arrives on a screen with no route
  /// to the thing that would fix it. The server still enforces both - this only
  /// stops a round trip that cannot succeed.
  Future<void> _openCoach({String? ask}) async {
    final coach = _gatedCoach;
    if (coach == null || !_useCoach) return;
    // Permission, then the disclaimer, and only then a price, as Run's coach
    // asks them: nobody pays for a coach and then declines to let it see their
    // training. Signed out, there is no account to keep the answer on yet;
    // the sales screen signs them in, and the coach asks before it first sends.
    if (!await _askedFirst() || !mounted) return;
    // What somebody is about to be able to ask is the reason it is said.
    if (!await _acceptedDisclaimer() || !mounted) return;
    // Nothing on the coach is free (R6): for anybody unsubscribed, signed out
    // included, the coach opens the sales screen, wherever it is asked for.
    if (_account == null || !_entitled) {
      if (_flow != null) {
        await _startPurchase();
        return;
      }
      // A build that cannot sell: the old routes, which at least explain.
      if (_account == null) {
        await _openSignIn();
      } else {
        _go(LiftTab.plan);
      }
      return;
    }
    final covered = !(ModalRoute.of(context)?.isCurrent ?? true);
    if (!covered) {
      _go(LiftTab.coach);
      if (ask != null) _questions.ask(ask);
      return;
    }
    await CoachSheet.show(
      context,
      coach: coach,
      transcript: widget.transcript,
      ask: ask,
    );
    // What was said on the sheet belongs on the tab too.
    if (mounted) _rereadConversation();
  }

  /// Opens the coach on [question], sent as the lifter's own: the one under a
  /// note on Today or on the summary. Through the same gates as the tab.
  void _askCoach(String question) => unawaited(_openCoach(ask: question));

  /// Whether the coach speaks first here: bought, signed in, and switched on.
  ///
  /// **Subscribers only** (Matthew, 22 December 2026). A note is worked out on
  /// the phone and costs nothing to make, but it is the coach's voice and it
  /// leads to the coach, and nothing on the coach is free (R6). The weight a
  /// movement opens at, and why, stay on its card for everybody: that is
  /// tracking.
  bool get _coached =>
      _entitled && _account != null && _useCoach && widget.coach != null;

  AskedMovement _asked(String name, {required int sets, int? reps}) =>
      AskedMovement(
        name,
        sets: sets,
        reps: reps != null && reps > 0 ? reps : null,
        equipment: _catalogue.find(name)?.equipment,
      );

  /// What [day]'s session opens with, for Today's sheet.
  ///
  /// The two ways [_openPlannedSession] starts a day, asked the same way: a
  /// day with a saved workout behind it opens as that workout, and one
  /// without as the plan's own slots.
  List<OpeningLift> _opensWith(String day) {
    final plan = _planAsLifted;
    if (plan == null) return const <OpeningLift>[];
    final now = widget.today ?? DateTime.now();
    String? equipmentOf(String name) => _catalogue.find(name)?.equipment;
    final id = plan.workoutFor(day);
    if (id != null) {
      for (final workout in _saved) {
        if (workout.id != id) continue;
        return openingLifts(
          workout.movements,
          _log,
          now: now,
          unit: _units.mass,
          equipmentOf: equipmentOf,
        );
      }
    }
    return SessionPrescription.openings(
      plan.slots[day] ?? const <MovementSlot>[],
      log: _log,
      now: now,
      unit: _units.mass,
      equipmentOf: equipmentOf,
    );
  }

  /// What the coach says about [day] before it is started. See
  /// [CoachNotes.before].
  ///
  /// Read off the plan as the screen shows it, where a day that is a saved
  /// workout already has that workout's movements in it, so the note is about
  /// the session *Start* opens.
  CoachNote? _noteBefore(String day) {
    if (!_coached) return null;
    final slots = _planAsLifted?.slots[day];
    if (slots == null || slots.isEmpty) return null;
    return CoachNotes.before(
      movements: <AskedMovement>[
        for (final s in slots) _asked(s.movement, sets: s.sets, reps: s.reps),
      ],
      log: _log,
      now: widget.today ?? DateTime.now(),
      unit: _units.mass,
    );
  }

  /// What the coach says about [finished] on its summary: what the next
  /// session of it opens with. See [CoachNotes.after].
  CoachNote? _noteAfter(Session finished) {
    if (!_coached) return null;
    return CoachNotes.after(
      session: finished,
      log: _log,
      movements: _askedBy(finished),
      unit: _units.mass,
      equipmentOf: (name) => _catalogue.find(name)?.equipment,
    );
  }

  /// What [session] was started from: its saved workout, or the plan's day of
  /// its name. Empty for a session started blank, which is read as done.
  List<AskedMovement> _askedBy(Session session) {
    final id = session.templateId;
    if (id != null) {
      for (final w in _saved) {
        if (w.id != id) continue;
        return <AskedMovement>[
          for (final m in w.movements)
            _asked(m.name, sets: m.sets, reps: m.repTarget),
        ];
      }
    }
    final slots = _planAsLifted?.slots[session.name];
    if (slots == null) return const <AskedMovement>[];
    return <AskedMovement>[
      for (final s in slots) _asked(s.movement, sets: s.sets, reps: s.reps),
    ];
  }

  Future<void> _signOut() async {
    // Local data is deliberately left alone. Signing out is "stop syncing",
    // not "erase my training" - and the rows are already backed up.
    await widget.auth?.signOut();
  }

  Future<void> _openPhotos() async {
    final library = widget.photos;
    if (library == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotosSurface(
          library: library,
          source: widget.photoSource,
          isEntitled: _entitled,
          hasAccount: _account != null && widget.photoBackup != null,
          onSubscribe: _flow == null ? null : _startPurchase,
          onRestore: _flow == null ? null : _restorePurchases,
        ),
      ),
    );
  }

  /// Whether a plan can be built at all: it takes a coach and somewhere to put
  /// the result, and both are optional in a preview or an offline build.
  /// Building a plan is an AI request like any other, so the switch reaches
  /// it too. Without this the coach could be off and Plan would still send
  /// the intake answers — including the injury notes — to OpenRouter, which
  /// is exactly what the switch promises it does not do.
  ///
  /// **Not false while a plan is building.** It was, and Plan reads a missing
  /// build action as "no connection", so the minute a plan took to build was
  /// spent telling the lifter their signal had failed. Building is its own
  /// state now ([PlanSurface.isBuilding]); the button is withheld where it is
  /// passed.
  bool get _canPlan =>
      _useCoach && widget.planner != null && widget.plans != null;

  /// The saved copy at once, then the server's answer (#2).
  ///
  /// Runs at launch, back in the foreground, and when the account changes.
  /// Only the newest run is listened to: one started on the way out of a
  /// basement must not land after the one started on the way back in.
  Future<void> _refreshPlan() async {
    final plans = widget.plans;
    if (plans == null) return;
    final run = ++_planReads;
    try {
      await for (final read in plans.watch()) {
        if (!mounted || run != _planReads) return;
        setState(() {
          _plan = read.plan;
          _planCheckedAt = read.checkedAt;
          // The copy shown while the server is asked says nothing new about
          // the connection, so the last verdict stands until there is one.
          if (read.freshness != PlanFreshness.saved) {
            _planOffline = read.freshness == PlanFreshness.unreachable;
          }
        });
      }
    } on PlanException {
      // A plan that will not load is not worth an error on the home screen.
      // Track and Plan both read a null plan as "no block", which is a state
      // they already handle, and the next refresh tries again.
    }
  }

  /// Intake, generation, review, accept. Four steps, and the lifter can stop
  /// after any of them.
  Future<void> _buildPlan() async {
    final planner = _gatedPlanner;
    final plans = widget.plans;
    if (planner == null || plans == null) return;
    // Asked here as well as by the planner itself, so the question comes
    // before the conversation rather than after the first answer is typed.
    if (!await _askedFirst() || !mounted) return;
    // A plan is the coach's too, and asks about injuries on the way.
    if (!await _acceptedDisclaimer() || !mounted) return;

    // A previous attempt's answers, when it failed after the intake: the
    // conversation opens complete, with "Build my plan" showing, rather than
    // asking it all again. Anything still unanswered in it was declined --
    // the intake does not finish otherwise -- and is kept declined.
    final previous = _unbuiltIntake;
    final seeded = previous == null
        ? const IntakeProgress()
        : IntakeProgress(
            plan: previous,
            declined: IntakeProgress(plan: previous).unsettled.toSet(),
          );

    final intake = await Navigator.of(context).push<PlanIntake>(
      MaterialPageRoute<PlanIntake>(
        builder: (_) => PlanIntakeScreen(
          planner: planner,
          // The flow's own first question, rather than a second copy of it
          // written here. The hardcoded opener this replaces asked two things
          // at once and led with the goal — which is the field with the least
          // leverage over the block, and the flow orders by leverage on
          // purpose. See planning/domain/intake_flow.dart.
          opener: previous == null
              ? IntakeField.days.question
              : 'I still have your answers from last time. Tap Build my plan '
                    'to try again, or tell me what has changed.',
          initialKnown: seeded,
        ),
      ),
    );
    if (intake == null || !mounted) return;

    // Somebody who already trains from their own workouts is shown that
    // routine first, and the coach is asked only if they ask. Nothing is
    // built or saved until they choose.
    final saved = await widget.library?.all() ?? const <SavedWorkout>[];
    if (!mounted) return;
    final routine = routineWeek(
      log: _log,
      saved: saved,
      weekdays: intake.weekdaysOrDefault,
      now: widget.today ?? DateTime.now(),
    );
    if (routine != null) {
      await _offerPlans(intake, routine, saved, planner, plans);
      return;
    }

    setState(() {
      _buildingPlan = true;
      _unbuiltIntake = intake;
    });
    try {
      final built = await _askForPlan(planner, intake);

      await plans.replace(built.plan, intake: intake);
      if (!mounted) return;

      // **No separate review screen.** Reviewing a block made sense when four
      // model calls produced twelve weeks nobody had seen. A standing plan is
      // one week, it carries the coach's own reason for its shape, and the plan
      // surface has "Change the split" on it — so landing there IS the review,
      // and an extra screen in between would be a gate on the thing they asked
      // for.
      setState(() {
        _plan = built.plan;
        // The server has just taken it, which is as synced as it gets. And a
        // refresh still waiting on a slow server was asked before this plan
        // existed, so its answer is the old week: it is retired, not awaited.
        _planCheckedAt = DateTime.now();
        _planOffline = false;
        _planReads++;
        _tab = LiftTab.plan;
        // Kept after a template, so "Change the split" retries with the same
        // answers rather than asking them all again.
        _unbuiltIntake = built.fromCoach ? null : intake;
      });

      // The fallback is a good week and a worse product: it knows nothing
      // about this person's history. It used to arrive in silence, so
      // somebody given a template had no reason to think another go might
      // give them the coach's plan instead -- and "another go" is only the
      // advice when another go could work.
      if (!built.fromCoach) {
        AppToast.show(context, switch (built.coachFailure) {
          PlanFailure.limitReached =>
            "You have used today's coaching, so this is a standard week for "
                "your days. Change the split tomorrow for the coach's own.",
          PlanFailure.consentRequired =>
            'Your coach needs your permission to write your plan, so this is a '
                'standard week for your days. Change the split to be asked '
                'again.',
          _ =>
            'Your coach could not write this one, so it is a standard week '
                'for your days. Change the split to try again.',
        });
      }
    } on PlanException catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.failure.message);
    } finally {
      if (mounted) setState(() => _buildingPlan = false);
    }
  }

  /// Starts today's session from the plan.
  ///
  /// **Derived on the spot rather than looked up.** A standing plan has no
  /// session rows to open — [SessionPrescription] turns today's slots into
  /// movements, with the weight worked out from what this lifter has actually
  /// lifted and left blank where there is nothing to work it out from.
  ///
  /// One plan from the coach, checked and retried: one coaching request, or
  /// two when the first is sent back.
  ///
  /// [different] asks for something other than the routine they train now.
  Future<BuiltPlan> _askForPlan(
    CoachPlanner planner,
    PlanIntake intake, {
    bool different = false,
  }) {
    final equipment = Equipment.fromAnswer(intake.equipment ?? '');
    return PlanBuilder(
      propose:
          ({
            required PlanIntake intake,
            required List<int> weekdays,
            required List<String> catalogue,
            List<String> violations = const <String>[],
          }) => planner.plan(
            intake: intake,
            weekdays: weekdays,
            catalogue: catalogue,
            violations: violations,
            different: different,
          ),
    ).build(
      id: 'plan-${DateTime.now().millisecondsSinceEpoch}',
      intake: intake,
      // What they named, or their day count spread across the week. This
      // was a fixed four-day week whenever no weekday was named, which
      // is every time somebody taps "3 days".
      weekdays: intake.weekdaysOrDefault,
      catalogue: catalogueFor(equipment),
      equipment: equipment,
    );
  }

  /// The plans on offer to somebody with a routine, and whichever they pick
  /// saved: their routine as it is, their routine as the coach would change
  /// it, or something else. See [PlanOptionsScreen].
  Future<void> _offerPlans(
    PlanIntake intake,
    Map<int, DayChoice> routine,
    List<SavedWorkout> saved,
    CoachPlanner planner,
    StandingPlanStore plans,
  ) async {
    // Kept until a plan is saved, so backing out and coming back does not
    // ask the four questions again.
    setState(() => _unbuiltIntake = intake);
    final pick = await PlanOptionsScreen.open(
      context,
      routine: routine,
      saved: saved,
      ask: ({required bool different}) =>
          _askForPlan(planner, intake, different: different),
    );
    if (pick == null || !mounted) return;

    switch (pick) {
      case PickRoutine(:final week):
        if (await _saveWeek(week, intake: intake) == null) return;
      case PickCoach(:final built, :final overWorkouts):
        // Their routine with the coach's changes is still their workouts:
        // each day named for one becomes that workout, changed, and the
        // plan points at it. Something different is the coach's own days.
        final laid = overWorkouts
            ? coachPlanOverWorkouts(built.plan, saved, roleOf: _roleOf)
            : (plan: built.plan, changed: const <SavedWorkout>[]);
        try {
          await plans.replace(laid.plan, intake: intake);
        } on PlanException catch (e) {
          if (mounted) AppToast.show(context, e.failure.message);
          return;
        }
        // After the plan, so a plan that will not save changes no workout.
        for (final workout in laid.changed) {
          await widget.library?.update(workout);
        }
        if (!mounted) return;
        setState(() {
          _plan = laid.plan;
          _planCheckedAt = DateTime.now();
          _planOffline = false;
          _planReads++;
        });
    }
    if (!mounted) return;
    setState(() {
      _unbuiltIntake = null;
      _tab = LiftTab.plan;
    });
  }

  /// From [_planAsLifted], the same plan Plan is showing, so the weight in the
  /// session is the one the plan screen led them to expect.
  Future<void> _openPlannedSession(String day) async {
    final recorder = widget.recorder;
    final plan = _planAsLifted;
    if (recorder == null || plan == null) return;

    // A day that is a saved workout is started as that workout: the session
    // carries the workout's id, opens on the same rule, and Finish offers to
    // save what changed back to it, which is to the plan.
    if (await _workoutBehind(plan, day) case final workout?) {
      if (!mounted) return;
      await _openWorkout(workout, afterDone: () => _clearMovedDay(day));
      return;
    }
    if (!mounted) return;

    final slots = plan.slots[day] ?? const <MovementSlot>[];
    if (slots.isEmpty) return;

    await TrackController(
      recorder,
      library: widget.library,
      backup: _backupHooks,
      restAlerts: widget.restAlerts,
      restLengths: widget.restLengths,
      noteAfter: _noteAfter,
      onAskCoach: _askCoach,
      onFeelKept: () => unawaited(_refreshLog()),
      health: widget.health,
    ).openPlanned(
      context,
      day,
      SessionPrescription.forDay(
        slots,
        log: _log,
        now: widget.today ?? DateTime.now(),
        unit: _units.mass,
        equipmentOf: (name) => _catalogue.find(name)?.equipment,
      ),
      massUnit: _units.mass,
      planner: _gatedPlanner,
      log: _log,
      // The summary the session ends on offers the conversation; the shell
      // still owns what opening the coach means, including both gates.
      onOpenCoach: widget.coach == null ? null : _openCoach,
      onDone: () {
        // Nothing is written back to the plan. Each slot's top set and
        // whether it moved are read off the log (SlotHistory, #4), so the
        // refreshed log below is what moves the next session's weights on,
        // signal or none.
        unawaited(_refreshSession());
        unawaited(_refreshLog());
        _afterSession();
        _clearMovedDay(day);
      },
    );
    await _refreshSession();
    await _refreshLog();
  }

  Future<void> _openSession() async {
    final recorder = widget.recorder;
    if (recorder == null) return;
    await TrackController(
      recorder,
      library: widget.library,
      backup: _backupHooks,
      restAlerts: widget.restAlerts,
      restLengths: widget.restLengths,
      noteAfter: _noteAfter,
      onAskCoach: _askCoach,
      onFeelKept: () => unawaited(_refreshLog()),
      health: widget.health,
    ).openSession(
      context,
      massUnit: _units.mass,
      planner: _gatedPlanner,
      log: _log,
      onOpenCoach: widget.coach == null ? null : _openCoach,
      onDone: () {
        unawaited(_refreshSession());
        unawaited(_refreshLog());
        _afterSession();
      },
    );
    // Also on return, not only via onDone: backing out of the screen with the
    // session still open must leave Track offering to resume it. **The session
    // only** — backing out changes no finished session, and the whole log was
    // reloaded twice per visit, once here and once in onDone.
    await _refreshSession();
  }

  /// A day brought forward lasts until it is done (O4).
  void _clearMovedDay(String day) {
    if (day != _movedDay) return;
    unawaited(_movedDays.clear());
    if (mounted) setState(() => _movedDay = null);
  }

  /// The saved workout behind [day] of [plan], or null: a day a coach built
  /// that nobody has edited, or one whose workout has been deleted.
  Future<SavedWorkout?> _workoutBehind(StandingPlan plan, String day) async {
    final id = plan.workoutFor(day);
    if (id == null) return null;
    return widget.library?.byId(id);
  }

  /// Whether the week can be changed by hand: a library to pick from and a
  /// store to save to. Not the coach switch: nothing here is an AI request.
  bool get _canEditWeek => widget.library != null && widget.plans != null;

  /// Saves [choices] as the plan, superseding the one there was.
  ///
  /// A new id each time, because that is what replacing a plan is: the one
  /// before is kept, superseded. [startedAt] carries over only when the week
  /// is still the plan it was.
  Future<StandingPlan?> _saveWeek(
    Map<int, DayChoice> choices, {
    PlanIntake? intake,
  }) async {
    final plans = widget.plans;
    if (plans == null) return null;
    final now = DateTime.now();
    final previous = _planAsLifted;
    final plan = weekOf(
      id: 'plan-${now.millisecondsSinceEpoch}',
      byWeekday: choices,
      previous: previous,
      roleOf: _roleOf,
      startedAt: previous?.startedAt ?? widget.today ?? now,
    );
    try {
      await plans.replace(plan, intake: intake);
    } on PlanException catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          e.failure == PlanFailure.notSaved
              ? 'Your week could not be saved. Nothing has changed.'
              : e.failure.message,
        );
      }
      return null;
    }
    if (!mounted) return plan;
    setState(() {
      _plan = plan;
      _planCheckedAt = now;
      _planOffline = false;
      // An answer still on its way from the server is for the plan before.
      _planReads++;
    });
    return plan;
  }

  /// *Edit the week*, and *Use my own workouts* where there is no plan:
  /// which saved workout falls on which day.
  Future<void> _editWeek() async {
    final library = widget.library;
    if (library == null) return;
    final saved = await library.all();
    if (!mounted) return;
    final plan = _planAsLifted;
    final chosen = await WeekEditorScreen.open(
      context,
      saved: saved,
      initial: plan == null ? const <int, DayChoice>{} : choicesOf(plan, saved),
    );
    if (chosen == null || !mounted) return;
    final savedPlan = await _saveWeek(chosen);
    if (savedPlan != null && mounted) setState(() => _tab = LiftTab.plan);
  }

  /// *Edit Push*: the workout behind the day, in the workouts' own editor.
  ///
  /// A day a coach built has no workout behind it yet. It is saved as one
  /// first, under the day's name, and the plan pointed at it: from then on
  /// the day is the lifter's, edited like anything else they saved.
  Future<void> _editDay(String day) async {
    final library = widget.library;
    final plan = _planAsLifted;
    if (library == null || plan == null) return;

    var workout = await _workoutBehind(plan, day);
    if (workout == null) {
      final saved = await library.all();
      final made = await library.save(
        name: uniqueWorkoutName(day, saved.map((w) => w.name)),
        movements: movementsOfDay(plan.slots[day] ?? const <MovementSlot>[]),
      );
      // Every day of that name: one of a plan's days done twice is one
      // workout done twice.
      final choices = choicesOf(plan, saved);
      for (var i = 0; i < plan.dayOrder.length; i++) {
        if (plan.dayOrder[i] == day && i < plan.weekdays.length) {
          choices[plan.weekdays[i]] = DayChoice.workout(made);
        }
      }
      if (await _saveWeek(choices) == null) {
        // The plan does not point at it, so it is nobody's: take it back
        // rather than leave a workout they never asked for.
        await library.remove(made.id);
        return;
      }
      workout = made;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkoutEditorScreen(
          library: library,
          lookup: _catalogue,
          workout: workout!,
          log: _log,
        ),
      ),
    );
  }

  /// *Swap Cable Fly*, beside a lift that has gone stale: asks the coach for
  /// something else and puts what the lifter picks in its place, from the next
  /// session on.
  ///
  /// The sheet a live session uses, with the day standing in for the session:
  /// its lifts, and no set of them done. Permission and the disclaimer come
  /// first, as they do for a plan, because the sheet asks as it opens.
  Future<void> _swapSlot(MovementSlot slot) async {
    final planner = _gatedPlanner;
    if (planner == null) return;
    if (!await _askedFirst() || !mounted) return;
    if (!await _acceptedDisclaimer() || !mounted) return;

    final plan = _planAsLifted;
    if (plan == null) return;
    final day = plan.dayOrder
        .where((d) => plan.slots[d]?.any((s) => s.id == slot.id) ?? false)
        .firstOrNull;
    if (day == null) return;
    final slots = plan.slots[day]!;
    final choice = await SwapSheet.show(
      context,
      planner: planner,
      session: Session(
        id: slot.id,
        name: day,
        startedAt: widget.today ?? DateTime.now(),
        exercises: <SessionExercise>[
          for (final (i, s) in slots.indexed)
            SessionExercise(
              id: s.id,
              name: s.movement,
              orderIndex: i,
              sets: <SessionSet>[
                for (var n = 0; n < s.sets; n++)
                  SessionSet(id: '${s.id}-$n', setNumber: n + 1),
              ],
            ),
        ],
      ),
      movement: slot.movement,
      log: _log,
      fromPlan: true,
      unit: _units.mass,
    );
    if (choice == null || !mounted) return;

    // A day that is a saved workout is changed by changing the workout.
    if (await _workoutBehind(plan, day) case final workout?) {
      final at = workout.movements.indexWhere((m) => m.name == slot.movement);
      if (at < 0) return;
      await widget.library?.update(
        workout.copyWith(
          movements: <TemplateMovement>[
            for (final (i, m) in workout.movements.indexed)
              i == at
                  ? TemplateMovement(
                      choice.name,
                      sets: choice.sets,
                      repTarget: choice.reps,
                    )
                  : m,
          ],
        ),
      );
      return;
    }

    // A day of the coach's own stays the coach's, with the one lift changed.
    // The slot keeps its role: that is what the replacement was asked to do.
    final swapped = DayChoice.kept(day, <MovementSlot>[
      for (final s in slots)
        s.id == slot.id
            ? MovementSlot(
                id: s.id,
                role: s.role,
                movement: choice.name,
                sets: choice.sets,
                reps: choice.reps,
              )
            : s,
    ]);
    final choices = choicesOf(
      plan,
      await widget.library?.all() ?? const <SavedWorkout>[],
    );
    if (!mounted) return;
    for (final (i, name) in plan.dayOrder.indexed) {
      if (name == day && i < plan.weekdays.length) {
        choices[plan.weekdays[i]] = swapped;
      }
    }
    await _saveWeek(choices);
  }

  /// Starts a session from a saved workout, every set laid out.
  ///
  /// [afterDone] is for a start that came from the plan, which has a day
  /// brought forward to put back.
  Future<void> _openWorkout(
    SavedWorkout workout, {
    VoidCallback? afterDone,
  }) async {
    final recorder = widget.recorder;
    if (recorder == null) return;
    await TrackController(
      recorder,
      library: widget.library,
      backup: _backupHooks,
      restAlerts: widget.restAlerts,
      restLengths: widget.restLengths,
      noteAfter: _noteAfter,
      onAskCoach: _askCoach,
      onFeelKept: () => unawaited(_refreshLog()),
      health: widget.health,
    ).openWorkout(
      context,
      workout,
      massUnit: _units.mass,
      planner: _gatedPlanner,
      log: _log,
      onOpenCoach: widget.coach == null ? null : _openCoach,
      onDone: () {
        unawaited(_refreshSession());
        unawaited(_refreshLog());
        _afterSession();
        afterDone?.call();
      },
    );
    // Not the workouts: this returns when Finish swaps the session for the
    // summary, before the summary teaches the workout. The row follows the
    // library's own `changes` instead.
    await _refreshSession();
  }

  /// The second answer to "Push is still open": throw it away and start the
  /// workout asked for. Only ever reached through that question — nothing
  /// discards a session without somebody saying so.
  Future<void> _discardAndStart(SavedWorkout workout) async {
    final recorder = widget.recorder;
    if (recorder == null) return;
    await recorder.discard();
    await _refreshSession();
    if (!mounted) return;
    await _openWorkout(workout);
  }

  /// *Your workouts*, from Track's *Start a session*: a saved workout, one of
  /// the starters, or a blank session.
  Future<void> _openLibrary() async {
    final library = widget.library;
    if (library == null) return;
    final outcome = await WorkoutLibraryScreen.open(
      context,
      library: library,
      lookup: ExerciseLookup(),
      log: _log,
      backup: _backup?.status,
      openSessionName: _openSessionDetail?.name,
      offerBlank: widget.recorder != null,
    );
    if (!mounted) return;
    switch (outcome) {
      case StartBlank():
        await _openSession();
      case StartWorkout(:final workout, discardingOpen: true):
        await _discardAndStart(workout);
      case StartWorkout(:final workout):
        await _openWorkout(workout);
      case ResumeOpen():
        await _openSession();
      case null:
        break;
    }
  }

  /// Every session, grouped by week — following the log as it changes.
  Future<void> _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ValueListenableBuilder<List<Session>>(
          valueListenable: _logFeed,
          builder: (context, log, _) => HistoryScreen(
            log: log,
            massUnit: _units.mass,
            now: widget.today,
            backup: _backup?.status,
            onOpen: _openPastSession,
          ),
        ),
      ),
    );
  }

  /// One movement over the whole log (R9), following it as it changes: a
  /// session opened from its list and deleted there leaves the list at once.
  Future<void> _openMovement(String name) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ValueListenableBuilder<List<Session>>(
          valueListenable: _logFeed,
          builder: (context, log, _) => ExerciseStatsScreen(
            name: name,
            log: log,
            catalogue: _catalogue.find(name),
            massUnit: _units.mass,
            now: widget.today,
            onOpenSession: _openPastSession,
          ),
        ),
      ),
    );
  }

  static final ExerciseLookup _catalogue = ExerciseLookup();

  /// A session that happened, on the summary's layout, with Edit and Delete.
  Future<void> _openPastSession(Session session) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionSummaryScreen(
          session: session,
          massUnit: _units.mass,
          // What came before it, so its bests are the bests it set then.
          log: <Session>[
            for (final s in _log)
              if (s.startedAt.isBefore(session.startedAt)) s,
          ],
          backup: _backupHooks,
          onOpenMovement: _openMovement,
          onEdit: widget.editorFor == null
              ? null
              : () => unawaited(_editPastSession(session)),
          onDelete: widget.history == null
              ? null
              : () => unawaited(_deletePastSession(session)),
        ),
      ),
    );
  }

  /// Fixes a past session with the session screen itself — the same rows,
  /// limits and input rules — then shows its page again, as it now is.
  Future<void> _editPastSession(Session session) async {
    final make = widget.editorFor;
    if (make == null) return;
    final editor = make(session.id);
    final current = await editor.current();
    if (current == null || !mounted) return;
    // In the page's place, so leaving the editor does not land on the page
    // as it was before the edit.
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ActiveSessionScreen(
          recorder: editor,
          session: current,
          editing: true,
          massUnit: _units.mass,
          planner: _gatedPlanner,
          log: _log,
          onFinished: () {
            unawaited(_refreshLog());
            _afterSession();
          },
        ),
      ),
    );
    if (!mounted) return;
    await _refreshLog();
    if (!mounted) return;
    for (final s in _log) {
      if (s.id == session.id) {
        await _openPastSession(s);
        return;
      }
    }
  }

  /// Deletes a past session, softly, with Undo. It leaves the log and every
  /// total at once, and reaches the other devices as a tombstone.
  Future<void> _deletePastSession(Session session) async {
    final history = widget.history;
    if (history == null) return;
    final confirmed = await showConfirmSheet<bool>(
      context: context,
      question: 'Delete ${session.name}?',
      explanation:
          'It comes out of your log and every total. You can undo it for a '
          'few seconds.',
      choices: <ConfirmChoice<bool>>[
        const ConfirmChoice<bool>('Keep it', false),
        ConfirmChoice<bool>.danger(
          'Delete',
          true,
          said: 'Delete ${session.name}',
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    await history.remove(session.id);
    if (!mounted) return;
    // Off the session's page, which no longer has a session.
    Navigator.of(context).pop();
    await _refreshLog();
    _afterSession();
    if (!mounted) return;
    AppToast.show(
      context,
      '${session.name} deleted.',
      actionLabel: 'Undo',
      onAction: () async {
        await history.restore(session.id);
        await _refreshLog();
        _afterSession();
      },
    );
  }

  /// A session finished or was thrown away. Finish is a checkpoint — backup
  /// runs once the summary is up, never while the session is being logged.
  void _afterSession() {
    final backup = _backup;
    if (backup == null) return;
    // Read at once, so the summary starts from "saved on this phone" with
    // this session counted as waiting rather than from a stale empty queue.
    unawaited(backup.refresh());
    backup.checkpoint();
  }

  /// Builds [child] with the live backup status, or with none.
  Widget _withBackup(Widget Function(BackupStatus? status) child) {
    final backup = _backup;
    if (backup == null) return child(null);
    return ValueListenableBuilder<BackupStatus>(
      valueListenable: backup.status,
      builder: (context, status, _) => child(status),
    );
  }
}
