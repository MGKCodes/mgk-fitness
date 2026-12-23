import '../../../core/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/presentation/form_pieces.dart';
import '../../health/data/health_kit_workouts.dart';
import '../../health/domain/workout_source.dart';
import '../../onboarding/data/intro_permission_requester.dart';
import '../../onboarding/presentation/intro_screen.dart';
import 'settings_pieces.dart';

/// Location and Health: what they are set to, and how to change them.
///
/// **An app cannot revoke its own permissions on iOS, and cannot ask twice.**
/// Those two facts decide everything on this screen. The system records an
/// answer the first time it is given and never shows that sheet again for the
/// life of the install, and there is no API to hand a permission back. So the
/// honest thing this section can offer is: say what the state is where the
/// state is knowable, replay the conversation for anyone who wants to read it
/// again, and give the exact path on the phone for the part only the phone can
/// do.
///
/// Anything that promised to "turn these off" would be a button that quietly
/// does nothing.
/// The one-word version of the location state, for the settings index.
///
/// Short on purpose: the index prints what a setting is *set to* and this is
/// the only permission whose state the app can actually read. The sentence
/// version, with what to do about it, is on the screen this row opens.
/// Names the permission, not just its state. A row called *Permissions* whose
/// value reads `Off` says the whole section is off, which is not what is being
/// reported — location is the only permission whose state the app can read, and
/// on Android it is the only one it asks for at all.
String locationRowValue(LocationPermission? p) => switch (p) {
  LocationPermission.always || LocationPermission.whileInUse => 'Location on',
  LocationPermission.denied ||
  LocationPermission.deniedForever => 'Location off',
  LocationPermission.unableToDetermine || null => 'Not set',
};

class PermissionsSection extends StatefulWidget {
  const PermissionsSection({super.key, this.health});

  /// Injected for tests; the real reader otherwise.
  final WorkoutSource? health;

  @override
  State<PermissionsSection> createState() => _PermissionsSectionState();
}

class _PermissionsSectionState extends State<PermissionsSection> {
  late final WorkoutSource _health = widget.health ?? HealthKitWorkouts();

  LocationPermission? _location;
  String? _healthResult;
  bool _healthBusy = false;

  @override
  void initState() {
    super.initState();
    _readLocation();
  }

  Future<void> _readLocation() async {
    try {
      final p = await Geolocator.checkPermission();
      if (mounted) setState(() => _location = p);
    } on Object {
      // A platform without location is not an error state, it is a blank one.
      if (mounted) setState(() => _location = null);
    }
  }

  /// **There is deliberately no equivalent for Health.** iOS will not say
  /// whether a read was granted, so any status shown for it would be invented.
  /// The row below reports what a read actually returned instead, which is the
  /// only true thing available.
  String get _locationLabel => switch (_location) {
    LocationPermission.always => 'On, including in the background',
    LocationPermission.whileInUse => 'On while the app is open',
    LocationPermission.denied => 'Off. Runs will not record a route.',
    LocationPermission.deniedForever =>
      'Off. Runs will not record a route. Change it in your phone\'s '
          'settings.',
    LocationPermission.unableToDetermine || null => 'Not set yet',
  };

  /// Asks for what the app reads and saves (`kHealthReadTypes`), and says what
  /// follows.
  ///
  /// It used to read 90 days of workouts to print how many there were, which
  /// was the only thing workouts were ever read for. The permission went and
  /// so did the count (see `kHealthReadTypes`). Nothing is read here now: iOS
  /// will not say what was granted, and a step total fetched only to prove the
  /// permission works would be health data read for a label.
  Future<void> _readHealth() async {
    setState(() {
      _healthBusy = true;
      _healthResult = null;
    });
    final asked = await _health.requestAccess();
    if (!mounted) return;
    setState(() {
      _healthBusy = false;
      _healthResult = asked
          ? 'Asked. What Health lets Run read shows on the runs you record. '
                'Health does not tell apps which readings you allowed.'
          : 'Health could not be asked on this phone.';
    });
  }

  /// Replays the intro conversation.
  ///
  /// Pushed as its own route rather than resetting any stored flag, because
  /// there is no flag: the intro belongs to the sign-up path, and sending
  /// somebody back through that would mean a new account. This walks the same
  /// screen with the same wiring — the words, the buttons, the coach's replies.
  /// The system dialogs only appear for a permission not yet answered.
  Future<void> _replayIntro() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        // No `auth`, so the conversation stops after the last permission
        // instead of walking a signed-in runner into making a second profile.
        builder: (_) => IntroScreen(
          requestPermission: (p) => requestIntroPermission(p, health: _health),
          onBack: () => Navigator.of(context).maybePop(),
          onFinished: (_) => Navigator.of(context).maybePop(),
        ),
      ),
    );
    if (mounted) await _readLocation();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      RuledTable(
        inset: AppSpacing.screen,
        rows: <RuledRow>[
          settingsRow(
            'Location',
            note: _locationLabel,
            icon: settingsIcon(Icons.location_on_outlined),
            // This app's own page in the phone's settings, which is where the
            // location switch lives. There is no such page for Health.
            leaves: true,
            onTap: () => Geolocator.openAppSettings(),
          ),
          // **Apple Health does not exist on Android, and this row said it
          // did.** Run requests no health permission there at all, so the row
          // offered something the platform cannot grant.
          if (defaultTargetPlatform != TargetPlatform.android)
            settingsRow(
              'Apple Health',
              note: _healthBusy
                  ? 'Reading…'
                  : 'Steps for the runs you record here. On iOS 26 or later, '
                        'heart rate and calories too, and each run saved as a '
                        'workout',
              icon: settingsIcon(Icons.favorite_border),
              mark: false,
              onTap: _healthBusy ? null : _readHealth,
            ),
        ],
      ),
      if (_healthResult case final String result) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        Padding(padding: settingsSide, child: NoticeLine(result)),
      ],
      const SizedBox(height: AppSpacing.xl),

      // The part the app genuinely cannot do for you. Written out rather than
      // linked because the Health path is four levels deep and nobody finds it
      // by guessing, and because iOS offers no App-Store-safe deep link to it
      // at all.
      //
      // Two texts, because the platforms differ in the way that matters here:
      // iOS asks once and never again, Android lets a permission be changed
      // back and forth from its own settings.
      Statement(
        defaultTargetPlatform == TargetPlatform.android
            ? 'To change location access: Settings › Apps › $kAppName › '
                  'Permissions › Location.\n\n'
                  'Choose "Allow all the time" if runs stop recording '
                  'when the screen locks. Some phones also hold a '
                  'separate battery setting that suspends background '
                  'apps.'
            : 'iOS only asks once. To be asked again, or to turn either '
                  'off:\n\n'
                  'Location: Settings › $kAppName › Location\n\n'
                  'Health: Settings › Privacy & Security › Health › '
                  '$kAppName, or the Health app › Sharing › Apps › '
                  '$kAppName\n\n'
                  'Deleting and reinstalling the app resets both '
                  'prompts, and takes any runs that have not been backed '
                  'up with it.',
      ),
      const SizedBox(height: AppSpacing.xxl),
      RuledTable(
        inset: AppSpacing.screen,
        rows: <RuledRow>[
          settingsRow(
            'Run setup again',
            note: "Walk through the coach's first conversation",
            icon: settingsIcon(Icons.replay),
            onTap: _replayIntro,
          ),
        ],
      ),
    ],
  );
}
