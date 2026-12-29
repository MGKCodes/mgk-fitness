import 'src/core/brand.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:mgk_auth/file_local_data_owner.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_health/mgk_health.dart' show endLeftoverWorkout;
import 'package:mgk_ui/mgk_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/core/config/app_config.dart';
import 'src/core/database/app_database.dart';
import 'src/core/launch/launch_curtain.dart';
import 'src/features/auth/data/phone_training_data.dart';
import 'src/features/auth/data/supabase_auth.dart';
import 'src/features/coaching/data/ai_consent_factory.dart';
import 'src/features/coaching/data/supabase_coach.dart';
import 'src/features/coaching/data/supabase_coach_memory.dart';
import 'src/features/planning/data/cached_standing_plan_store.dart';
import 'src/features/planning/data/file_plan_cache.dart';
import 'src/features/planning/data/local_moved_day.dart';
import 'src/features/planning/data/supabase_coach_planner.dart';
import 'src/features/planning/data/supabase_standing_plan_store.dart';
import 'src/features/health/data/lift_health.dart';
import 'src/features/health/domain/health_access.dart';
import 'src/features/health/domain/session_heart.dart';
import 'src/features/legal/data/account_deletion_service.dart';
import 'src/features/home/presentation/lift_shell.dart';
import 'src/features/onboarding/data/local_intro_store.dart';
import 'src/features/onboarding/domain/intro_store.dart';
import 'src/features/onboarding/presentation/first_run_gate.dart';
import 'src/features/photos/data/camera_photo_source.dart';
import 'src/features/photos/data/drift_photo_library.dart';
import 'src/features/photos/data/supabase_photo_sync.dart';
import 'src/features/purchases/data/revenuecat_purchases.dart';
import 'src/features/purchases/domain/purchases.dart';
import 'src/features/legal/data/local_disclaimer_store.dart';
import 'src/features/settings/data/local_coach_preference.dart';
import 'src/features/settings/data/local_unit_preferences.dart';
import 'src/features/entitlement/data/local_entitlement_cache.dart';
import 'src/features/entitlement/data/supabase_entitlements.dart';
import 'src/features/entitlement/domain/entitlement.dart';
import 'src/features/settings/data/supabase_unit_preferences.dart';
import 'src/features/settings/data/unit_preferences_repository.dart';
import 'src/features/stats/data/drift_session_history.dart';
import 'src/features/sync/data/supabase_backup_remote.dart';
import 'src/features/sync/data/workout_backup.dart';
import 'src/features/tracking/data/drift_session_recorder.dart';
import 'src/features/tracking/data/drift_workout_library.dart';
import 'src/features/tracking/data/local_rest_alerts.dart';
import 'src/features/tracking/data/local_rest_lengths.dart';

/// Lift — the Flutter rewrite of Liftio.
///
/// Four tabs: Today, Plan, Coach and You (decision 0013). A build with no
/// server has no coach, and so three.
///
/// **Everything is injected here and nowhere else.** The widgets below take
/// interfaces, so a test or the preview harness passes fakes and never needs a
/// database, a network or an account.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // A build with no config is a complete offline tracker rather than a broken
  // app: `AppConfig` reads compile-time defines, and the file that supplies
  // them is gitignored because this repository is public. Missing means
  // "no server", which every surface already handles.
  final config = AppConfig.fromEnvironment();
  SupabaseClient? client;
  if (config.isConfigured) {
    try {
      final supabase = await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabasePublishableKey,
      );
      client = supabase.client;
    } on Object {
      // Reachability is not a launch requirement. Failing here would take the
      // app down over a network the lifter may not have, standing in a gym.
      client = null;
    }
  }

  // Asked before anything opens the database, which makes the file: missing
  // now means this is Lift's first launch on this phone (ADR-0006).
  final newInstall = !await liftDatabaseExists();
  final database = AppDatabase.open();

  // Health, on an iPhone. One of each for the life of the app: a workout runs
  // on through every rebuild.
  final health = defaultTargetPlatform == TargetPlatform.iOS
      ? liftHealthAccess()
      : null;
  final heart = health == null
      ? null
      : SessionHeart(workout: liftWorkout, allowed: health.asked);
  // A workout iOS kept alive after the app was closed in the middle of a
  // session. The session is still open and carries on without one.
  unawaited(endLeftoverWorkout(liftWorkoutChannel));
  runApp(
    MgkLiftApp(
      database: database,
      client: client,
      // Here and nowhere else: this is the one place a process starts.
      playLaunch: true,
      // Whose training is on this phone. Only with a server: without one
      // nobody signs in, so there is nobody to ask.
      localData: client == null
          ? null
          : LocalDataGuard(
              owner: FileLocalDataOwner(),
              data: PhoneTrainingData(
                database,
                plan: FilePlanCache(),
                heart: heart,
              ),
            ),
      // Needs both halves, like every paid path: a purchase with no server to
      // write the entitlement is a charge with nothing to show for it. And a
      // build with no store key sells nothing rather than failing — the
      // paywall says subscriptions are not open.
      purchases: (client == null || !config.canSell)
          ? null
          : RevenueCatPurchases(apiKey: config.storeKey),
      // Device-local, like the coach switch: whether this phone has met the
      // welcome and the walkthrough (ADR-0006).
      introStore: LocalIntroStore(),
      newInstall: newInstall,
      health: health,
      heart: heart,
    ),
  );
}

