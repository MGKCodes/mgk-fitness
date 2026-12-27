import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';

/// The head of a screen opened from another: the way back, and its title in
/// capitals. It stands over what scrolls, on the same ground, with no bar.
class PageHead extends StatelessWidget {
  const PageHead(
    this.title, {
    super.key,
    this.onBack,
    this.leaves = true,
    this.titleLines = 2,
  });

  /// Written in ordinary case and drawn in capitals.
  final String title;

  /// Null leaves the screen. Given where leaving has something to ask first.
  final VoidCallback? onBack;

  /// Off for a moment that cannot be walked back from, which has no arrow.
  final bool leaves;

  /// The most lines the title takes before it is cut. A screen reader is told
  /// all of it either way.
  final int titleLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The arrow is drawn in the middle of its 48, so this stands it near
      // the margin.
      padding: EdgeInsets.only(
        left: leaves ? 8 : AppSpacing.screen,
        right: AppSpacing.screen,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: <Widget>[
            if (leaves)
              AppIconButton(
                icon: backIcon(context),
                tooltip: 'Back',
                color: AppColors.textLabel,
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              ),
            Expanded(
              child: Semantics(
                header: true,
                label: title,
                excludeSemantics: true,
                child: Text(
                  title.toUpperCase(),
                  maxLines: titleLines,
                  overflow: TextOverflow.ellipsis,
                  style: LiftType.cap(color: AppColors.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
