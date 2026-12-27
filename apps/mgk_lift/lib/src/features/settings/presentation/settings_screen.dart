import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../onboarding/domain/walkthrough_script.dart' show kShowMeAround;
import '../../../core/brand.dart';
import '../../../design/design.dart';
import '../../coaching/domain/coach_memory.dart';
import '../../coaching/presentation/coach_memory_screen.dart';
import '../../auth/domain/account.dart';
import '../../legal/domain/account_deleter.dart';
import '../../legal/domain/legal_copy.dart';
import '../../legal/presentation/legal_document_screen.dart';
import '../../legal/presentation/legal_screen.dart';
import '../../sync/presentation/backup_card.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../../tracking/domain/rest_alerts.dart';
import '../domain/unit_preferences.dart';
import 'account_head.dart';
import 'account_screen.dart';
import 'credits_screen.dart';

/// The shipped version, shown at the foot of Settings.
///
/// **Keep it in step with `version:` in pubspec.yaml**, which
/// `legal_screen_test.dart` holds it to. Dart cannot read the pubspec at
/// runtime without a plugin, and a wrong version in a bug report is worse than
/// none: *Report a problem* writes it into every report.
const String kAppVersion = '2.0.2';

/// Everything about the app rather than about the training: who is signed in,
/// how weights read, where backup stands, what the app says about itself.
///
/// **Run's index in Lift's look** (decision 0012). Half of it is the same
/// thing, so the account comes first, the groups under it carry Run's names
/// and order (Preferences, Your data, About), with Lift's own rows inside
/// them, and the foot names the product and its maker the way Run's does.
/// Somebody with both apps should not have to learn Settings twice.
///
/// Deliberately thin. Everything done *to* an account — signing out,
/// restoring, deleting — is one tap in, on the account screen.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.initial,
    this.store,
    this.onChanged,
    this.backup,
    this.isSignedIn = false,
    this.email,
    this.name,
    this.onSignOut,
    this.onSyncNow,
    this.onSignIn,
    this.coachMemory,
    this.useCoach,
    this.coachConsented,
    this.onUseCoachChanged,
    this.auth,
    this.deleter,
    this.onAccountGone,
    this.eraseThisPhone,
    this.onManageSubscription,
    this.onRestorePurchases,
    this.restAlerts,
    this.version = kAppVersion,
    this.now,
    this.planLabel,
    this.openUrl,
    this.onShowAround,
  });

  /// Opens the support page in the browser. Null is the real browser; a test
  /// passes its own, having none.
  final Future<bool> Function(Uri url)? openUrl;

  /// What the account pays for, on its card: `Subscribed` or `Free`. Null in
  /// a build that sells nothing.
  final String? planLabel;

  /// The rest-over alert's permission. Null hides the row: a build with no
  /// notifications has nothing to switch on.
  ///
  /// The session screen offers it once, as a toast beside the first rest. A
  /// lifter who let that go by had no other way back, which for the one
  /// feature the 2026-09-29 research found people complain about most (a
  /// timer they cannot trust) is not good enough. This is the way back.
  final RestAlerts? restAlerts;

  /// What the shell already loaded. Passed in rather than re-read, so opening
  /// Settings cannot briefly show kilograms to somebody who works in pounds.
  final UnitPreferences initial;

  /// Where the choice is persisted. **Null makes the controls read-only**,
  /// which is the honest state for a build with no backend: the setting is
  /// visible and inert rather than accepting a change it will silently lose.
  final UnitPreferencesStore? store;

  /// Reports every change up, so Track logs and Profile reports in the new unit
  /// without waiting for this screen to close.
  final ValueChanged<UnitPreferences>? onChanged;

  /// Where backup stands, live — what is waiting, what was refused, whether a
  /// run is under way. Null is a build with no server, which the card reports
  /// as this phone only.
  final ValueListenable<BackupStatus>? backup;

  final bool isSignedIn;

  /// Shown in the account row. Null when signed out.
  final String? email;

  /// The account's name, the suite's one (Run's ADR-0047), or null for none.
  /// The card leads with it where there is one, and the address goes under
  /// it.
  final String? name;

  final VoidCallback? onSignOut;
  final VoidCallback? onSyncNow;
  final VoidCallback? onSignIn;

  /// Where what the coach remembers is read and erased. Null hides the row
  /// entirely rather than showing one that opens an empty screen — there is
  /// nothing to remember without an account.
  final CoachMemoryStore? coachMemory;

  /// Whether the AI coach is switched on. **Null hides the switch**, which is
  /// the honest state for a build with no coach in it — a switch that turns off
  /// something absent is a control with nothing behind it.
  ///
  /// The value is held by the shell rather than here, because turning the coach
  /// off has to remove the Coach tab from under every surface, not just change a
  /// row on this screen.
  final bool? useCoach;

  /// Whether the account holds a yes to the coach sending (issue #10), so the
  /// switch can say what is happening now: on with no yes yet sends nothing
  /// until the coach has asked. Null when it is not known, which reads as on.
  final bool? coachConsented;

  /// Off also takes the account's yes back; the shell does both.
  final ValueChanged<bool>? onUseCoachChanged;

  /// Passed through to the legal hub, which is where deletion lives. Held
  /// here only because Settings is the route to that screen.
  final AuthService? auth;
  final AccountDeleter? deleter;

  /// See [DeleteAccountScreen.onAccountGone].
  final Future<void> Function()? onAccountGone;

  /// See [DeleteAccountScreen.eraseThisPhone].
  final Future<void> Function()? eraseThisPhone;

  /// The store's page for the subscription. **Null for somebody not
  /// subscribed**, which hides the row on the account screen and the note
  /// beside deleting.
  final VoidCallback? onManageSubscription;

  /// Restore purchases. **Null hides the row**, on the same rule as every other
  /// optional here: a build with no store cannot restore anything.
  ///
  /// It lives beside the account rather than under a Subscription heading of
  /// its own, because a subscription belongs to the login and a heading with
  /// one row under it is a section pretending to be a group. It is also the
  /// second place this appears — the paywalls carry it too — since somebody
  /// looking for it after a reinstall goes to Settings, not to the pitch for a
  /// thing they have already bought.
  final Future<void> Function()? onRestorePurchases;

  final String version;

  /// *Show me around*: Settings closes and the walkthrough plays again from
  /// the top over the shell (ADR-0006). **Null hides the row**, for a
  /// Settings with no shell under it to walk through.
  final VoidCallback? onShowAround;

  /// What "last checked" is measured against, for the account card. Null is the
  /// wall clock, which is what the app passes and what a preview must not.
  final DateTime? now;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late UnitPreferences _prefs = widget.initial;

  /// The name on the card. Read again from the account when the account
  /// screen, where it is changed, closes.
  late String? _name = widget.name;

  /// Whether rest alerts are allowed. Null until the first answer.
  bool? _alertsAllowed;

  /// Set when asking did not turn them on: the prompt is one-shot on iOS and
  /// can be refused for good on Android, and the phone's own settings are
  /// then the only place left.
  bool _alertsRefused = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readAlerts());
  }

  Future<void> _readAlerts() async {
    final alerts = widget.restAlerts;
    if (alerts == null) return;
    final allowed = await alerts.allowed();
    if (!mounted) return;
    setState(() => _alertsAllowed = allowed);
  }

  Future<void> _turnOnAlerts() async {
    final alerts = widget.restAlerts;
    if (alerts == null) return;
    final granted = await alerts.ask();
    if (!mounted) return;
    setState(() {
      _alertsAllowed = granted;
      _alertsRefused = !granted;
    });
  }

  /// Blocks a second change while one is in flight, so two quick taps cannot
  /// race and leave the stored value disagreeing with the screen.
  bool _saving = false;

  Future<void> _update(UnitPreferences next) async {
    final store = widget.store;
    if (store == null || next == _prefs || _saving) return;

    // Applied immediately, not after the write. Changing a display unit is not
    // something to watch a spinner for, and a failed save is reconciled on the
    // next one rather than being worth undoing the screen for.
    setState(() {
      _prefs = next;
      _saving = true;
    });
    widget.onChanged?.call(next);

    await store.save(next);
    if (!mounted) return;
    setState(() => _saving = false);
  }

  /// Who this is, as Run's Settings shows it: a face, a name, and what they
  /// pay for. Lift keeps no photograph of anybody (O1), so the circle holds
  /// the name's initials, or the address's first letter for an account with
  /// no name, which then stands where the name would.
  ///
  /// Signed out, the card is the way in, and its note is the one fact worth
  /// stating unprompted: what exists on this phone only. It states that and
  /// stops. An account is a thing people already understand.
  Widget _profile(BackupStatus status) {
    if (!widget.isSignedIn) {
      return AccountHead(
        initials: null,
        title: widget.onSignIn == null ? 'Not signed in' : 'Sign in',
        lines: <String>[phoneOnlyLine(status.pending)],
        onTap: widget.onSignIn,
      );
    }
    final email = widget.email;
    final name = _name;
    return AccountHead(
      initials: name != null ? initialsFor(name) : _initial(email),
      // The name, or the address when there is none. The address stays under
      // a name, because naming the account is also how somebody signed in as
      // the wrong address finds out before they wonder where their training
      // went.
      title: name ?? email ?? 'Signed in',
      lines: <String>[?(name == null ? null : email), ?widget.planLabel],
      onTap: _openAccount,
    );
  }

  static String? _initial(String? email) {
    final e = email?.trim() ?? '';
    return e.isEmpty ? null : e.characters.first.toUpperCase();
  }

  /// Backup, the name, sign out, restore and delete: one tap behind the card
  /// (19). The card takes the name back from the account when it closes, in
  /// case it was changed there.
  Future<void> _openAccount() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountScreen(
          email: widget.email,
          name: _name,
          backup: widget.backup,
          planLabel: widget.planLabel,
          onSyncNow: widget.onSyncNow,
          onSignIn: widget.onSignIn,
          onRestorePurchases: widget.onRestorePurchases,
          onSignOut: widget.onSignOut,
          auth: widget.auth,
          deleter: widget.deleter,
          onAccountGone: widget.onAccountGone,
          eraseThisPhone: widget.eraseThisPhone,
          onManageSubscription: widget.onManageSubscription,
          now: widget.now,
        ),
      ),
    );
    final account = widget.auth?.current;
    if (!mounted || account == null) return;
    setState(() => _name = account.name);
  }

  /// The support page, which both store listings point at.
  Future<void> _openSupport() async {
    final Uri uri = Uri.parse(kSupportUrl);
    final open =
        widget.openUrl ??
        (Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
    if (await open(uri)) return;
    if (!mounted) return;
    // Says where it is when the browser will not open. A dead support link is
    // worse than a long one.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open support. It is at $uri')),
    );
  }

  /// An email to support with the app and the version already in it, for the
  /// lifter who has found something wrong and will never open GitHub.
  Future<void> _reportProblem() async {
    final Uri uri = problemReportUri(
      to: kSupportEmail,
      product: kProductName,
      version: widget.version,
      system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
    final open = widget.openUrl ?? (Uri url) => launchUrl(url);
    if (await open(uri)) return;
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
    final Uri uri = sourceCodeUri('mgk_lift');
    final open =
        widget.openUrl ??
        (Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
    if (await open(uri)) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open the code. It is at $uri')),
    );
  }

  Future<void> _pickMass() async {
    final picked = await _choose<MassUnit>(
      title: 'Weight',
      options: const <(MassUnit, String)>[
        (MassUnit.kilograms, 'Kilograms'),
        (MassUnit.pounds, 'Pounds'),
      ],
      selected: _prefs.mass,
      // The two are separate on purpose, and saying so heads off the "why
      // didn't my weights change too" that one switch would cause.
      note:
          'A separate choice from distance: miles with kilograms is '
          'ordinary. Your training is always stored in kilograms and '
          'converted for display, so switching never changes what your '
          'history means.',
    );
    if (picked != null) await _update(_prefs.copyWith(mass: picked));
  }

  Future<void> _pickDistance() async {
    final picked = await _choose<UnitSystem>(
      title: 'Distance',
      // Named for what they are. "Metric" and "Imperial" make a lifter
      // translate; kilometres and miles are the actual choice.
      options: const <(UnitSystem, String)>[
        (UnitSystem.metric, 'Kilometres'),
        (UnitSystem.imperial, 'Miles'),
      ],
      selected: _prefs.distance,
      note:
          'Only affects cardio distances. Shared with Run: changing it here '
          'changes it there too.',
    );
    if (picked != null) await _update(_prefs.copyWith(distance: picked));
  }

  /// A choice from two, on a sheet with the sentence that explains it. The
  /// index shows only what is chosen.
  Future<T?> _choose<T>({
    required String title,
    required List<(T, String)> options,
    required T selected,
    required String note,
  }) => showLiftSheet<T>(
    context: context,
    builder: (sheet) => SheetPage(
      title: title,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          children: <Widget>[
            for (final (value, label) in options)
              ChoiceTag(
                label: label,
                selected: value == selected,
                onTap: () => Navigator.of(sheet).pop(value),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text(note, style: _body),
      ],
    ),
  );

  /// A paragraph that used to sit under its row on every visit, now one tap
  /// away (19): true, and worth reading once.
  Future<void> _explain(String title, String body) => showLiftSheet<void>(
    context: context,
    builder: (_) => SheetPage(
      title: title,
      children: <Widget>[Text(body, style: _body)],
    ),
  );

  static final TextStyle _body = LiftType.text(
    16,
    color: AppColors.textBody,
    height: 1.4,
  );

  static String _massLabel(MassUnit u) =>
      u == MassUnit.kilograms ? 'Kilograms' : 'Pounds';

  static String _distanceLabel(UnitSystem u) =>
      u == UnitSystem.metric ? 'Kilometres' : 'Miles';

  @override
  Widget build(BuildContext context) {
    // Live, so a run started from the account screen, or by a checkpoint
    // while this one is open, is reported as it happens.
    if (widget.backup case final backup?) {
      return ValueListenableBuilder<BackupStatus>(
        valueListenable: backup,
        builder: (context, status, _) => _screen(context, status),
      );
    }
    return _screen(context, const BackupStatus());
  }

  Widget _screen(BuildContext context, BackupStatus status) {
    final readOnly = widget.store == null;
    final canChange = !readOnly && !_saving;
    final (String backupValue, bool backupNeedsYou) = backupRowValue(status);
    final hasCoach =
        widget.useCoach != null ||
        (widget.isSignedIn && widget.coachMemory != null);

    // The product and its maker, in the words Run's foot uses. In large text
    // it would hold a fifth of a small phone for good, so it goes to the end
    // of the page instead.
    final foot = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screen,
        vertical: AppSpacing.md,
      ),
      child: Text(
        '$kProductName ${widget.version} · MGKCodes',
        textAlign: TextAlign.center,
        style: LiftType.text(13, color: AppColors.textLabel),
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        // A column of a scroll view and a footer, as Run's is: the version
        // belongs at the bottom of the screen, and as a list item it sat
        // wherever the content happened to end.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Settings'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.xl,
                ),
                children: <Widget>[
                  // **The profile first (19)**, as Run's Settings has it.
                  Entrance(child: _profile(status)),
                  const SizedBox(height: AppSpacing.xl),

                  // Each row shows what it is set to (19). The explanations
                  // are on the sheet each opens, where the choice is made.
                  Entrance(
                    index: 1,
                    child: LiftRows(
                      label: 'Preferences',
                      rows: <Widget>[
                        LiftRow(
                          name: 'Weight',
                          setting: true,
                          end: _massLabel(_prefs.mass),
                          onTap: canChange ? _pickMass : null,
                        ),
                        LiftRow(
                          name: 'Distance',
                          setting: true,
                          end: _distanceLabel(_prefs.distance),
                          onTap: canChange ? _pickDistance : null,
                        ),
                        if (widget.restAlerts != null)
                          LiftRow(
                            name: 'Rest timer alerts',
                            setting: true,
                            end: switch (_alertsAllowed) {
                              true => 'On',
                              false when _alertsRefused => 'Not allowed',
                              false => 'Off',
                              null => null,
                            },
                            onTap: switch (_alertsAllowed) {
                              false when !_alertsRefused => _turnOnAlerts,
                              false => () => _explain(
                                'Rest timer alerts',
                                "Your phone said no. Turn on notifications "
                                    "for Lift in your phone's settings, and "
                                    "the buzz comes back.",
                              ),
                              true => () => _explain(
                                'Rest timer alerts',
                                'A buzz when rest is over, even with your '
                                    'phone locked. It names the next set, and '
                                    'it is withdrawn when you come back to '
                                    'the app, so there is never a second.',
                              ),
                              null => null,
                            },
                          ),
                      ],
                    ),
                  ),
                  if (readOnly)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: Text(
                        'Sign in to change these.',
                        style: LiftType.text(14, color: AppColors.textLabel),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.xxl),

                  // Where backup stands, in a word, where Run's index says
                  // whether backup is on. The sentence, each refusal and
                  // Sync now are on the account screen this opens. Signed out
                  // there is nothing to report that the card has not said.
                  if (widget.isSignedIn) ...<Widget>[
                    Entrance(
                      index: 2,
                      child: LiftRows(
                        label: 'Your data',
                        rows: <Widget>[
                          LiftRow(
                            name: 'Backup',
                            setting: true,
                            end: backupValue,
                            ink: backupNeedsYou ? AppColors.danger : null,
                            onTap: _openAccount,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                  ],

                  if (hasCoach) ...<Widget>[
                    Entrance(
                      index: 3,
                      child: LiftRows(
                        label: 'Coach',
                        rows: _coachRows(context),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                  ],

                  Entrance(
                    index: 4,
                    child: LiftRows(
                      label: 'About',
                      rows: <Widget>[
                        // First under About: the app explaining itself, for
                        // anybody who skipped it or wants it again.
                        if (widget.onShowAround case final showAround?)
                          LiftRow(name: kShowMeAround, onTap: showAround),
                        LiftRow(name: 'Support', onTap: _openSupport),
                        LiftRow(
                          name: 'Report a problem',
                          onTap: _reportProblem,
                        ),
                        // Open source: the row says the licence, and opens the
                        // app's code for anybody who wants to read it.
                        LiftRow(
                          name: 'Source code',
                          setting: true,
                          end: kSourceLicence,
                          onTap: _openSource,
                        ),
                        LiftRow(
                          name: 'Privacy & legal',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LegalScreen(
                                email: widget.email,
                                auth: widget.auth,
                                deleter: widget.deleter,
                                onAccountGone: widget.onAccountGone,
                                eraseThisPhone: widget.eraseThisPhone,
                                onManageSubscription:
                                    widget.onManageSubscription,
                              ),
                            ),
                          ),
                        ),
                        LiftRow(
                          name: 'Credits',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CreditsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isLargeText(context)) foot,
                ],
              ),
            ),
            if (!isLargeText(context)) foot,
          ],
        ),
      ),
    );
  }

  List<Widget> _coachRows(BuildContext context) => <Widget>[
    if (widget.useCoach case final bool on)
      // A consent control, so the row still says in one line where the words
      // go. What exactly is sent is behind the info button, and the full
      // disclosure is the next row.
      _CoachSwitch(
        value: on,
        onChanged: widget.onUseCoachChanged,
        state: switch ((on, widget.coachConsented)) {
          (false, _) => 'Off. Nothing is sent to OpenRouter.',
          (true, false) => 'On. Your coach asks before anything is sent.',
          (true, _) => 'On. What you write is sent to OpenRouter.',
        },
        onInfo: () => _explain(
          'What the coach is sent',
          'Your messages, a summary of your recent training, and your '
              'injury notes if you gave any, and only once you have '
              'agreed. Off takes that back: none of it leaves the app, '
              'and the Coach tab goes away with it. Logging, plans '
              'you already have, photos and syncing all keep working.',
        ),
      ),
    if (widget.useCoach != null)
      LiftRow(
        // Reachable from beside the switch as well as from the legal hub:
        // somebody deciding whether to turn it off is exactly who the
        // disclosure is for.
        name: aiDisclosure.title,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const LegalDocumentScreen(document: aiDisclosure),
          ),
        ),
      ),
    if (widget.isSignedIn && widget.coachMemory != null)
      LiftRow(
        // The title is where the app says the coach remembers at all, so a
        // lifter who never opens it still learns it.
        name: 'What your coach remembers',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CoachMemoryScreen(store: widget.coachMemory!),
          ),
        ),
      ),
  ];
}

