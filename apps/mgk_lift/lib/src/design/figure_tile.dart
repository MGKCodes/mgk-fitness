import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';

/// A solid block with a label and one figure in it.
///
/// For the three or four figures that sum a session up: time, sets, heart.
/// Put each in an `Expanded`. The label and the figure are each drawn smaller
/// before either is cut.
class FigureTile extends StatelessWidget {
  const FigureTile({
    super.key,
    required this.label,
    required this.figure,
    this.unit,
    this.semanticsLabel,
    this.minHeight = 74,
  });

  /// The least it stands. A page short of room can ask for less.
  final double minHeight;

  final String label;
  final String figure;
  final String? unit;

  /// What a screen reader says in place of the three.
  final String? semanticsLabel;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(14));

  @override
  Widget build(BuildContext context) {
    final unit = this.unit;
    return Semantics(
      label:
          semanticsLabel ??
          (unit == null ? '$label, $figure' : '$label, $figure $unit'),
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                label.toUpperCase(),
                style: LiftType.text(
                  13,
                  weight: LiftType.bold,
                  color: AppColors.textLabel,
                  spacing: 0.8,
                ),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Text(
                    figure,
                    style: LiftType.text(
                      26,
                      weight: LiftType.heavy,
                      spacing: -0.6,
                      height: 1,
                    ),
                  ),
                  if (unit != null) ...<Widget>[
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      style: LiftType.text(
                        13,
                        weight: LiftType.bold,
                        color: AppColors.textLabel,
                        // No taller than the figure, so a tile with a unit
                        // and one without sit on the same line.
                        height: 1,
                      ),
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

/// The small solid mark that says a lift moved: `+2.5`.
class MoveChip extends StatelessWidget {
  const MoveChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: LiftType.text(
          13,
          weight: LiftType.heavy,
          color: AppColors.onPrimary,
          height: 1.15,
        ),
      ),
    );
  }
}

/// The coach's line with its mark, in a frame that opens the conversation.
class CoachFrame extends StatelessWidget {
  const CoachFrame({super.key, required this.line, this.onTap});

  final String line;

  /// Null draws the line with no arrow: something said, with nowhere to go.
  final VoidCallback? onTap;

  static const BorderRadius radius = BorderRadius.all(Radius.circular(14));

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: 'Coach: $line',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        enabled: onTap != null,
        onTap: onTap,
        focusRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.choiceEdge),
            borderRadius: radius,
          ),
          child: Row(
            children: <Widget>[
              const CoachBadge(),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  line,
                  style: LiftType.text(
                    15,
                    weight: LiftType.medium,
                    height: 1.3,
                  ),
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.textLabel,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
