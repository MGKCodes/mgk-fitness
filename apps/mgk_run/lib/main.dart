import 'dart:async';

import 'src/core/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/core/config/app_config.dart';
import 'src/dev/dev_persona.dart';
import 'src/dev/dev_seed.dart';
import 'src/core/database/app_database.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'src/features/auth/presentation/auth_gate.dart';
import 'src/features/settings/data/supabase_unit_settings.dart';
import 'src/features/coaching/data/coach_memory_drift_store.dart';
import 'src/features/coaching/data/coach_memory_mirror.dart';
import 'src/features/coaching/data/coach_service.dart';
import 'src/features/coaching/data/drift_plan_store.dart';
import 'src/features/coaching/data/drift_screen_words_store.dart';
import 'src/features/coaching/data/screen_words_client.dart';
import 'src/features/coaching/data/supabase_plan_backup.dart';
import 'src/features/coaching/data/consented_backups.dart';
import 'src/features/health/data/channel_run_workout.dart';
import 'src/features/health/data/health_warm_up.dart';
import 'src/features/history/data/consented_run_backup.dart';
import 'src/core/supabase/uploads.dart';
import 'src/features/settings/data/backup_consent_factory.dart';
import 'src/features/settings/data/file_backup_answer_notes.dart';
import 'src/features/settings/data/supabase_account_backup.dart';
import 'src/features/settings/domain/account_backup.dart';
import 'src/features/auth/data/auth_repository.dart';
import 'src/features/settings/data/backup_eraser.dart';
import 'src/features/settings/data/backup_health_factory.dart';
import 'src/features/settings/data/file_profile_photo.dart';
import 'src/features/settings/data/phone_runner_data.dart';
import 'package:mgk_auth/file_local_data_owner.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'src/features/settings/presentation/phone_scope.dart';
import 'src/features/onboarding/data/intro_store_factory.dart';
import 'src/features/coaching/data/revenuecat_purchases.dart';
import 'src/features/history/data/drift_run_repository.dart';
import 'src/features/history/data/reported_run_backup.dart';
import 'src/features/history/data/run_editor.dart';
import 'src/features/history/data/supabase_restore.dart';
import 'src/core/launch/launch_curtain.dart';
import 'src/features/history/data/supabase_run_backup.dart';
import 'src/features/recording/data/basemap_cache.dart';
import 'src/features/recording/data/geolocator_location_source.dart';
import 'src/features/recording/data/platform_live_readout.dart';
import 'src/features/recording/data/recording_run_recorder.dart';
import 'src/features/recording/data/run_recovery.dart';
import 'src/features/voice/data/file_voice_setting.dart';
import 'src/features/voice/data/clip_run_speaker.dart';
import 'src/features/voice/data/clip_voice.dart';
import 'src/features/voice/data/plugin_line_player.dart';
import 'src/features/voice/data/plugin_run_speaker.dart';
import 'src/features/voice/domain/run_speaker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final configured = AppConfig.current.isConfigured;
  if (configured) {
    await Supabase.initialize(
      url: AppConfig.current.supabaseUrl,
      publishableKey: AppConfig.current.supabasePublishableKey,
    );
  }

  // Before anything reads the log: a run the last launch never got to
  // finish — an iOS memory kill, an Android task swipe, a reboot, a crash —
  // is still on disk (rule 1) and otherwise sits there unseen forever. See
  // `run_recovery.dart`. Database init and this hook live here rather than
  // in `home_shell.dart` on purpose: this runs once, ahead of every screen
  // and every persona, rather than depending on which shell happens to build.
  final db = configured ? AppDatabase.open() : null;
  if (db != null) await recoverInterruptedRun(db);
  // iOS keeps a workout session going after its app is killed. The run it was
  // for has just been settled above. Never waited for.
  unawaited(endLeftoverWorkout());
  runApp(
    RunioApp(
      isConfigured: configured,
      database: db,
      phone: db == null ? null : _phoneServices(db),
      // Here and nowhere else: this is the one place a process starts.
      playLaunch: true,
    ),
  );

  // The map around the runner, loaded before they ask for one. After the first
  // frame is on its way, and never awaited: it is a convenience, and a launch
  // must not wait on a tile server.
  if (configured && AppConfig.current.hasBasemap && !kIsWeb) {
    BasemapWarmUp(
      urlTemplate: AppConfig.current.mapTileUrlTemplate,
      cache: basemapCache(),
      position: _lastKnownPosition,
    ).start();
  }
}

