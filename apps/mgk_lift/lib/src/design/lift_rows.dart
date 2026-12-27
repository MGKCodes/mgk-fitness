import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_type.dart';

/// A heading in capitals over rows between hairlines.
class LiftRows extends StatelessWidget {
  const LiftRows({
    super.key,
    required this.label,
    required this.rows,
    this.end,
    this.endPressed = false,
  });

  final String label;

  /// What the heading's own right end says or does.
  final Widget? end;

  /// Whether [end] is pressed, and so brings its own room under the heading.
  final bool endPressed;

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Wraps rather than shrinks: at a large text size the two do not
        // share a line.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          children: <Widget>[CapLabel(label), ?end],
        ),
        SizedBox(height: endPressed ? 0 : AppSpacing.sm),
        ...rows,
        const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
      ],
    );
  }
}

/// One row: what it is, what is under that, and its figure at the right.
class LiftRow extends StatelessWidget {
  const LiftRow({
    super.key,
    required this.name,
    this.end,
    this.under,
    this.quiet = false,
    this.setting = false,
    this.ink,
    this.said,
    this.hint,
    this.mark,
    this.onTap,
  });

  final String name;
  final String? end;
  final String? under;

  /// Set back: a row waiting for something to put in it.
  final bool quiet;

  /// [end] is what something is set to rather than a figure: in an ordinary
  /// weight, and under the name when the two do not share a line, since a
  /// setting can be somebody's name.
  final bool setting;

  /// Colours the row's words, for one that reports something wrong or that
  /// takes something away.
  final Color? ink;

  /// What a screen reader says for the row. Without one it says its words.
  final String? said;
  final String? hint;

  /// A small mark before the arrow. Nothing in it is read out: [said] has to
  /// say what it means.
  final Widget? mark;

  /// Null leaves the row as text, with no arrow.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final end = this.end;
    final under = this.under;

    final title = Text(
      name,
      style: LiftType.text(
        16,
        weight: quiet ? LiftType.regular : LiftType.semi,
        color: ink ?? (quiet ? AppColors.textLabel : AppColors.textPrimary),
        height: 1.2,
      ),
    );
    final figure = end == null
        ? null
        : Text(
            end,
            style: setting
                ? LiftType.text(
                    16,
                    color: ink ?? AppColors.textLabel,
                    height: 1.2,
                  )
                : LiftType.text(
                    17,
                    weight: quiet ? LiftType.regular : LiftType.heavy,
                    color: quiet ? AppColors.textLabel : AppColors.textPrimary,
                    height: 1.2,
                  ),
          );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        title,
        if (under != null) ...<Widget>[
          const SizedBox(height: 3),
          Text(
            under,
            style: LiftType.text(14, color: AppColors.textLabel, height: 1.3),
          ),
        ],
      ],
    );

    final body = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: figure == null
                ? words
                // A weight goes under a name it has no room beside. A count
                // is short enough to keep its column.
                : setting || isLargeText(context) && end!.length > 4
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    children: <Widget>[words, figure],
                  )
                : Row(
                    children: <Widget>[
                      Expanded(child: words),
                      const SizedBox(width: AppSpacing.md),
                      figure,
                    ],
                  ),
          ),
          if (mark case final mark?) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            mark,
          ],
          if (tap != null) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textLabel,
            ),
          ],
        ],
      ),
    );

    return Semantics(
      container: true,
      button: tap != null,
      label: said ?? <String>[name, ?end, ?under].join(', '),
      hint: hint,
      onTap: tap,
      excludeSemantics: true,
      child: tap == null
          ? body
          : PressScale(
              // A list is scrolled as often as it is pressed.
              haptic: false,
              onTap: tap,
              // Clear, not absent: the whole row takes the press.
              child: ColoredBox(color: Colors.transparent, child: body),
            ),
    );
  }
}
