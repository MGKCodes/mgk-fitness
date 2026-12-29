import '../../../core/brand.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/form_pieces.dart';
import '../../auth/presentation/photo_page.dart';
import '../../coaching/presentation/run_paywall.dart' show StatementSheet;
import '../../legal/data/account_deletion_service.dart';
import '../../legal/domain/account_deleter.dart';
import '../../legal/presentation/legal_screen.dart';
import '../../../dev/dev_coach_model_controls.dart';
import '../../../dev/dev_persona_controls.dart';
import '../data/backup_consent_factory.dart';
import '../data/backup_eraser.dart';
import '../data/backup_health_factory.dart';
import '../domain/account_backup.dart';
import '../domain/backup_consent.dart';
import '../domain/backup_health.dart';
import '../../health/domain/workout_source.dart';
import '../../coaching/domain/coach_subscription.dart';
import '../../coaching/data/entitlement_repository.dart';
import '../../onboarding/domain/intro_store.dart';
import '../../onboarding/domain/walkthrough_script.dart' show kShowMeAround;
import 'permissions_screen.dart';
import 'account_screen.dart';
import 'backup_screen.dart';
import 'avatar.dart';
import '../domain/profile_photo.dart';
import '../data/file_profile_photo.dart';
import '../../legal/domain/legal_urls.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import 'permissions_section.dart';
import 'settings_pieces.dart';
import '../domain/unit_settings.dart';

/// The shipped version, shown at the foot of Settings.
///
/// A committed constant rather than a read of the bundle: the app takes no
/// dependency it does not need, and the preview harness has no bundle to read.
/// **Keep it in step with `version:` in pubspec.yaml**, which
/// `app_version_test.dart` holds it to.
const String kAppVersion = '2.0.0';

