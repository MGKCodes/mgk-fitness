import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// What the Today tab's sections below the first screen are built from: a
/// title, then ruled rows. No card.
///
/// With an [onTap] the whole section opens something, and the title carries
/// the chevron that says so.
class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.title,
    required this.child,
    this.onTap,
  });

  final String title;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget heading = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: RuledRow.minTarget),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: AppType.text(19, weight: FontWeight.w600),
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 22,
                color: AppColors.textLabel,
              ),
          ],
        ),
      ),
    );

    final Widget section = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // The heading is the section's button to a screen reader. The rows
        // under it are read as what they say.
        MergeSemantics(
          child: Semantics(
            header: true,
            button: onTap != null ? true : null,
            onTap: onTap,
            child: heading,
          ),
        ),
        child,
      ],
    );
    if (onTap == null) return section;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: section,
    );
  }
}

/// One fact: what it is on the left, the figure on the right.
RuledRow factRow(String label, String value) => RuledRow(
  height: 44,
  semanticsLabel: '$label, $value',
  cells: <RuledCell>[
    RuledCell(Text(label, style: AppType.text(16, color: AppColors.textBody))),
    RuledCell.fit(
      Text(value, style: AppType.text(17, weight: FontWeight.w600)),
    ),
  ],
);

/// A row of words, across the whole table.
RuledRow wordsRow(String words, {Color color = AppColors.textBody}) => RuledRow(
  height: 44,
  cells: <RuledCell>[
    RuledCell(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(words, style: AppType.text(15, color: color, line: 22)),
      ),
    ),
  ],
);
