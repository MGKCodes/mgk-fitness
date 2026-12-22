import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_type.dart';
import 'shrink_to_fit.dart';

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

  /// Set small beside the figure, on its baseline, however far the figure has
  /// had to shrink. [NumeralScale.unitRise] lifts it where a scale asks.
  final String? unit;

  /// What a screen reader says in place of the figure **and the unit**, for a
  /// figure that means little alone. Write the unit into it: `Pace, 4 minutes
  /// 52 a kilometre`.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final Widget figure = Transform.translate(
      offset: Offset(-scale.inset, 0),
      child: ShrinkToFit(
        keep: ShrinkKeep.line,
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
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Flexible(child: figure),
              const SizedBox(width: AppSpacing.sm),
              Transform.translate(
                offset: Offset(0, -scale.unitRise),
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