/// Settings: **everything about the app rather than about the running.**
///
/// This is where a control belongs if it is not itself training — who is signed
/// in, how distances read, what the app promises about the data, and how to
/// leave. Profile used to lead with the signed-in address and a joined-on date;
/// those are account facts, so they are here, and Profile is about runs.
///
/// There is no row through to Profile any more. Profile is a tab — a row here
/// pointing at a page one tap away was a leftover from when it was not.
///
/// ## The order is a decision, not the order these were written in
///
/// Build 12's field test called this screen disorganised, and the specific
/// complaint underneath that word was that it read as **one undifferentiated
/// list**: the fold fell somewhere in the middle of it, and consent, the
/// permissions and the account all sat below the fold with nothing to mark
/// them out. Headings existed, but every heading looked like every other one,
/// so seven of them in a column read as no structure at all.
///
/// So the page is four **bands**, separated by rules — the only separator on
/// the screen, which is what makes it mean something. Inside a band, headings
/// separate sections; between bands, a rule does. The bands descend by how
/// much of the runner's record each one decides:
///
///  1. **Where you stand** — the name, and either the account or the plain
///     statement that there is not one. It leads because nothing below it can
///     be judged without it: whether backup can be switched on at all depends
///     on whether there is an account, and this is the band that says.
///  2. **What the app may do with your running** — backup consent, then what
///     the app is allowed to read off the phone. The two decisions on this
///     screen with any weight, and the two a runner comes back here to check.
///  3. **What neither of those touches** — how a distance is printed, and what
///     the app says about itself. Reversible in a tap, consequential to
///     nothing, and correspondingly far down.
///  4. **Leaving** — one row, alone, at the foot.
///
/// **Band 4 is the exception that proves the ordering.** Ranked by consequence
/// it would come first: deleting the account decides more about the record
/// than anything else here. It is last because it is the only control on this
/// screen that cannot be undone, and an irreversible control is placed by the
/// cost of reaching it *by accident* rather than by its importance. The danger
/// tint is the same argument in colour (ADR-0009), and the confirmation screen
/// behind it is the same argument again.
///
/// **Backup consent moved up a band rather than down.** ADR-0012's cost
/// function turns on the question not being something a runner has to go
/// looking for, and this switch is also where consent is *withdrawn* — which
/// must be at least as easy as giving it was. It used to sit below the unit
/// picker, below a rule, below the fold. Band 2 puts it in the first
/// screenful, directly under the block that says whether there is an account
/// for a grant to attach to: strictly more findable than before, and now
/// beside the thing it depends on.
///
/// Takes its dependencies as parameters like every other screen here, so it
/// renders against fakes in tests and the preview harness.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.unit,
    required this.settings,
    this.onUnitChanged,
    this.memberSince,
    this.appVersion = kAppVersion,
    this.auth = const AuthRepository(),
    this.deleter = const AccountDeletionService(),
    this.consentStore,
    this.backupHealthStore,
    this.eraser,
    this.eraseThisPhone,
    this.onBackupGranted,
    this.health,
    this.introStore,
    this.onNameChanged,
    this.ensureAccount,
    this.entitlements = const SupabaseEntitlements(),
    this.photoStore = const FileProfilePhoto(),
    this.onShowAround,
    this.spokenCues = false,
    this.onSpokenCues,
  });

  /// Whether cues are spoken during a run.
  final bool spokenCues;

  /// Turns them on and off. Null hides the row.
  final ValueChanged<bool>? onSpokenCues;

  /// *Show me around*: Settings closes and the tour plays again from the top
  /// over the shell (ADR-0050). **Null hides the row**, for a Settings with no
  /// shell under it to walk through.
  final VoidCallback? onShowAround;

  /// Where workouts recorded elsewhere come from.
  ///
  /// Injected so a test can supply a fake, and defaulted to the real HealthKit
  /// reader so the screen works on a device without this being threaded through
  /// the whole app first. Worth wiring properly at the shell once more than one
  /// screen needs it.
  final WorkoutSource? health;

  /// The unit currently in effect.
  final UnitSystem unit;

  final UnitSettings settings;

  /// Called once the new unit is stored, so the app around this screen can
  /// re-render in the chosen units.
  final ValueChanged<UnitSystem>? onUnitChanged;

  /// When the runner's record starts — their first recorded run. Null when they
  /// have not run yet, which simply drops the line rather than inventing a date.
  final DateTime? memberSince;

  /// Shown at the foot of the page. Injectable so a build that reads the real
  /// bundle version can pass it in; [kAppVersion] is the committed fallback.
  final String appVersion;

  final AuthRepository auth;
  final AccountDeleter deleter;

  /// Where the profile photo is kept. It never leaves the phone — see
  /// [ProfilePhotoStore] for why that is a rule rather than an omission.
  final ProfilePhotoStore photoStore;

  /// Read to **print** where the runner stands, never to unlock anything.
  ///
  /// The coach's own gate is the server's; this screen only ever draws a
  /// sentence. See [CoachSubscription].
  final EntitlementRepository entitlements;

  /// Where the backup answer lives. Defaults to the platform store.
  final BackupConsentStore? consentStore;

  /// Where the last push's outcome was written down. Defaults to the platform
  /// store, which is the same file `main.dart` hands the backup — this screen
  /// and the push path find it through the factory rather than by being wired
  /// to each other, exactly as they already do for consent. Naming it
  /// `backupHealthStore` rather than `healthStore` because [health] on this
  /// screen is HealthKit, and two unrelated meanings of "health" one field
  /// apart is a trap.
  final BackupHealthStore? backupHealthStore;

  /// Removes what is already stored when consent is withdrawn. Null skips the
  /// erase, which is what the preview harness wants.
  final BackupErasure? eraser;

  /// Removes everything of the runner's from **this phone** -- the training,
  /// the photo, the name, the backup answer -- for "Also remove my data from
  /// this phone" when signing out. Null hides the option, which is what the
  /// preview harness and tests that are not about it want.
  ///
  /// The other half of [eraser], and deliberately a separate control: that one
  /// empties the backup and keeps the phone, this one empties the phone and
  /// leaves the backup alone.
  final Future<void> Function()? eraseThisPhone;

  /// Pushes what this phone already holds, once consent has just been given.
  ///
  /// **Granting used to write the answer and stop.** `backfill()` had exactly
  /// two callers, both at launch inside `HomeShell`, so a runner who created an
  /// account in Settings and turned backup on uploaded nothing at all -- not
  /// then, and not until the next cold start. They had said yes and watched
  /// nothing happen, which is the same evidence as a backup that does not work.
  final Future<void> Function()? onBackupGranted;

  /// The other home for the runner's name — the one that answers when there is
  /// no account.
  ///
  /// **The name row used to write to auth metadata and nowhere else**, which
  /// made it useless to exactly the people who had just supplied a name: a
  /// runner with no account saw "Nothing in particular" under a heading that
  /// only appeared if they had already been running, and any correction they
  /// made went into a session that did not exist. The intro records the name
  /// against the install; this is that same store, so the row reads and writes
  /// what the coach is actually using.
  ///
  /// Null keeps an edit in memory for the session.
  final IntroStore? introStore;

  /// Reports a changed name upwards, so the shell that opened this screen stops
  /// handing the coach the old one. Signed in, the auth stream would eventually
  /// say so; signed out there is no stream to say anything.
  final ValueChanged<String?>? onNameChanged;

  /// Raises sign-up and resolves true once there is a session.
  ///
  /// **Backup is the second gate an account stands at**, alongside asking for a
  /// plan. Everything else here works with nobody signed in, because the
  /// on-device database is the source of truth (CLAUDE.md rule 1) — but a
  /// backup switch is a promise to put this runner's data somewhere it can be
  /// attributed to them, and with no account there is no such place. The switch
  /// would have flipped on, written consent, and mirrored nothing.
  ///
  /// Null means the caller has already decided an account is not required —
  /// the preview harness and tests that are not about this.
  final Future<bool> Function()? ensureAccount;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late UnitSystem _unit = widget.unit;
  bool _saving = false;

  /// What the coach calls them. Held in state rather than read from the
  /// repository on every build so the row updates the moment it is changed,
  /// without waiting on an auth event to come back round.
  ///
  /// Seeded from the account, then topped up from the install store once that
  /// read comes back — see [_loadName]. Starting from the account rather than
  /// waiting for both means the row is right immediately for anybody signed in
  /// and right one frame later for anybody not.
  late String? _name = widget.auth.currentName;

  late final IntroStore _introStore =
      widget.introStore ?? InMemoryIntroStore(done: true);

  late final BackupConsentStore _consentStore =
      widget.consentStore ?? createBackupConsentStore();
  BackupConsent _consent = BackupConsent.unknown;
  bool _consentBusy = false;

  /// Backup is off here because another phone turned it off (ADR-0054).
  bool _offElsewhere = false;

  /// Backup is off and what was stored has still to be deleted.
  bool _deleteOwed = false;

  late final BackupHealthStore _backupHealthStore =
      widget.backupHealthStore ?? createBackupHealthStore();
  BackupHealth _backupHealth = const BackupHealth();

  @override
  void initState() {
    super.initState();
    unawaited(_loadConsent());
    unawaited(_loadBackupHealth());
    unawaited(_loadName());
    unawaited(_loadSubscription());
    unawaited(_loadLocation());
    unawaited(_loadPhoto());
  }

  /// The avatar, read once and held so it can be drawn synchronously. An
  /// avatar that resolves a Future rebuilds into place after the rest of the
  /// screen has drawn, which reads as a flicker.
  File? _photo;

  Future<void> _loadPhoto() async {
    final File? f = await widget.photoStore.read();
    if (!mounted) return;
    setState(() => _photo = f);
  }

  /// The support page, which has been live and CI-pinned the whole time with
  /// nothing in the app pointing at it.
  Future<void> _openSupport() async {
    final Uri uri = Uri.parse(kSupportUrl);
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!mounted) return;
    // Says where it is when the browser will not open. A dead support link is
    // worse than a long one — the same reasoning as LegalScreen's terms row.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open support. It is at $uri')),
    );
  }

  /// An email to support with the app and the version already in it, for the
  /// runner who has found something wrong and will never open GitHub.
  Future<void> _reportProblem() async {
    final Uri uri = problemReportUri(
      to: kSupportEmail,
      product: kProductName,
      version: widget.appVersion,
      system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
    if (await launchUrl(uri)) return;
    if (!mounted) return;
    // No mail app on the phone. The address is the whole of what they need.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No email app opened. Write to $kSupportEmail'),
      ),
    );
  }

  /// The app's code, in the public repository.
  Future<void> _openSource() async {
    final Uri uri = sourceCodeUri('mgk_run');
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open the code. It is at $uri')),
    );
  }

  /// Null until the read lands, which is not the same as [CoachSubscription.none]
  /// — one means "we have not looked yet", the other "you have nothing". The
  /// row draws nothing at all while it is null, because a settings screen that
  /// flashes *Free* at a paying subscriber for half a second is worse than one
  /// that takes half a second to fill in.
  CoachSubscription? _subscription;

  Future<void> _loadSubscription() async {
    final CoachSubscription read = await widget.entitlements.subscription();
    if (!mounted) return;
    setState(() => _subscription = read);
  }

  /// Fills in the name for a runner whose account does not hold one.
  ///
  /// The account wins where it has an answer: it is what travels between
  /// devices and what every other reader consults. The install store answers
  /// for the ordinary new case, where there is no account at all.
  Future<void> _loadName() async {
    if (_name != null) return;
    final local = await _introStore.readName();
    if (!mounted || local == null) return;
    setState(() => _name = local);
  }

  Future<void> _loadConsent() async {
    final value = await _consentStore.read();
    final (bool off, bool owed) = switch (_consentStore) {
      final AccountBackupConsent account => (
        await account.turnedOffElsewhere(),
        await account.deleteIsOwed(),
      ),
      _ => (false, false),
    };
    if (!mounted) return;
    setState(() {
      _consent = value;
      _offElsewhere = off;
      _deleteOwed = owed;
    });
  }

  /// Read once on open rather than watched. The backup writes this file from
  /// the push path, which does not run while somebody is sitting on Settings,
  /// so there is nothing to keep up with.
  Future<void> _loadBackupHealth() async {
    final value = await _backupHealthStore.read();
    if (mounted) setState(() => _backupHealth = value);
  }

  /// Granting starts the mirror. Withdrawing stops it AND removes what is
  /// already stored — a switch that only stopped future uploads would be a
  /// pause dressed up as a withdrawal.
  ///
  /// **Granting needs an account first.** The mirror writes rows attributed to
  /// a user; with nobody signed in there is nothing to attribute them to, so
  /// the switch would have read "On" while every push failed on a row-level
  /// policy — the exact shape of promise this section exists to stop the app
  /// making. Withdrawal is never gated: consent must be at least as easy to
  /// take back as it was to give, and somebody who is not signed in has by
  /// definition nothing left to withdraw anyway.
  Future<void> _setConsent(BackupConsent next) async {
    if (_consentBusy || next == _consent) return;

    // Before the optimistic flip below, not after it. Asked afterwards, the
    // switch would slide to On, raise a sign-up, and then have to slide back
    // when it was refused — which reads as the app changing its mind.
    if (next == BackupConsent.granted && !widget.auth.isSignedIn) {
      final signedIn =
          await (widget.ensureAccount?.call() ?? Future<bool>.value(true));
      // The gate pushed a route and awaited it, so this screen may be gone.
      if (!signedIn || !mounted) return;
    }

    setState(() {
      _consent = next;
      _consentBusy = true;
    });
    // Before the erase, so uploads stop here and are refused from any other
    // phone by the time it runs (ADR-0054).
    final account = widget.auth.currentUserId;
    await _consentStore.write(next);
    // Somebody else's by now: what follows would be done to their account.
    final left = widget.auth.currentUserId != account;

    var erased = true;
    if (left) {
      // Still owed to the account that asked.
    } else if (next == BackupConsent.declined) {
      if (widget.eraser case final BackupErasure eraser) {
        erased = switch (_consentStore) {
          final AccountBackupConsent account => await account.deleteStored(
            eraser.eraseAll,
          ),
          _ => await eraser.eraseAll(),
        };
      }
    } else if (next == BackupConsent.granted) {
      // After the consent write, never before: the mirror reads consent on
      // every call, so a backfill started first would push under an answer that
      // had not been recorded yet.
      await widget.onBackupGranted?.call();
    }
    final owed = switch (_consentStore) {
      final AccountBackupConsent account => await account.deleteIsOwed(),
      _ => false,
    };
    if (!mounted) return;
    setState(() {
      _consentBusy = false;
      _deleteOwed = owed;
    });
    // Where the app will try again, it says so by the switch until it has.
    if (!erased && !owed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Backup is off, but your stored data could not be removed. '
            'Try again when you have a connection.',
          ),
        ),
      );
    }
  }

  Future<void> _select(UnitSystem unit) async {
    if (unit == _unit || _saving) return;
    setState(() {
      _unit = unit;
      _saving = true;
    });
    // save() is contractually non-throwing and writes locally first, so the
    // choice holds even with no network — no failure branch to show here.
    await widget.settings.save(unit);
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onUnitChanged?.call(unit);
  }

  /// Changes what the coach calls this runner.
  ///
  /// The intro accepts any name at all, on the grounds that a name is not a
  /// format and every rule that rejects one rejects somebody real. That is only
  /// a fair trade if a typo can be put right afterwards, and until this existed
  /// it could not be: the name was written once at sign-up and read back
  /// forever, in the coach's brief, on every screen that greets them.
  ///
  /// Cleared rather than rejected when left blank, so "do not use a name" is a
  /// reachable answer rather than a validation error.

  /// What Geolocator says right now, for the Permissions row's value.
  ///
  /// Read here as well as inside `PermissionsSection` rather than plumbed down
  /// from it: the index shows the value without opening the screen that owns
  /// it, so the index has to be able to ask. It is one cheap platform call on
  /// a screen that is already doing three.
  LocationPermission? _location;

  Future<void> _loadLocation() async {
    try {
      final p = await Geolocator.checkPermission();
      if (mounted) setState(() => _location = p);
    } on Object {
      // A platform without location is not an error state, it is a blank one.
      if (mounted) setState(() => _location = null);
    }
  }

  /// Distance, as a sheet rather than a segmented control on the index.
  ///
  /// The control itself was fine; what it cost was the two lines under it
  /// explaining that the setting is shared with Lift and that runs are stored
  /// in metric regardless. Both are worth saying and neither is worth saying
  /// every time somebody opens Settings, so they say it here, where the choice
  /// is made.
  Future<void> _pickUnit() async {
    final picked = await showModalBottomSheet<UnitSystem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(
        maxWidth: PageColumn.width + 2 * AppSpacing.screen,
      ),
      builder: (_) => _ChoiceSheet<UnitSystem>(
        title: 'Distance',
        detail:
            'Shared with Lift: changing it here changes it there too. Your '
            'runs are always stored in metric.',
        selected: _unit,
        options: const <(UnitSystem, String)>[
          (UnitSystem.metric, 'Kilometres'),
          (UnitSystem.imperial, 'Miles'),
        ],
      ),
    );
    if (picked != null && picked != _unit) await _select(picked);
  }

  late bool _spoken = widget.spokenCues;

  Future<void> _pickSpoken() async {
    final bool? picked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(
        maxWidth: PageColumn.width + 2 * AppSpacing.screen,
      ),
      builder: (_) => _ChoiceSheet<bool>(
        title: 'Spoken cues',
        detail:
            'Run says each step as it starts, when your pace is off, and '
            'each ${_unit == UnitSystem.metric ? 'kilometre' : 'mile'} on '
            'other runs. Music goes quiet while it speaks.',
        selected: _spoken,
        options: const <(bool, String)>[(false, 'Off'), (true, 'On')],
      ),
    );
    if (picked == null || picked == _spoken || !mounted) return;
    setState(() => _spoken = picked);
    widget.onSpokenCues?.call(picked);
  }

  Future<void> _openAccount() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          // The photo and the name live in THIS state, so the pushed screen
          // reads them rather than owning them and needs telling when they
          // change. Rebuilding only the index would leave a screen still
          // showing the avatar somebody has just replaced.
          builder: (screen, setScreenState) => AccountScreen(
            auth: widget.auth,
            deleter: widget.deleter,
            subscription: _subscription,
            memberSince: widget.memberSince,
            name: _name,
            photo: _photo,
            onSignOut: _signOut,
            onEditName: () async {
              await _editName();
              if (screen.mounted) setScreenState(() {});
            },
            onPickPhoto: () async {
              await _pickPhoto();
              setScreenState(() {});
            },
            onCreateAccount: _createAccount,
            onRemovePhoto: _photo == null
                ? null
                : () async {
                    await widget.photoStore.clear();
                    await _evictPhoto();
                    if (!mounted) return;
                    setState(() => _photo = null);
                    setScreenState(() {});
                  },
          ),
        ),
      ),
    );
    // The account may have been deleted or the plan changed while that screen
    // was open, so the card is re-read rather than trusted.
    if (mounted) {
      await _loadSubscription();
      if (mounted) setState(() {});
    }
  }

  /// Picks a photo and copies it into the app's own storage.
  ///
  /// **No permission is requested and none is declared on Android.** The
  /// plugin uses the system photo picker, which hands back one file the person
  /// chose and grants no access to the library. On iOS the usage string in
  /// Info.plist is still required — its absence is a crash rather than a
  /// refusal, because iOS terminates an app that reaches a protected resource
  /// without one.
  Future<void> _pickPhoto() async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        // Downscaled on the way in. A modern phone camera produces a 4000px
        // image and this is drawn at 96px; keeping the original would spend
        // several megabytes of the runner's storage on an avatar.
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 88,
      );
      if (picked == null) return;
      final File? saved = await widget.photoStore.write(File(picked.path));
      await _evictPhoto();
      if (!mounted || saved == null) return;
      setState(() => _photo = saved);
    } on Object {
      // A cancelled pick, a file that cannot be read, a platform with no
      // picker. None of it is worth an error state on a settings screen.
    }
  }

  /// Drops the old bytes from Flutter's image cache.
  ///
  /// The file keeps one path for the life of the install, and the cache is
  /// keyed by path — so without this, choosing a second photo draws the first.
  Future<void> _evictPhoto() async {
    final File? old = _photo;
    if (old != null) await FileImage(old).evict();
  }

  Future<void> _openBackup() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        // A [StatefulBuilder] so the pushed screen can redraw itself. The
        // consent lives in THIS state — the gate, the erase and the backfill
        // all hang off it — so the screen reads it rather than owning it, and
        // needs telling when it changes. Calling only the index's setState
        // would leave a switch that has been flipped still drawn as it was.
        builder: (_) => StatefulBuilder(
          builder: (_, setScreenState) => BackupScreen(
            consent: _consent,
            health: _backupHealth,
            busy: _consentBusy,
            offElsewhere: _offElsewhere,
            deleteOwed: _deleteOwed,
            onChanged: (next) async {
              await _setConsent(next);
              setScreenState(() {});
              if (mounted) setState(() {});
            },
          ),
        ),
      ),
    );
    if (_consentStore case final AccountBackupConsent account
        when _offElsewhere) {
      // Read where the switch is, so not said again.
      _offElsewhere = false;
      await account.told();
    }
    if (mounted) setState(() {});
  }

  Future<void> _openPermissions() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PermissionsScreen(health: widget.health),
      ),
    );
    // The runner may have changed a permission in the OS settings app while
    // that screen was open, so the value on the index is re-read rather than
    // trusted.
    if (mounted) await _loadLocation();
  }

  Future<void> _editName() async {
    // `TextFormField` with an `initialValue` rather than a controller of our
    // own, deliberately: a controller created here has to be disposed here,
    // and disposing it the moment `showDialog` returns kills it while the
    // dialog is still animating out — the field rebuilds against a disposed
    // notifier and throws. This field owns its controller and outlives the
    // route properly.
    var draft = _name ?? '';
    final given = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatementDialog(
        title: 'What should the coach call you?',
        body: <Widget>[
          Semantics(
            label: 'What the coach calls you',
            child: TextFormField(
              initialValue: draft,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              cursorColor: AppColors.textPrimary,
              style: AppType.text(17, line: 22),
              decoration: pillDecoration(hint: 'Your name'),
              onChanged: (v) => draft = v,
              onFieldSubmitted: (v) => Navigator.of(dialogContext).pop(v),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Leave it empty and the coach will not use a name.',
            style: AppType.text(14, color: AppColors.textLabel, line: 20),
          ),
        ],
        actions: <Widget>[
          PillButton(
            label: 'Save',
            onPressed: () => Navigator.of(dialogContext).pop(draft),
          ),
          QuietButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      ),
    );
    // A dismissed dialog pops null, which is not the same as an empty string:
    // one means "changed my mind", the other means "no name, thanks".
    if (given == null || !mounted) return;

    // **Both homes, every time.** The account is where a name travels from
    // device to device; the install store is where it lives for the runner who
    // has no account, which is now the ordinary one. Writing only the first is
    // what made this row a no-op for most of the people who reach it. Writing
    // only the second would drop the name on a second phone.
    //
    // `updateName` on a signed-out repository would be a round trip with no
    // session behind it, so it is skipped rather than allowed to throw.
    final account = widget.auth.currentUserId;
    if (widget.auth.isSignedIn) await widget.auth.updateName(given);
    // Whoever gave it may have left while the server answered, and taken what
    // was on the phone with them.
    if (widget.auth.currentUserId != account) return;
    await _introStore.writeName(given);
    if (!mounted) return;

    final trimmed = given.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    setState(() => _name = next);
    widget.onNameChanged?.call(next);
  }

  /// Signs the runner in, or up, from the account section.
  ///
  /// The same gate the backup switch and the plan flow raise, reached
  /// deliberately rather than by walking into it. Somebody who has decided they
  /// want an account should not have to flip a switch they may not want in
  /// order to be offered one.
  Future<void> _createAccount() async {
    await (widget.ensureAccount?.call() ?? Future<bool>.value(false));
    // Rebuilt either way: a completed sign-up changes every row in this
    // section, and a refused one leaves them exactly as they were.
    if (mounted) setState(() {});
  }

  Future<void> _signOut() async {
    final canErase = widget.eraseThisPhone != null;
    // **Off by default, and that is the product rather than caution.** The
    // phone is where a runner's training lives (CLAUDE.md rule 1); an account
    // is a backup of it. Signing out of the backup is not a reason to lose the
    // original, so removing it is something a runner asks for -- a phone being
    // handed on, or sold -- rather than something that happens to them.
    var alsoErase = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => StatementDialog(
          title: 'Sign out?',
          body: <Widget>[
            // Said again as the switch changes what it is true of.
            Semantics(
              liveRegion: true,
              child: Text(
                alsoErase
                    ? 'Your runs, plan, coach conversations, name and photo '
                          'are removed from this phone. Anything you have '
                          'not backed up is gone for good.'
                    : 'Your runs stay on this device. Sign back in to sync '
                          'them.',
                style: StatementDialog.words,
              ),
            ),
            if (canErase) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              SwitchLine(
                label: 'Also remove my data from this phone',
                value: alsoErase,
                onChanged: (on) => setDialogState(() => alsoErase = on),
              ),
            ],
          ],
          actions: <Widget>[
            PillButton(
              label: 'Sign out',
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
            QuietButton(
              label: 'Stay signed in',
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    // Settings is pushed *over* [AuthGate], so signing out swaps the tree
    // underneath this route while leaving the route itself on top: the dialog
    // closed, the account line still read the same address, and signing out
    // looked like a button that did nothing. Drop back to the root so what the
    // gate just built — the signed-out flow — is what the runner actually sees.
    //
    // Captured before the await rather than read after it: the context may be
    // gone by then, and a navigator cannot be looked up from a dead one.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.auth.signOut();
    } on Object {
      // The session is gone from here even when the server could not be told.
      if (widget.auth.isSignedIn) rethrow;
    }
    // After the sign-out, never before: erased while still signed in, the
    // shell rebuilt for the empty phone would claim it for this account and
    // ask about backing it up, a second before the account left.
    if (alsoErase) {
      try {
        await widget.eraseThisPhone?.call();
      } on Object {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              "Signed out, but this phone's data could not be removed.",
            ),
          ),
        );
      }
    }
    if (!mounted) return;
    navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.auth.currentEmail;
    final signedIn = widget.auth.isSignedIn;

    // ── The shape of this screen ────────────────────────────────────────────
    //
    // **An index, not an essay.** What stood here was four bands of rows, each
    // with a sentence under it, plus three explanatory paragraphs — roughly two
    // and a half screens of scrolling to reach a version number. Every sentence
    // was true and each was written to be read once; together they meant a
    // runner opening Settings for the fifth time read five explanations to
    // check one switch.
    //
    // A settings index has one job: show what everything is set to, without
    // touching anything. So each row carries its value on the right — `Miles`,
    // `Not set up`, `Location on` — and the explanations moved to the screens
    // where the settings are actually changed.
    //
    // Two of those moves were not cosmetic:
    //
    //  * **Backup.** Its paragraph was the only disclosure on the path where a
    //    runner finds the switch in Settings and flips it — no prompt is raised
    //    there. So the switch moved WITH the words, to [BackupScreen], rather
    //    than the words being cut.
    //  * **Permissions.** Four rows and a five-line iOS-paths paragraph, on a
    //    screen everybody opens, for text nobody reads until the day they need
    //    it. Now one row saying whether location is on.
    //
    // **Then it was too empty**, which is the correction to the correction: it
    // went from two and a half screens to half of one, and empty reads as
    // unfinished rather than economical. Three changes answer that, and none of
    // them is padding. The header became a profile rather than an address. The
    // rows gained an About group — which surfaced a genuine omission, since the
    // support page has been live and CI-pinned the whole time with nothing in
    // the app pointing at it. And the footer is pinned to the bottom instead of
    // floating under the last button with a third of a screen below it.
    return SettingsPage(
      title: 'Settings',
      // At the bottom of the SCREEN where there is room: as the last thing in
      // the list it sat wherever the content happened to end.
      last: Padding(
        padding: settingsSide,
        child: Text(
          '$kProductName ${widget.appVersion} · MGKCodes',
          textAlign: TextAlign.center,
          style: smallPrint,
        ),
      ),
      children: <Widget>[
        // Who this is, and what they are paying.
        Entrance(
          child: _Who(
            email: signedIn ? email : null,
            name: _name,
            photo: _photo,
            subscription: _subscription,
            // Always, not only when signed in: the name and the photo live
            // behind this and both exist before an account does.
            onOpen: _openAccount,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        // **One row, and that is honest.** `Coach calls you` sat here too, and
        // then the name was on the screen twice. A header states identity and
        // the account screen edits it.
        Entrance(
          index: 1,
          child: SettingsSection(
            title: 'Preferences',
            rows: <RuledRow>[
              settingsRow(
                'Distance',
                value: _unit == UnitSystem.metric ? 'Kilometres' : 'Miles',
                onTap: _saving ? null : _pickUnit,
              ),
              if (widget.onSpokenCues != null)
                settingsRow(
                  'Spoken cues',
                  value: _spoken ? 'On' : 'Off',
                  onTap: _pickSpoken,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        Entrance(
          index: 2,
          child: SettingsSection(
            title: 'Your data',
            rows: <RuledRow>[
              settingsRow(
                'Back up my data',
                value: backupRowValue(_consent),
                onTap: _openBackup,
              ),
              settingsRow(
                'Permissions',
                value: locationRowValue(_location),
                onTap: _openPermissions,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),

        Entrance(
          index: 3,
          child: SettingsSection(
            title: 'About',
            rows: <RuledRow>[
              // First under About: the app explaining itself, for anybody who
              // skipped it or wants it again.
              if (widget.onShowAround case final showAround?)
                settingsRow(kShowMeAround, onTap: showAround),
              settingsRow('Support', leaves: true, onTap: _openSupport),
              settingsRow(
                'Report a problem',
                leaves: true,
                onTap: _reportProblem,
              ),
              // Open source: the row says the licence, and opens the app's
              // code for anybody who wants to read it.
              settingsRow(
                'Source code',
                value: kSourceLicence,
                leaves: true,
                onTap: _openSource,
              ),
              settingsRow(
                'Privacy & legal',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LegalScreen(auth: widget.auth, deleter: widget.deleter),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Debug builds only: enter the app as a seeded runner. Last, under a
        // divider, because it is a tool rather than a setting — and absent
        // entirely from a release bundle.
        if (kDebugMode) ...<Widget>[
          const Divider(height: AppSpacing.xxl, color: AppColors.elevated),
          DevPersonaSection(
            // The shell this screen was pushed over is rebuilt when the
            // persona changes, so going back to a stale route would show the
            // previous runner's app. Return to the new one.
            onSwitched: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
          ),
          // Which model answers. Under the persona because the two compose:
          // pick a runner worth talking about, then ask several models about
          // them and compare.
          const DevCoachModelSection(),
        ],
      ],
    );
  }
}

/// One of a few, and what the answer changes.
class _ChoiceSheet<T> extends StatelessWidget {
  const _ChoiceSheet({
    required this.title,
    required this.detail,
    required this.selected,
    required this.options,
  });

  final String title;
  final String detail;
  final T selected;
  final List<(T, String)> options;

  @override
  Widget build(BuildContext context) => StatementSheet(
    title: title,
    detail: detail,
    child: RuledTable(
      rows: <RuledRow>[
        for (final (T option, String label) in options)
          RuledRow(
            height: 56,
            onTap: () => Navigator.of(context).pop(option),
            cells: <RuledCell>[
              RuledCell.drawing(
                // One of two, and which of them it is now. The table says that
                // only of a row it lifts out.
                Semantics(
                  label: label,
                  selected: option == selected,
                  inMutuallyExclusiveGroup: true,
                  excludeSemantics: true,
                  child: Text(
                    label,
                    style: AppType.text(
                      17,
                      weight: option == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      line: 24,
                    ),
                  ),
                ),
              ),
              if (option == selected)
                const RuledCell.fit(
                  Icon(Icons.check, size: 22, color: AppColors.textPrimary),
                ),
            ],
          ),
      ],
    ),
  );
}

/// Who this is: a face, a name, and what they are paying for.
///
/// **The hierarchy is the fix.** A settings header answers "is this me?" and
/// the thing that answers it fastest is a face, then a name. The address is
/// confirmation rather than identity, and the plan is a fact — `Coach · Active`
/// — not the instruction `manage it in Google Play`, which belongs one level
/// down where somebody has gone looking for it.
class _Who extends StatelessWidget {
  const _Who({
    required this.email,
    required this.name,
    required this.photo,
    required this.subscription,
    required this.onOpen,
  });

  /// Null when signed out, which is an ordinary state: the app opens on a
  /// working tracker with no account (ADR-0019).
  final String? email;

  final String? name;
  final File? photo;

  /// Null until the read lands, which is not the same as [CoachSubscription.none]
  /// — one means "we have not looked yet", the other "you have nothing". The
  /// line is omitted while it is null, because a card that flashes *Free* at a
  /// paying subscriber for half a second is worse than one that fills in.
  final CoachSubscription? subscription;

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final String? email = this.email;
    // The name leads where there is one. Somebody who gave none gets the
    // address promoted rather than a placeholder: an empty line reserved for a
    // name they declined to give is a reproach.
    //
    // Signed out it is the profile, not the sign-up. The name and the photo are
    // behind this whether or not there is an account, and the invitation to
    // make one is on that screen, where it can be explained.
    final String title = name ?? email ?? 'Create an account';
    final (String, bool)? plan = email == null || subscription == null
        ? null
        : _planLine(subscription!);
    final TextStyle line = AppType.text(
      15,
      color: AppColors.textBody,
      line: 21,
    );

    final Widget avatar = Avatar(photo: photo, name: name, size: 64);
    // Beside the photo a long name has under half of a small phone at large
    // text, and breaks in the middle of its words, so there it goes under.
    final bool stacked =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        260;
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (stacked) ...<Widget>[avatar, const SizedBox(height: AppSpacing.md)],
        _WholeWords(
          title,
          style: AppType.text(
            22,
            weight: FontWeight.w600,
            tracking: -0.3,
            line: 28,
          ),
        ),
        if (email == null)
          // States the position rather than selling the fix.
          Text(
            'Everything is on this phone only. An account '
            'backs up your training and lets you ask for a '
            'plan.',
            style: line,
          )
        else if (name != null)
          Text(
            // May turn over after its "@" and its dots, before it has to
            // anywhere else.
            stacked
                ? email.replaceAllMapped(
                    RegExp('[@.]'),
                    (mark) => '${mark[0]}\u200B',
                  )
                : email,
            semanticsLabel: stacked ? email : null,
            style: line,
          ),
        if (plan case (final String words, final bool bad))
          Row(
            children: <Widget>[
              if (bad) ...<Widget>[
                const Icon(
                  Icons.error_outline,
                  size: 18,
                  color: AppColors.danger,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(child: Text(words, style: line)),
            ],
          ),
      ],
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        child: PressScale(
          haptic: false,
          scale: 0.99,
          onTap: onOpen,
          focusInset: const EdgeInsets.symmetric(horizontal: 10),
          child: ColoredBox(
            color: Colors.transparent,
            child: Padding(
              padding: settingsSide,
              child: Row(
                children: <Widget>[
                  if (!stacked) ...<Widget>[
                    avatar,
                    const SizedBox(width: AppSpacing.lg),
                  ],
                  Expanded(child: words),
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.chevron_right,
                    size: 22,
                    color: AppColors.textLabel,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A name, drawn smaller where one of its words is wider than the room, so it
/// turns over between words and never inside one. Never under 13 points.
///
/// What `ShrinkToFit` does in `mgk_ui`, which does not export it.
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.words, {required this.style});

  final String words;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final TextScaler scaler = MediaQuery.textScalerOf(context);
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: words,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final double widest = painter.minIntrinsicWidth.ceilToDouble();
      painter.dispose();

      final double asked = scaler.scale(style.fontSize!);
      final double drawn = widest <= box.maxWidth
          ? asked
          : math.min(asked, math.max(13, asked * box.maxWidth / widest));
      return Text(
        words,
        textScaler: TextScaler.linear(drawn / style.fontSize!),
        style: style,
      );
    },
  );
}

/// The plan as a fact, short enough to sit under a name.
///
/// **Three states, not one with adjectives.** Free, paid up, and "the store is
/// chasing a payment" want different sentences, and the last is marked: true.
/// The third is why this is worth drawing: it is the only case where somebody
/// believes they are paying, the coach is locked, and the app would otherwise
/// say nothing. The full explanation is on the account screen; this is the
/// headline.
(String, bool) _planLine(CoachSubscription subscription) =>
    switch (subscription.standing) {
      // Says what the free app *is* rather than what it lacks: recording is
      // the product, not a trial of one (ADR-0030).
      SubscriptionStanding.none => ('Free', false),
      SubscriptionStanding.active => (subscription.tier.label, false),
      SubscriptionStanding.billingRetry => (
        '${subscription.tier.label} · payment failed',
        true,
      ),
      SubscriptionStanding.ended => (
        '${subscription.tier.label} · ended',
        false,
      ),
    };
