import 'dart:async';

import '../../../core/brand.dart';
import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/form_pieces.dart';
import '../../coaching/data/ai_consent_factory.dart';
import '../../coaching/domain/ai_consent.dart';
import '../../settings/presentation/settings_pieces.dart';
import '../data/account_deletion_service.dart';
import '../domain/account_deleter.dart';
import '../domain/legal_urls.dart';
import 'delete_account_screen.dart';
import 'medical_disclaimer_screen.dart';
import 'privacy_policy_screen.dart';

/// Privacy & legal: the one place the compliance surfaces are reachable from.
///
/// `docs/compliance.md` wants the privacy policy linked in-app, the medical
/// disclaimer available from settings, and a working deletion path. Those are all
/// data-rights surfaces, so they live together rather than being scattered.
///
/// A self-contained route: push it from anywhere, take dependencies as
/// parameters, so it renders against fakes in tests and the preview.
class LegalScreen extends StatelessWidget {
  const LegalScreen({
    super.key,
    this.auth = const AuthRepository(),
    this.deleter = const AccountDeletionService(),
    this.aiConsent,
  });

  final AuthRepository auth;
  final AccountDeleter deleter;

  /// The coach's permission to send training to the AI provider, which the
  /// runner can take back here. Null is the account's own store.
  final AiConsentStore? aiConsent;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  /// The Terms of Use are ours and are published rather than embedded, so this
  /// leaves the app rather than pushing a [LegalDocument] like the two rows
  /// above it. Says where they are when the browser will not open, because a
  /// dead legal link is worse than a long one.
  ///
  /// They were Apple's standard EULA until 2026-09-10, which Google Play does
  /// not accept from a listing selling a subscription. See [kTermsOfUseUrl] for
  /// why these stay a link while the policy and the disclaimer are rendered.
  Future<void> _openTerms(BuildContext context) async {
    final Uri uri = Uri.parse(kTermsOfUseUrl);
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open the terms. They are at $uri')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? email = auth.currentEmail;

    return SettingsPage(
      title: 'Privacy & legal',
      children: <Widget>[
        if (email != null) ...<Widget>[
          Aside(email),
          const SizedBox(height: AppSpacing.lg),
        ],
        RuledTable(
          inset: AppSpacing.screen,
          rows: <RuledRow>[
            settingsRow(
              'Medical disclaimer',
              note: '$kProductName is not medical advice',
              icon: settingsIcon(Icons.medical_information_outlined),
              onTap: () => _push(context, const MedicalDisclaimerScreen()),
            ),
            settingsRow(
              'Privacy policy',
              note: 'What we collect, and who we share it with',
              icon: settingsIcon(Icons.shield_outlined),
              onTap: () => _push(context, const PrivacyPolicyScreen()),
            ),
            settingsRow(
              'Terms of use',
              note: 'How the subscription works, and what it is not',
              icon: settingsIcon(Icons.description_outlined),
              leaves: true,
              onTap: () => _openTerms(context),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxl),
        _YourData(
          // Signed in only: the answer is kept on an account, and with nobody
          // signed in there is nothing to take back.
          consent: auth.isSignedIn ? aiConsent ?? createAiConsentStore() : null,
          onDelete: () =>
              _push(context, DeleteAccountScreen(auth: auth, deleter: deleter)),
        ),
      ],
    );
  }
}

/// Where the coach's permission is taken back, and the account deleted.
///
/// **As easy to withdraw as it was to give**, which is what makes it consent
/// rather than a formality (UK GDPR Art. 7(3)). One row, one confirmation,
/// and the coach asks again before it next sends anything. The plan, the runs
/// and the conversations stay. What the coach wrote on Run's screens goes, which
/// the shell does on the way back from Settings, or at the next launch
/// (`_ShellWords._takeWordsBack`).
///
/// The row says what the answer is now, read from the store, rather than
/// offering a withdrawal to somebody who never agreed.
class _YourData extends StatefulWidget {
  const _YourData({required this.consent, required this.onDelete});

  /// Null when there is nobody to have given one.
  final AiConsentStore? consent;

  final VoidCallback onDelete;

  @override
  State<_YourData> createState() => _YourDataState();
}

class _YourDataState extends State<_YourData> {
  /// Null while it is being read.
  bool? _granted;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final granted = await widget.consent?.isGranted();
    if (mounted) setState(() => _granted = granted);
  }

  Future<void> _withdraw(AiConsentStore store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatementDialog(
        title: 'Stop the coach sending your training?',
        body: <Widget>[
          Text(
            'Nothing more goes to the AI provider, and what the coach wrote '
            'on your screens is deleted from this phone. Your plan, runs and '
            'conversations stay. Your coach asks again before it next sends '
            'anything.',
            style: StatementDialog.words,
          ),
        ],
        actions: <Widget>[
          PillButton(
            label: 'Withdraw',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
          QuietButton(
            label: 'Keep it',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await store.withdraw();
    } catch (_) {
      // Read back below, which is what decides what is said.
    }
    final stillGranted = await store.isGranted();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _granted = stillGranted;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          stillGranted
              ? "That didn't save, so nothing changed. Try again."
              : 'Withdrawn. Your coach will ask before it sends anything.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsSection(
    title: 'Your data',
    rows: <RuledRow>[
      if (widget.consent case final AiConsentStore store)
        settingsRow(
          'Coach and AI',
          note: switch (_granted) {
            null => 'Checking…',
            true =>
              'Your training goes to the AI provider, also when you have not '
                  'asked. Tap to withdraw.',
            false => 'Not agreed. Your coach asks before it sends anything.',
          },
          icon: settingsIcon(Icons.forum_outlined),
          mark: false,
          onTap: _granted == true && !_busy
              ? () => unawaited(_withdraw(store))
              : null,
        ),
      settingsRow(
        'Delete account',
        note: 'Permanently remove your runs, profile, and plans',
        // The red is on the mark, and the mark is a bin.
        icon: settingsIcon(Icons.delete_outline, color: AppColors.danger),
        onTap: widget.onDelete,
      ),
    ],
  );
}
