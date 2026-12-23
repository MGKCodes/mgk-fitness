import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';
import 'shrink_to_fit.dart';

/// A few short answers side by side, one of which can be chosen: `Easy`,
/// `Fine`, `Hard`, `All out`.
///
/// For up to four answers of a word or two. Longer ones, or answers that come
/// from the coach, belong in `OptionStack`, one to a row. An answer too wide
/// for its pill shrinks, though never under [AppType.floor]. Past that it takes
/// a second line.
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

  /// The least a pill takes. A second line can make it taller.
  static const double height = 44;

  static const double _textSize = 14;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onSelected == null ? AppOpacity.disabled : 1,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < labels.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            Expanded(child: _pill(context, i)),
          ],
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, int index) {
    final double drawn = MediaQuery.textScalerOf(context).scale(_textSize);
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
        focusRadius: BorderRadius.circular(height / 2),
        child: Container(
          constraints: const BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: chosen ? AppColors.textPrimary : null,
            border: chosen ? null : Border.all(color: AppColors.choiceEdge),
            borderRadius: BorderRadius.circular(height / 2),
          ),
          child: Center(
            heightFactor: 1,
            child: ShrinkToFit(
              keep: ShrinkKeep.line,
              minScale: AppType.floor / drawn,
              child: Text(
                labels[index],
                textAlign: TextAlign.center,
                style: AppType.text(
                  _textSize,
                  weight: FontWeight.w600,
                  color: chosen ? AppColors.onPrimary : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
