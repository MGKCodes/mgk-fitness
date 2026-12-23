import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'coach_conversation.dart';

/// What the coach made of the week that has just ended, at the top of the Coach
/// tab until the next one does.
///
/// Plain text, and nothing in it is a link. The button is drawn only when the
/// coach thought the week ahead might not suit and there is one to change. It
/// says nothing of what the change would be, because the coach does not.
class CoachCheckIn extends StatelessWidget {
  const CoachCheckIn({
    super.key,
    required this.text,
    required this.onReport,
    required this.reported,
    this.onAdjust,
  });

  final String text;

  /// Null draws no button.
  final VoidCallback? onAdjust;

  /// As for anything else a model wrote ([CoachAnswer.onReport]).
  final VoidCallback onReport;
  final bool reported;

  static const String title = 'Last week';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Semantics(
        header: true,
        child: Text(
          title,
          style: AppType.text(
            26,
            weight: FontWeight.w600,
            tracking: -0.5,
            line: 32,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      CoachAnswer(text: text, onReport: onReport, reported: reported),
      if (onAdjust != null) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        PillButton(
          label: 'Adjust this week',
          kind: PillButtonKind.quietOnPhoto,
          size: PillButtonSize.compact,
          onPressed: onAdjust,
        ),
      ],
    ],
  );
}