/// Where the phone last knew it was, without asking for anything.
///
/// **Never a prompt, and never a fix.** A runner who has not allowed location
/// is not asked here, on a screen that has not said why; and the last known
/// position is read rather than a new one taken, so opening the app switches
/// no GPS on. Null on either count, and the warm-up then does nothing.
Future<LatLng?> _lastKnownPosition() async {
  final LocationPermission permission = await Geolocator.checkPermission();
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    return null;
  }
  final Position? last = await Geolocator.getLastKnownPosition();
  return last == null ? null : LatLng(last.latitude, last.longitude);
}

/// The phone's own stores, made once for the life of the app.
///
/// The owner record is threaded into the consent store so a yes stops applying
/// while the training belongs to another account, and the same consent, push
/// record and intro marker the app reads are the ones an erase clears.
PhoneServices _phoneServices(AppDatabase db) {
  final LocalDataOwnerStore owner = FileLocalDataOwner();
  // Kept in step with the account: backup turned off on one phone is off on
  // all of them (ADR-0054). A row the server refuses for that reason is not a
  // backup that failed.
  final consent = AccountBackupConsent(
    phone: createBackupConsentStore(owner: owner),
    account: const SupabaseAccountBackup(),
    notes: FileBackupAnswerNotes(),
    signedIn: () => const AuthRepository().currentUserId,
  );
  Uploads.of(Supabase.instance.client).whenRefused = consent.isOff;
  final backupHealth = createBackupHealthStore();
  final intro = createIntroStore();
  final data = PhoneRunnerData(
    db: db,
    photo: const FileProfilePhoto(),
    intro: intro,
    consent: consent,
    backupHealth: backupHealth,
  );
  return PhoneServices(
    consent: consent,
    backupHealth: backupHealth,
    intro: intro,
    // Made here rather than in the gate, so the account screens can reach the
    // same instance the gate identifies and detaches.
    purchases: AppConfig.current.canSell ? RevenueCatPurchases() : null,
    localData: LocalDataGuard(owner: owner, data: data),
    coachMemory: data,
  );
}

/// Root of the Runio app.
class RunioApp extends StatelessWidget {
  const RunioApp({
    super.key,
    required this.isConfigured,
    this.database,
    this.phone,
    this.playLaunch = false,
  });

  /// Whether to open with the launch animation. Off unless [main] says so, so
  /// a test that pumps this widget meets the app and not a curtain over it.
  final bool playLaunch;

  /// Whether Supabase config was supplied at build time. When false the app
  /// shows [ConfigMissingScreen] instead of trying to reach a backend.
  final bool isConfigured;

  /// The on-device database — the offline-first source of truth for recording.
  /// Null when the app is unconfigured.
  final AppDatabase? database;

  /// The phone's own stores. Null exactly when [database] is.
  final PhoneServices? phone;

  @override
  Widget build(BuildContext context) {
    final db = database;
    final phone = this.phone;
    return MaterialApp(
      title: kProductName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      builder: (context, child) {
        Widget app = child ?? const SizedBox.shrink();
        // Above the navigator, so a route pushed from anywhere -- deleting the
        // account from Privacy & legal, say -- reaches the same stores.
        if (phone != null) app = PhoneScope(phone: phone, child: app);
        // Over everything, the navigator included: the app loads underneath
        // while the mark becomes the word.
        return LaunchCurtain(enabled: playLaunch, child: app);
      },
      home: isConfigured && db != null && phone != null
          ? _AppRoot(db: db, phone: phone)
          : const ConfigMissingScreen(),
    );
  }
}

