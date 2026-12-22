import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';

/// A few short answers side by side, one of which can be chosen: `Easy`,
/// `Fine`, `Hard`, `All out`.
///
/// For up to four answers of a word or two. Longer ones, or answers that come
/// from the coach, belong in `OptionStack`, one to a row. A word that does not
/// fit its pill at a large text size shrinks to the pill.
class ChoicePills extends StatelessWidget {
  const ChoicePills({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<String> labels;

  /// Null when nothing has been chosen yet.
  final int? selectedIndex;

  /// Null draws the row disabled.
  final ValueChanged<int>? onSelected;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onSelected == null ? 0.45 : 1,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < labels.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(child: _pill(i)),
          ],
        ],
      ),
    );
  }

  Widget _pill(int index) {
    final bool chosen = index == selectedIndex;
    final VoidCallback? onTap = onSelected == null
        ? null
        : () => onSelected!(index);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      label: labels[index],
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        enabled: onTap != null,
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: chosen ? AppColors.textPrimary : null,
            border: chosen ? null : Border.all(color: AppColors.choiceEdge),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              labels[index],
              style: AppType.text(
                14,
                weight: FontWeight.w600,
                color: chosen ? AppColors.onPrimary : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
