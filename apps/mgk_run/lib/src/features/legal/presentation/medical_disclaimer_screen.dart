import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import '../../auth/presentation/form_pieces.dart';
import '../../coaching/presentation/coach_reportable.dart';
import '../../settings/presentation/settings_pieces.dart';
import '../domain/legal_copy.dart';
import 'legal_document_view.dart';

/// The medical disclaimer.
///
/// Two modes, one screen, because the wording must be identical in both
/// (`docs/medical-disclaimer.md`):
///  - **gate** — [onAcknowledge] is supplied. The runner must accept before the
///    coach generates anything. Declining backs out via [onDecline].
///  - **reference** — both callbacks null. Reachable any time from the legal
///    screen, with a normal back button.
class MedicalDisclaimerScreen extends StatelessWidget {
  const MedicalDisclaimerScreen({
    super.key,
    this.onAcknowledge,
    this.onDecline,
  });

  /// Called when the runner accepts. Null renders the read-only reference view.
  final VoidCallback? onAcknowledge;

  /// Called when the runner declines at the gate.
  final VoidCallback? onDecline;

  bool get _isGate => onAcknowledge != null;

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: _isGate ? 'Before we start' : medicalDisclaimer.title,
    // A gate is left by answering it, so it has no way back of its own.
    canLeave: !_isGate,
    leading: _isGate && onDecline != null
        ? AppIconButton(
            icon: Icons.close,
            tooltip: 'Not now',
            color: AppColors.textPrimary,
            onPressed: onDecline,
          )
        : null,
    foot: _isGate ? _answers() : null,
    children: <Widget>[
      if (_isGate) ...<Widget>[
        // Not "builds a plan": the conversation shows this gate too now, and it
        // builds nothing.
        const Statement('Read this before you start with the coach.'),
        const SizedBox(height: AppSpacing.lg),
      ],
      ...legalDocument(medicalDisclaimer),
    ],
  );

  /// In view from the start, under a rule that says the words go on.
  Widget _answers() => Padding(
    padding: settingsSide,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // With the answers and not in the words above: those are the
            // disclaimer, the same wherever it is read, and this is about the
            // coach they are on the way to.
            Text(
              LongPressToReport.how,
              style: AppType.text(14, color: AppColors.textLabel, line: 20),
            ),
            const SizedBox(height: AppSpacing.md),
            PillButton(label: 'I understand', onPressed: onAcknowledge),
            if (onDecline != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              QuietButton(label: 'Not now', onPressed: onDecline),
            ],
          ],
        ),
      ),
    ),
  );
}
