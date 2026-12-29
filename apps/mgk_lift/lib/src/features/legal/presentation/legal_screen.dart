import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../auth/domain/account.dart';
import '../domain/account_deleter.dart';
import '../domain/legal_copy.dart';
import 'delete_account_screen.dart';
import 'legal_document_screen.dart';
import 'medical_disclaimer_screen.dart';

/// Privacy & legal: the one place the compliance surfaces are reachable from.
///
/// The three documents are data-rights surfaces, so they live together rather
/// than being scattered across Settings. Deliberately the same shape as run's
/// legal screen, so the two apps do not present compliance differently.
///
/// A self-contained route: push it from anywhere, take what it shows as
/// parameters, so it renders against fakes in tests and in the preview.
class LegalScreen extends StatelessWidget {
  const LegalScreen({
    super.key,
    this.email,
    this.auth,
    this.deleter,
    this.onSignedOut,
    this.onAccountGone,
    this.eraseThisPhone,
    this.onManageSubscription,
  });

  /// Shown at the top when signed in, so it is obvious which account the
  /// rights below apply to. Null when signed out, which is an ordinary state
  /// here — tracking works without an account, and the documents are readable
  /// before anybody has one.
  final String? email;

  /// The two halves of deletion. **Both null hides the row**, which is the
  /// honest state for a build with no server: an app that cannot delete an
  /// account should not offer to, and Guideline 5.1.1(v) only applies where one
  /// can be created in the first place.
  final AuthService? auth;
  final AccountDeleter? deleter;

  /// Where to go once the account is gone and the session has ended.
  final VoidCallback? onSignedOut;

  /// See [DeleteAccountScreen.onAccountGone].
  final Future<void> Function()? onAccountGone;

  /// See [DeleteAccountScreen.eraseThisPhone].
  final Future<void> Function()? eraseThisPhone;

  /// See [DeleteAccountScreen.onManageSubscription].
  final VoidCallback? onManageSubscription;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Privacy & legal'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                children: <Widget>[
                  if (email case final String email) ...<Widget>[
                    Text(
                      email,
                      style: LiftType.text(15, color: AppColors.textLabel),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  LiftRow(
                    name: termsOfUse.title,
                    under: 'What you agree to by using the app',
                    onTap: () => _push(
                      context,
                      const LegalDocumentScreen(document: termsOfUse),
                    ),
                  ),
                  LiftRow(
                    name: privacyPolicy.title,
                    under: 'What we collect, and who we share it with',
                    onTap: () => _push(
                      context,
                      const LegalDocumentScreen(document: privacyPolicy),
                    ),
                  ),
                  LiftRow(
                    name: aiDisclosure.title,
                    // The line names the provider rather than saying "learn
                    // more". Somebody who never opens the screen should still
                    // leave this list knowing their words go to a third party.
                    under: 'What is sent to OpenRouter, and what is not',
                    onTap: () => _push(
                      context,
                      const LegalDocumentScreen(document: aiDisclosure),
                    ),
                  ),
                  // What the coach asks to be accepted before it answers
                  // anything, readable again here, as on Run's legal screen.
                  LiftRow(
                    name: medicalDisclaimer.title,
                    under: 'The coach and its plans are not medical advice',
                    onTap: () =>
                        _push(context, const MedicalDisclaimerScreen()),
                  ),
                  const SizedBox(
                    height: 1,
                    child: ColoredBox(color: AppColors.hairline),
                  ),

                  // Deletion is a data right, so it belongs with the documents
                  // that describe the others rather than under Account, where
                  // it would sit next to Sign out and be one mis-tap away from
                  // it.
                  if (auth case final AuthService service
                      when deleter != null &&
                          service.current != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxl),
                    LiftRows(
                      label: 'Your data',
                      rows: <Widget>[
                        LiftRow(
                          name: 'Delete account',
                          // Says there is a choice, so the row is not read as
                          // the one irreversible thing it could have been.
                          under: 'This app only, or your whole account',
                          ink: AppColors.danger,
                          onTap: () => _push(
                            context,
                            DeleteAccountScreen(
                              auth: service,
                              deleter: deleter!,
                              onSignedOut: onSignedOut,
                              onAccountGone: onAccountGone,
                              eraseThisPhone: eraseThisPhone,
                              onManageSubscription: onManageSubscription,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