class MgkLiftApp extends StatelessWidget {
  const MgkLiftApp({
    super.key,
    this.database,
    this.client,
    this.purchases,
    this.localData,
    this.introStore,
    this.newInstall = false,
    this.playLaunch = false,
    this.health,
    this.heart,
  });

  /// Whether to open with the launch animation. Off unless [main] says so, so
  /// a test that pumps this widget meets the app and not a curtain over it.
  final bool playLaunch;

  /// The Health question, and the workout beside a session. Built once in
  /// `main`, like [purchases]: a workout is not lost to a rebuild. Null on
  /// Android, where there is neither.
  final HealthAccess? health;
  final SessionHeart? heart;

  /// Whose training is on this phone. Built once in `main`, like [purchases],
  /// because it remembers the answer it gave for each account.
  final LocalDataGuard? localData;

  /// Whether this install has met the welcome and the walkthrough over the
  /// app (ADR-0006). **Null opens straight on the app**, as every build did
  /// before 2.0.1: what the widget tests and the preview want, since they are
  /// not about the first open. `main` always passes one.
  final IntroStore? introStore;

  /// Whether Lift had never run on this phone before this launch: its
  /// database did not exist yet. A new install goes to the welcome without
  /// the reads that tell an upgrader from a new lifter, which on a slow first
  /// launch can run out of time and read as an upgrader (found on the
  /// emulator, 29 October 2026). False in tests and the preview.
  final bool newInstall;

  /// The store. Built once in `main` rather than here, because it holds what
  /// it has been told — who is signed in, what it last offered — and a
  /// rebuild must not forget either.
  final Purchases? purchases;

  /// The on-device database. Injected rather than reached for, so a test can
  /// pass an in-memory one — or none, in which case tracking is simply
  /// unavailable and the app still runs.
  final AppDatabase? database;

  /// Supabase. Null when unconfigured or unreachable at launch, which every
  /// surface treats as "this device only" rather than as an error.
  final SupabaseClient? client;

