import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';

/// What you said to the coach: a white bubble at the right, with one tight
/// corner pointing at you.
///
/// Only your side has a bubble in direction F. The coach's answer is plain
/// text across the screen, in [AppType.answer]. The side and the colour say
/// whose words these are, so a screen reader is told in words: `You: ...`.
class QuestionBubble extends StatelessWidget {
  const QuestionBubble(this.text, {super.key});

  final String text;

  /// Never the full width of the screen, so which side it is on is plain.
  static const double maxWidth = 270;

  static const EdgeInsets _padding = EdgeInsets.symmetric(
    horizontal: 17,
    vertical: 13,
  );

  @override
  Widget build(BuildContext context) {
    const Radius round = Radius.circular(AppRadius.bubble);
    return Align(
      alignment: Alignment.centerRight,
      heightFactor: 1,
      child: Container(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        padding: _padding,
        decoration: const BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.only(
            topLeft: round,
            topRight: round,
            bottomLeft: round,
            bottomRight: Radius.circular(AppRadius.bubbleTail),
          ),
        ),
        child: Text(
          text,
          semanticsLabel: 'You: $text',
          style: AppType.text(
            16,
            weight: FontWeight.w500,
            color: AppColors.onPrimary,
            line: 23,
          ),
        ),
      ),
    );
  }
}