/// The signed-in app, and the one place a debug [DevPersona] is swapped in.
///
/// In a release build this is a straight pass-through to [AuthGate] with the
/// real sources: [kDebugMode] is a compile-time false, so the listener, the
/// seeding and every branch below fold away and the seed code is tree-shaken
/// out of the bundle entirely.
class _AppRoot extends StatefulWidget {
  const _AppRoot({required this.db, required this.phone});

  final AppDatabase db;
  final PhoneServices phone;

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  /// One for the app: the plugin under it is one channel.
  /// The recorded voice, and the phone's own for a line it has no clip for.
  final RunSpeaker _speaker = ClipRunSpeaker(
    audioFor: ClipVoice().audioFor,
    player: PluginLinePlayer(),
    fallback: PluginRunSpeaker(),
  );

  DevPersona? _persona;

  /// Held rather than created in [build]: a future rebuilt on every frame would
  /// re-seed the stores continuously, and the plan the runner is looking at
  /// would be replaced underneath them.
  Future<DevSeed>? _seed;

  @override
  void initState() {
    super.initState();
    if (!kDebugMode) return;
    // Read directly rather than through _onPersona: setState is not allowed
    // during initState, and there is nothing to rebuild yet anyway.
    _persona = devPersona.value;
    final persona = _persona;
    if (persona != null) _seed = buildDevSeed(persona);
    devPersona.addListener(_onPersona);
  }

  @override
  void dispose() {
    if (kDebugMode) devPersona.removeListener(_onPersona);
    super.dispose();
  }

