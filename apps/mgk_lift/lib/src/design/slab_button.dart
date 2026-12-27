import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';

/// Lift's button: a block with squared corners and its word in capitals.
///
/// Fills the width it is given. For a pair, put each in an `Expanded`. One
/// filled button to a screen: it is the thing to press.
class SlabButton extends StatelessWidget {
  const SlabButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.compact = false,
    this.busy = false,
    this.capitals = true,
  });

  /// Written in ordinary case, drawn in capitals unless [capitals] is off.
  final String label;

  /// Null draws it disabled.
  final VoidCallback? onPressed;

  /// White with dark text, or an outline for the other answer beside it.
  final bool filled;

  /// A pair of answers inside a screen, a step shorter than its main action.
  final bool compact;

  /// Swaps the label for a spinner and ignores presses.
  final bool busy;

  /// Off for an answer whose exact words matter, such as agreeing to the
  /// consent sheet.
  final bool capitals;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(14));
  static const double height = 58;
  static const double compactHeight = 52;

  @override
  Widget build(BuildContext context) {
    final enabled = !busy && onPressed != null;
    final ink = filled ? AppColors.onPrimary : AppColors.textPrimary;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      value: busy ? 'Working' : null,
      liveRegion: busy,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: PressScale(
        enabled: enabled,
        onTap: onPressed,
        focusRadius: radius,
        child: Opacity(
          opacity: enabled || busy ? 1 : AppOpacity.disabled,
          child: Container(
            constraints: BoxConstraints(
              minHeight: compact ? compactHeight : height,
              minWidth: double.infinity,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: filled ? AppColors.textPrimary : null,
              border: filled ? null : Border.all(color: AppColors.choiceEdge),
              borderRadius: radius,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: busy
                  ? SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        capitals ? label.toUpperCase() : label,
                        maxLines: 1,
                        style: LiftType.text(
                          15,
                          weight: LiftType.heavy,
                          color: ink,
                          spacing: capitals ? 1.2 : 0.2,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
