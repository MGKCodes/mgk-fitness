import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// Lift's own type, on the suite's typeface.
///
/// Run reads thin: a light numeral over a ruled table. Lift reads heavy
/// (decision 0012): the day's name and the figure a screen leads with are set
/// in the black cut, and small labels in tracked capitals, as a training log
/// is headed. `AppType` has neither the black cut nor tracking, so Lift's
/// screens take their styles from here.
///
/// Every figure is the same width, so a column of weights lines up and a
/// clock does not shift as it counts.
abstract final class LiftType {
  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semi = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
  static const FontWeight heavy = FontWeight.w900;

  /// Nothing is set smaller than this, as in the rest of the suite.
  static const double floor = 13;

  static TextStyle text(
    double size, {
    FontWeight weight = regular,
    Color color = AppColors.textPrimary,
    double? spacing,
    double? height,
  }) {
    assert(size >= floor, 'Nothing is set under $floor: asked for $size');
    return TextStyle(
      fontFamily: AppTheme.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// A small label: capitals, tracked out. Give it the text already in
  /// capitals, or use [CapLabel], which also tells a screen reader the words.
  static TextStyle cap({Color color = AppColors.textLabel}) =>
      text(13, weight: bold, color: color, spacing: 1.4);

  /// The day's name, or the figure a screen leads with.
  static TextStyle hero(double size, {Color color = AppColors.textPrimary}) =>
      text(
        size,
        weight: heavy,
        color: color,
        spacing: -size * 0.035,
        height: 0.98,
      );
}

/// A small label in tracked capitals.
///
/// Written in ordinary case and drawn in capitals, so a screen reader says
/// the words and does not spell them.
class CapLabel extends StatelessWidget {
  const CapLabel(this.text, {super.key, this.color = AppColors.textLabel});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      semanticsLabel: text,
      style: LiftType.cap(color: color),
    );
  }
}

/// The figure a screen leads with, in the black cut, with its unit after it.
///
/// Drawn smaller if the width is short of it, and never onto a second line: a
/// weight broken across two lines is two numbers.
class HeroFigure extends StatelessWidget {
  const HeroFigure(
    this.figure, {
    super.key,
    this.size = 88,
    this.unit,
    this.semanticsLabel,
  });

  final String figure;
  final double size;

  /// `KG`, `kg each`. Drawn small after the figure, on its baseline.
  final String? unit;

  /// What a screen reader says in place of the figure and unit.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final unit = this.unit;
    return Semantics(
      label: semanticsLabel ?? (unit == null ? figure : '$figure $unit'),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Text(figure, style: LiftType.hero(size)),
            if (unit != null) ...<Widget>[
              SizedBox(width: size * 0.09),
              Text(
                unit,
                style: LiftType.text(
                  (size * 0.22).clamp(18, 40),
                  weight: LiftType.heavy,
                  color: AppColors.textSoft,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Past this, a row's two ends no longer share a line.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;
