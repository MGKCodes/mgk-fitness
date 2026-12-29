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
    this.danger = false,
    this.semanticsLabel,
    this.compact = false,
    this.busy = false,
    this.capitals = true,
  }) : assert(!(filled && danger), 'A filled button is not a red one.');

  /// Written in ordinary case, drawn in capitals unless [capitals] is off.
  final String label;

  /// Null draws it disabled.
  final VoidCallback? onPressed;

  /// White with dark text, or an outline for the other answer beside it.
  final bool filled;

  /// Takes something away: its word and its edge in red. Never with [filled].
  final bool danger;

  /// What a screen reader says, where the word alone does not say what it is
  /// done to: `Delete Push`.
  final String? semanticsLabel;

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
    final ink = danger
        ? AppColors.danger
        : filled
        ? AppColors.onPrimary
        : AppColors.textPrimary;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel ?? label,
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
              border: filled
                  ? null
                  : Border.all(
                      color: danger ? AppColors.danger : AppColors.choiceEdge,
                    ),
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

/// A small block for an action on a row, beside what it acts on: `START`.
///
/// Always an outline. The filled block is the screen's own.
class SlabTag extends StatelessWidget {
  const SlabTag({
    super.key,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
  });

  /// Written in ordinary case, drawn in capitals.
  final String label;
  final VoidCallback onPressed;

  /// What a screen reader says, where the word alone does not say which row:
  /// `Start Push`.
  final String? semanticsLabel;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        focusRadius: radius,
        focusInset: const EdgeInsets.symmetric(vertical: 5),
        // 48 to press round a block of 38.
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.choiceEdge),
              borderRadius: radius,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                style: LiftType.text(
                  13,
                  weight: LiftType.heavy,
                  spacing: 1,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
