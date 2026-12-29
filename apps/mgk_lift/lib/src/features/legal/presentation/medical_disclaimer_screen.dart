import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../tracking/presentation/today_opening.dart' show QuietAction;
import '../domain/legal_copy.dart';
import 'legal_document_view.dart';

/// The medical disclaimer, as Run's coach asks it (5 October 2026).
///
/// Two modes, one screen, so the wording is identical in both:
///  - **gate**: [onAcknowledge] is given. The lifter accepts before the coach
///    answers anything or builds a plan; declining backs out via [onDecline].
///  - **reference**: both callbacks null. Reachable any time from Privacy &
///    legal, with a normal back button.
class MedicalDisclaimerScreen extends StatelessWidget {
  const MedicalDisclaimerScreen({
    super.key,
    this.onAcknowledge,
    this.onDecline,
  });

  /// Called when the lifter accepts. Null draws the read-only reference.
  final VoidCallback? onAcknowledge;

  /// Called when the lifter declines at the gate.
  final VoidCallback? onDecline;

  bool get _isGate => onAcknowledge != null;

  @override
  Widget build(BuildContext context) {
    final acknowledge = onAcknowledge;
    final decline = onDecline;
    return Scaffold(
      backgroundColor: AppColors.ground,
      // The way out alone: the heading is the page's, where a large text size
      // can wrap it rather than cut it.
      appBar: AppBar(
        backgroundColor: AppColors.ground,
        automaticallyImplyLeading: !_isGate,
        leading: _isGate && decline != null
            ? AppIconButton(
                icon: Icons.close,
                tooltip: 'Not now',
                onPressed: decline,
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: LegalDocumentView(
                document: medicalDisclaimer,
                heading: _isGate ? 'Before we start' : null,
                note: _isGate
                    ? 'Read this before you start with the coach.'
                    : null,
              ),
            ),
            if (acknowledge != null) ...<Widget>[
              const SizedBox(
                width: double.infinity,
                height: 1,
                child: ColoredBox(color: AppColors.hairline),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.lg,
                  AppSpacing.screen,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: <Widget>[
                    // In its own case: it is what somebody agrees to.
                    SlabButton(
                      label: 'I understand',
                      capitals: false,
                      onPressed: acknowledge,
                    ),
                    if (decline != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      QuietAction(label: 'Not now', onPressed: decline),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
