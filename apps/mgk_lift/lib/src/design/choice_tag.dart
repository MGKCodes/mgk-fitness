import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';
import 'slab_button.dart';

/// One of a few things to choose from: an outlined tag, filled white while it
/// is the one chosen.
class ChoiceTag extends StatelessWidget {
  const ChoiceTag({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticsLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// What a screen reader says, where [label] does not say what it is chosen
  /// for: `Push on Monday`.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel ?? label,
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        haptic: false,
        onTap: onTap,
        // 46 to tap around a 36 tag.
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.textPrimary
                  : AppColors.textPrimary.withValues(alpha: 0),
              border: Border.all(
                color: selected ? AppColors.textPrimary : AppColors.choiceEdge,
              ),
              borderRadius: SlabTag.radius,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LiftType.text(
                  14,
                  weight: selected ? LiftType.bold : LiftType.medium,
                  color: selected ? AppColors.onPrimary : AppColors.textSoft,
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