/// *Use the AI coach*: what it is and what is happening now, what is sent, and
/// the switch. The words press the switch too.
class _CoachSwitch extends StatelessWidget {
  const _CoachSwitch({
    required this.value,
    required this.state,
    required this.onChanged,
    required this.onInfo,
  });

  final bool value;
  final String state;

  /// Null leaves the switch where it is.
  final ValueChanged<bool>? onChanged;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final flip = change == null ? null : () => change(!value);
    final words = Semantics(
      container: true,
      toggled: value,
      enabled: flip != null,
      label: 'Use the AI coach, $state',
      onTap: flip,
      excludeSemantics: true,
      child: PressScale(
        haptic: false,
        enabled: flip != null,
        onTap: flip,
        child: ColoredBox(
          color: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Use the AI coach',
                style: LiftType.text(16, weight: LiftType.semi, height: 1.2),
              ),
              const SizedBox(height: 3),
              Text(
                state,
                style: LiftType.text(
                  14,
                  color: AppColors.textLabel,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final info = AppIconButton(
      icon: Icons.info_outline,
      tooltip: 'What is sent',
      size: 20,
      color: AppColors.textLabel,
      onPressed: onInfo,
    );
    // Said once, by the words.
    final control = ExcludeSemantics(
      child: Switch(value: value, onChanged: change),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: isLargeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                words,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[info, control],
                ),
              ],
            )
          : Row(
              children: <Widget>[
                Expanded(child: words),
                info,
                control,
              ],
            ),
    );
  }
}

/// One row in a settings list: icon, title, supporting line, chevron.
///
/// Deliberately the same row as Run's, so the two apps' settings do not drift
/// into two slightly different lists.
class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.showChevron = true,
    this.tint,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Colours the icon and title. Greyscale is the rule (ADR-0009) and status is
  /// the sanctioned exception — a row that erases an account is status.
  final Color? tint;

  /// A chevron promises another screen. Turn it off for a row that does not
  /// go anywhere.
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xs,
      ),
      leading: Icon(icon, color: tint ?? AppColors.textSecondary),
      title: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: tint,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
      trailing: showChevron
          ? const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textTertiary,
            )
          : null,
    );
  }
}
