import 'package:flutter/painting.dart';

import 'app_colors.dart';
import 'app_theme.dart';

/// Text styles for direction F.
///
/// Each one is complete and inherits nothing. The theme's text styles carry
/// Material's own tracking and line heights, and letterforms that pick those
/// up are not the ones the design was approved in.
abstract final class AppType {
  /// The smallest text direction F allows.
  static const double floor = 13;

  /// The name of a screen's subject: `Half marathon`.
  static final TextStyle title = text(
    34,
    weight: FontWeight.w600,
    tracking: -1,
  );

  /// What the coach found, in one sentence.
  static final TextStyle finding = text(19, weight: FontWeight.w600, line: 25);

  /// What the coach says in a conversation.
  static final TextStyle answer = text(18, line: 27);

  /// A sentence or two of supporting copy.
  static final TextStyle body = text(15, color: AppColors.textQuiet, line: 22);

  /// Any other run of text.
  ///
  /// [line] is the height of a line in points, not a multiple. [tabular] locks
  /// digits to one width, for a figure that ticks or sits in a column.
  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    double tracking = 0,
    double? line,
    bool tabular = false,
  }) {
    assert(size >= floor, 'Nothing is set under $floor points.');
    return TextStyle(
      inherit: false,
      fontFamily: AppTheme.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: tracking,
      height: line == null ? null : line / size,
      leadingDistribution: TextLeadingDistribution.even,
      fontFeatures: tabular
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
      decoration: TextDecoration.none,
      textBaseline: TextBaseline.alphabetic,
    );
  }
}

/// The three sizes of the thin figure that leads a screen (`ThinNumeral`).
///
/// All are [FontWeight.w100]. Inter has no ExtraLight cut in this package, and
/// asking for one draws Thin anyway.
enum NumeralScale {
  /// The figure read at arm's length while moving.
  live(
    size: 136,
    line: 136,
    tracking: -8,
    inset: 8,
    unitRise: 0,
    tabular: true,
  ),

  /// The session on the front page: `4 x 1 km`.
  lead(size: 80, line: 84, tracking: -4, inset: 5, unitRise: 0, tabular: false),

  /// What a finished session came to.
  result(
    size: 76,
    line: 76,
    tracking: -4,
    inset: 4,
    unitRise: 3.33,
    tabular: false,
  );

  const NumeralScale({
    required this.size,
    required this.line,
    required this.tracking,
    required this.inset,
    required this.unitRise,
    required this.tabular,
  });

  final double size;
  final double line;
  final double tracking;

  /// The blank space a thin digit has on its left at this size. The figure is
  /// moved back by it, so it lines up with the text above and below.
  final double inset;

  /// How far the unit beside the figure sits above the figure's baseline.
  /// Nought is on it. Only [result] is lifted, because that is how `8.02 km`
  /// was approved.
  final double unitRise;
  final bool tabular;

  TextStyle get style => AppType.text(
    size,
    weight: FontWeight.w100,
    tracking: tracking,
    line: line,
    tabular: tabular,
  );
}