  void _onPersona() {
    final next = devPersona.value;
    if (next == _persona) return;
    setState(() {
      _persona = next;
      _seed = next == null ? null : buildDevSeed(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final seeding = _seed;
    if (seeding == null) return _gate(null);
    return FutureBuilder<DevSeed>(
      future: seeding,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // A seed that failed to build falls back to the real app rather than to
        // a broken one — and the throw is the validator refusing a fixture,
        // which is a bug in the fixture, not something to hide behind.
        return _gate(snapshot.data);
      },
    );
  }

  /// The app wired to real sources, or to [seed]'s when a persona is on.
  Widget _gate(DevSeed? seed) {
    final db = widget.db;
    // One consent store, shared by every backup. Made once in `main` rather
    // than inside each wrapper so all three read the same answer — three
    // stores could disagree, and the disagreement would be silent.
    final consent = widget.phone.consent;
    // Where a failed push is written down. Read in two places now: Settings,
    // which builds its own store from the same factory over the same file, and
    // Profile's backup line, which is threaded the store from here.
    //
    // This comment used to say the opposite — that nothing else read it and
    // threading it through the shell would mean four widgets holding a
    // dependency only the last of them uses. That was true until Profile had a
    // reason to ask where the runner's training actually is.
    final backupHealth = widget.phone.backupHealth;
    // Gated at construction: nothing below ever holds an ungated backup, so
    // there is no call path that can skip the check.
    //
    // The reporter sits *inside* the gate, so it only ever sees pushes consent
    // allowed. A run that was not sent because the runner declined is not a
    // failure and must not be reported as one — the switch is working.
    final runBackup = seed == null
        ? ConsentedRunBackup(
            inner: ReportedRunBackup(
              inner: SupabaseRunBackup(db: db),
              health: backupHealth,
            ),
            consent: consent,
          )
        : null;
    // Pulls anything missing back down — a reinstall, or a new phone. Gated on
    // consent inside, and best-effort: it runs over a connection nobody
    // promised, and every write is repeatable so a partial pull continues next
    // launch rather than starting again.
    final restore = seed == null
        ? SupabaseRestore(db: db, consent: consent)
        : null;
    return AuthGate(
      // A key per persona, so switching rebuilds the shell rather than reusing
      // it: HomeShell builds its repositories once into `late final` fields, so
      // a swapped store would otherwise be ignored until the next launch.
      key: ValueKey<DevPersona?>(seed?.persona),
      recorderFactory: () => RecordingRunRecorder(
        source: GeolocatorLocationSource(),
        db: db,
        workout: ChannelRunWorkout(),
        // Same persona rule as the plan below: invented runs never reach the
        // shared project.
        backup: runBackup,
      ),
      // The run's distance, time and pace on the lock screen: a Live Activity
      // on the iPhone, a notification on Android.
      liveReadout: const PlatformLiveReadout(),
      // iPhone only: elsewhere there is nothing to ask, and Start must not wait
      // to find that out.
      workoutWarmUp: defaultTargetPlatform == TargetPlatform.iOS
          ? HealthWarmUp()
          : null,
      speaker: _speaker,
      voiceSetting: FileVoiceSetting(),
      // **The log is read from the phone** (ADR-0023). This was Supabase, which
      // meant a recorded run appeared only if it had been mirrored — so
      // declining backup, or losing a push, made a runner's own runs invisible
      // to them on the device that held them. Drift is the source of truth for
      // a run (rule 1) and is now also what the log is read from.
      historySource: seed?.history ?? DriftRunRepository(db).fetchRuns,
      // Adding and correcting runs. Local write first, then the mirror, and the
      // mirror is now only a mirror: the log shows the run either way.
      // `runBackup` is already the consent-gated wrapper (or null for a
      // persona), so this cannot reach Supabase without permission.
      runEditor: RunEditor(db: db, backup: runBackup),
      restore: restore,
      consentStore: consent,
      backupHealth: backupHealth,
      // What makes withdrawing consent honest rather than a pause. Null
      // for a persona, by the same rule as every other line here: invented
      // data never reaches the shared project, so there is nothing of the
      // runner's to erase from it.
      eraser: seed == null ? BackupEraser() : null,
      coach: CoachService(),
      planClient: CoachService(),
      // The plan is owned by the on-device database; Supabase only
      // mirrors it (CLAUDE.md rule 1).
      planStore: seed?.planStore ?? DriftPlanStore(db),
      // **A persona never reaches Supabase.** No backup and no mirror while one
      // is on: invented runs pushed to the shared project would be
      // indistinguishable from the runner's own, and there would be nothing to
      // tell them apart by afterwards.
      planBackup: seed == null
          ? ConsentedPlanBackup(inner: SupabasePlanBackup(), consent: consent)
          : null,
      // Same ownership as the plan: the coach's memory is the device's,
      // and Supabase only mirrors it. A transcript is the runner's own
      // words about their body (CLAUDE.md rule 6), so it stays local
      // and the mirror is best-effort.
      memoryStore: seed?.memoryStore ?? DriftCoachMemoryStore(db),
      // The transcripts are the most sensitive thing Runio holds — the
      // runner's own sentences about their body — so this is the gate that
      // matters most, and it was the last of the three to get one.
      memoryMirror: seed == null
          ? ConsentedMemoryMirror(
              inner: SupabaseCoachMemoryMirror(),
              consent: consent,
            )
          : null,
      // The few words the coach has on the app's own screens. Kept on this
      // phone and never mirrored. Not for a persona: invented runs are not
      // sent to be written about, nor kept beside the runner's own.
      screenWords: seed == null ? SupabaseScreenWordsClient() : null,
      screenWordsStore: seed == null ? DriftScreenWordsStore(db) : null,
      // The display unit lives in the shared user_settings row, so it
      // follows the runner across to Liftio.
      unitSettings: SupabaseUnitSettings(),
      // The same marker an erase clears the name from. Two stores over one
      // file is a race.
      introStore: widget.phone.intro,
      // Whose training is on this phone. Not asked for a persona, whose runs
      // are invented and live in memory: there is nobody's training to guard.
      localData: seed == null ? widget.phone.localData : null,
      purchases: widget.phone.purchases,
    );
  }
}

/// Shown when the app was built without Supabase configuration.
class ConfigMissingScreen extends StatelessWidget {
  const ConfigMissingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.settings_outlined, size: 48),
              const SizedBox(height: 16),
              Text(
                'Configuration missing',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Build with '
                '--dart-define-from-file=config/app_config.json.\n'
                'See config/app_config.example.json.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