  @override
  Widget build(BuildContext context) {
    final db = database;
    final supabase = client;
    // One answer, read by everything that may send: the shell asks it at the
    // doors and the two clients check it before every request. It holds
    // nothing in memory that matters (the account and a file do), so a
    // rebuild making a new one loses nothing.
    final aiConsent = supabase == null
        ? null
        : createAiConsentStore(client: supabase);

    // One sign-in for the gate and the shell, so the account the welcome
    // signs in is the one the shell opens with.
    final auth = supabase == null ? null : SupabaseAuth(supabase);

    // A function, since the gate opens the shell two ways: as it is, and with
    // the walkthrough playing over it after *Get started*.
    LiftShell shell({
      bool walkthrough = false,
      VoidCallback? onWalkthroughEnded,
    }) => LiftShell(
      walkthroughOnOpen: walkthrough,
      onWalkthroughEnded: onWalkthroughEnded,
      recorder: db == null ? null : DriftSessionRecorder(db, heart: heart),
      // Fixing a past session reuses the session screen, with a recorder
      // aimed at that session instead of the open one.
      editorFor: db == null
          ? null
          : (id) => DriftSessionRecorder.editing(db, id),
      library: db == null ? null : DriftWorkoutLibrary(db),
      history: db == null ? null : DriftSessionHistory(db),
      // Device first, account when it can answer. The account half is what
      // makes units agree with Run; the device half is what makes them
      // survive a launch at all, because tracking needs no sign-in and a
      // free lifter would otherwise get the default every time.
      units: UnitPreferencesRepository(
        local: LocalUnitPreferences(),
        remote: supabase == null
            ? null
            : SupabaseUnitPreferences(client: supabase),
      ),
      // Photos live on the same on-device database, so they come and go with
      // it: no database means no camera entry point, rather than a screen
      // that cannot save what it takes.
      photos: db == null ? null : DriftPhotoLibrary(db),
      photoSource: db == null ? null : CameraPhotoSource(),
      // Needs both halves: the rows live in the local database and
      // the JPEGs go to a bucket, so one without the other is a sync
      // that can only ever do half a job.
      photoBackup: (db == null || supabase == null)
          ? null
          : SupabasePhotoSync(db, supabase),
      auth: auth,
      localData: localData,
      // **The wire that was missing until 2026-09-02.** `isEntitled` defaulted
      // to false and nothing ever passed it, so the paid half was invisible to
      // everybody — including the account that actually holds one. The server
      // knew and the screen did not.
      //
      // The cache is what stops a bad connection reading as "has not paid".
      // It grants nothing: the coach function re-reads `core.entitlements`
      // under `service_role` before spending, so the worst a stale `true` buys
      // is a nicer-looking app and a refusal.
      entitlements: supabase == null
          ? null
          : EntitlementGate(
              source: SupabaseEntitlements(client: supabase),
              cache: LocalEntitlementCache(),
            ),
      purchases: purchases,
      sync: (db == null || supabase == null)
          ? null
          : WorkoutBackup(db, SupabaseBackupRemote(supabase)),
      // The mark stays absent rather than inert when there is no server.
      coach: supabase == null
          ? null
          : SupabaseCoach(supabase, consent: aiConsent),
      // Reading back what was already said. Paired with `coach` rather than
      // gated separately: there is no build that can hold a conversation but
      // must not be shown it.
      transcript: supabase == null ? null : SupabaseCoachTranscript(supabase),
      // Not gated on the entitlement the way the coach is: somebody who has
      // stopped paying must still be able to read what was stored about them
      // and delete it.
      coachMemory: supabase == null ? null : SupabaseCoachMemory(supabase),
      // Device-local and unconditional: whether the coach is shown at all,
      // which works with no account and no server — and a build with no
      // Supabase has no coach to switch off, which the shell reads from
      // `coach` being null rather than from this.
      coachPreference: LocalCoachPreference(),
      // The yes itself, on the account (issue #10). Turning the switch above
      // off takes it back.
      aiConsent: aiConsent,
      // Device-local too: the medical disclaimer is accepted once on this
      // phone, before the coach or a plan is first used.
      disclaimers: LocalDisclaimerStore(),
      // Device-local, like the coach switch above: a buzz and a habit, with
      // no account or server involved in either.
      restAlerts: LocalRestAlerts(),
      restLengths: LocalRestLengths(),
      health: health,
      // Paired with `auth` rather than gated separately: deletion is
      // meaningless without an account and impossible without a server,
      // and both of those are the same `supabase` being non-null.
      deleter: supabase == null
          ? null
          : AccountDeletionService(client: supabase),
      planner: supabase == null
          ? null
          : SupabaseCoachPlanner(supabase, consent: aiConsent),
      // With a copy on the phone, so today's planned session is on Track
      // with no signal at the gym — and shown before the server is asked.
      plans: supabase == null
          ? null
          : CachedStandingPlanStore(
              remote: SupabaseStandingPlanStore(supabase),
              cache: FilePlanCache(),
              account: () => supabase.auth.currentUser?.id,
            ),
      // Device-local: bringing a day forward is a choice on this phone for
      // one day, not a plan edit.
      movedDays: LocalMovedDay(),
    );

    return MaterialApp(
      title: kProductName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      // Over the navigator, so the curtain covers whatever the app opens on,
      // and the app under it is the same one before and after.
      builder: (context, child) => LaunchCurtain(
        enabled: playLaunch,
        child: child ?? const SizedBox.shrink(),
      ),
      home: switch (introStore) {
        null => shell(),
        final IntroStore store => FirstRunGate(
          store: store,
          auth: auth,
          newInstall: newInstall,
          // Any training on the phone, the same check that decides whether a
          // phone has an owner to ask about. It counts a phone it cannot read
          // as holding something, which is the direction this gate wants too.
          hasTraining: db == null
              ? null
              : () async => !(await PhoneTrainingData(db).isEmpty()),
          app: ({required walkthrough, required onWalkthroughEnded}) => shell(
            walkthrough: walkthrough,
            onWalkthroughEnded: onWalkthroughEnded,
          ),
        ),
      },
    );
  }
}
