import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';

/// The coach's mark in direction F: its letter on a white rounded square.
///
/// Decoration beside words that already say who is speaking, so a screen
/// reader skips it. The letter stays inside its square at any text size.
class CoachBadge extends StatelessWidget {
  const CoachBadge({super.key, this.size = 26});

  /// 26 beside a line of text, 30 at the head of the conversation.
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular((size / 3).floorToDouble()),
        ),
        child: Text(
          'C',
          textScaler: TextScaler.noScaling,
          style: AppType.text(
            (size * 0.52).floorToDouble(),
            weight: FontWeight.w800,
            color: AppColors.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// One line from the coach, which opens the conversation on that subject.
///
/// A whole sentence, not a label: `You kept Tuesday easy, so this is on.` A
/// long one wraps and the bar grows. Use one to a screen.
class CoachBar extends StatelessWidget {
  const CoachBar({super.key, required this.line, required this.onTap});

  final String line;

  /// Null draws it disabled.
  final VoidCallback? onTap;

  static const double minHeight = 52;

  /// The badge sits as far from the end of the bar as from its top.
  static const double _start = 13;
  static const double _end = 18;
  static const double _badgeGap = 11;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Coach: $line',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        enabled: enabled,
        onTap: onTap,
        focusRadius: BorderRadius.circular(minHeight / 2),
        child: Opacity(
          opacity: enabled ? 1 : AppOpacity.disabled,
          child: Container(
            constraints: const BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.fromLTRB(
              _start,
              AppSpacing.sm,
              _end,
              AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.veil,
              border: Border.all(color: AppColors.veilEdge),
              borderRadius: BorderRadius.circular(minHeight / 2),
            ),
            child: Row(
              children: <Widget>[
                const CoachBadge(),
                const SizedBox(width: _badgeGap),
                Expanded(
                  child: Text(
                    line,
                    style: AppType.text(15, weight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
