import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_type.dart';

/// The one thin figure that leads a screen.
///
/// Set from the left margin, with no label of its own: direction F puts plain
/// text above or below it. It never wraps and never clips. A value too wide
/// for the room shrinks to fit.
///
/// It does not grow with the phone's text size. It is already the largest
/// thing on the screen, and growing it would push the buttons under it off a
/// small phone. The unit does grow.
class ThinNumeral extends StatelessWidget {
  const ThinNumeral(
    this.value, {
    super.key,
    this.scale = NumeralScale.lead,
    this.unit,
    this.semanticsLabel,
  });

  /// The figure, already formatted: `4:52`, `8.02`.
  final String value;

  final NumeralScale scale;

  /// Set small beside the figure's foot.
  final String? unit;

  /// What a screen reader says instead, for a figure that means little alone:
  /// `Pace, 4 minutes 52`.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final Widget figure = Transform.translate(
      offset: Offset(-scale.inset, 0),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomLeft,
        child: Text(
          value,
          softWrap: false,
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          style: scale.style,
        ),
      ),
    );
    final Widget line = unit == null
        ? figure
        : Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Flexible(child: figure),
              const SizedBox(width: AppSpacing.sm),
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Text(
                  unit!,
                  style: AppType.text(20, weight: FontWeight.w500),
                ),
              ),
            ],
          );

    if (semanticsLabel == null) return MergeSemantics(child: line);
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      child: line,
    );
  }
}
