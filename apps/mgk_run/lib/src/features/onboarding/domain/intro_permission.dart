/// The permissions the intro asks for, **one at a time, for real**.
///
/// ## Why the dialog fires here
///
/// An earlier version of this screen only *described* the permissions and left
/// the real prompts to the moment each was first needed. That is the textbook
/// iOS advice and it was wrong for Runio, for a reason the textbook does not
/// cover: the first thing a runner does after onboarding is press start, and a
/// permission sheet landing on top of a run they are trying to begin is worse
/// than one asked by a coach who has just explained itself.
///
/// So the coach explains, the runner taps, the real dialog appears, and the
/// coach says something about whichever way it went. The explanation is still
/// what makes it work — what changed is that the answer is settled while
/// somebody is sitting still, rather than on a pavement.
///
/// ## Why a list
///
/// One at a time, each with its own explanation, because a runner who is shown
/// two system dialogs back to back reads them as a toll rather than a
/// conversation. The list is the order they are asked in; adding one is an
/// entry here and a branch in `requestIntroPermission`.
library;

import 'package:flutter/foundation.dart';

/// Which permission. Each needs its own platform call, so this is a closed set
/// rather than a string.
enum IntroPermissionKind {
  /// Foreground location. What run recording needs.
  location,

  /// HealthKit: the step count over runs recorded here, and from iOS 26 heart
  /// rate, active energy and saving the run as a workout.
  healthKit,
}

/// One permission, and everything the coach says around it.
class IntroPermission {
  const IntroPermission({
    required this.kind,
    required this.explain,
    required this.cta,
    required this.granted,
    required this.denied,
  });

  final IntroPermissionKind kind;

  /// What it is for, before the dialog. Plain, and about the runner rather
  /// than about the API.
  final String explain;

  /// The button that raises the real dialog.
  ///
  /// **"Continue", never "Allow".** The system's own dialog is where a
  /// permission is allowed or not; a button in the app that says "Allow" in
  /// front of it reads as the answer, and App Review rejects a pre-permission
  /// screen that pre-empts the system's choice (guideline 5.1.1(iv)).
  final String cta;

  /// What the coach says when it was allowed.
  final String granted;

  /// What the coach says when it was not.
  ///
  /// **Never an error.** A refused permission is a shape the app is built for,
  /// not a failure it recovers from, so this says what still works and where to
  /// change their mind. A runner who declines has made a choice, and being
  /// scolded for it by a coach they met ninety seconds ago is how an app gets
  /// deleted.
  final String denied;
}

/// The order they are asked in.
///
/// Location first: it is what recording needs, so it is the one worth spending
/// the runner's patience on. Health second, because it is an enhancement — a
/// runner who says no to it simply starts from an empty log.
///
/// **Both requests are real as of 2026-08-10** — location through geolocator,
/// Health through the same `WorkoutSource` the rest of the app reads. Neither
/// can be verified from the Windows harness this repo is developed on, so they
/// are checked on a device; the refusal path stays covered by widget tests,
/// which inject their own answer.
///
/// **Neither can be asked twice.** iOS records the answer on first ask and
/// never shows the sheet again for the life of the install, so walking this
/// conversation a second time replays the words without the dialogs. Settings →
/// Permissions says how to actually revoke, because nothing in the app can.
const List<IntroPermission> introPermissions = <IntroPermission>[
  IntroPermission(
    kind: IntroPermissionKind.location,
    explain:
        'First, location. It is how I follow a run while you are out there, '
        'so I can tell you how far you went and how quick.',
    cta: 'Continue',
    granted: 'Great. That is the one that matters most.',
    denied:
        'No problem at all. Tell me about your runs afterwards and I will '
        'log them just the same. You can switch location on any time in '
        'Settings if you change your mind.',
  ),
  IntroPermission(
    kind: IntroPermissionKind.healthKit,
    // What the app does with Health, and nothing it does not. This promised
    // runs "you have already done and anything you record on a watch", and
    // nothing has ever imported a workout. Says which iPhones the second half
    // is for, because the sheet on an older one asks for steps alone
    // (`healthTypesToAsk`).
    explain:
        'And Health. If you let me, I will read your steps for the runs you '
        'record here. On iOS 26 or later I will also read your heart rate and '
        'calories while you run, and save each run to Health as a workout.',
    cta: 'Continue',
    // **Deliberately conditional.** iOS does not tell an app which health reads
    // were granted, so "granted" here only means the sheet was answered. A
    // runner who ticked nothing would otherwise be promised figures that never
    // arrive.
    granted: 'Thanks. What Health lets me read will show on your runs.',
    denied:
        'That is fine. Your runs record just the same, without steps, heart '
        'rate or calories. You can change it later in Settings if you want '
        'them.',
  ),
];

/// The ones [platform] can actually ask for.
///
/// **Android cannot ask for Health, and offering it there is a bug we shipped
/// to internal testing.** `AndroidManifest.xml` declares no Health Connect
/// permissions — deliberately; the HealthKit path is iOS-only — so the plugin
/// has nothing to launch. Tapping "Allow Health" logs
/// `FLUTTER_HEALTH: Permission launcher not found`, the request resolves to
/// *not granted*, and the conversation renders the runner's answer as **"Not
/// now"**.
///
/// Which is the safe direction and the wrong experience: somebody tapped
/// *Allow* and was told they declined. On the screen whose whole job is to make
/// a stranger trust the app with their location ninety seconds after meeting
/// it.
///
/// Found on 2026-09-11 by running build 22 on an Android emulator — the first
/// time this app had ever been installed on Android as a release build. The
/// list's own doc above says these "are checked on a device"; that had only
/// ever meant an iPhone, because until today Android was a preview harness
/// rather than a target (ADR-0001).
///
/// **Remove this filter when Health Connect is wired**, not before. The right
/// signal is `AndroidManifest.xml` gaining health permissions; until it does,
/// the step can only mislead.
List<IntroPermission> introPermissionsFor(TargetPlatform platform) =>
    platform == TargetPlatform.android
    ? <IntroPermission>[
        for (final p in introPermissions)
          if (p.kind != IntroPermissionKind.healthKit) p,
      ]
    : introPermissions;
