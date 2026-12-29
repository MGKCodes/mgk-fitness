import 'package:meta/meta.dart';
import 'package:mgk_units/mgk_units.dart';

/// What goes on each side of a barbell to make a weight.
///
/// Worked out, never stored: the session keeps the weight and this says how
/// to load it. It assumes the ordinary bar, 20 kg or 45 lb, and the plates a
/// gym has without looking for them. A lifter on another bar is told the bar
/// it assumed, on the screen, so the sum can be checked.
@immutable
class BarLoad {
  const BarLoad({required this.bar, required this.side, required this.left});

  /// The bar's own weight, in the unit asked for.
  final double bar;

  /// The plates on one side, heaviest first, in the unit asked for.
  final List<double> side;

  /// What is left over on each side that no plate makes up. Zero for a weight
  /// a bar can be loaded to.
  final double left;

  bool get isExact => left.abs() < 0.001;

  static const List<double> _kilograms = <double>[25, 20, 15, 10, 5, 2.5, 1.25];
  static const List<double> _pounds = <double>[45, 35, 25, 10, 5, 2.5];

  /// The load for [total] on the bar, worked in [unit].
  ///
  /// Null when [total] is less than the bar weighs: there is nothing to draw,
  /// and a screen says nothing rather than a bar with no plates on it that the
  /// lifter is not using.
  static BarLoad? of(Mass total, MassUnit unit) {
    final bar = unit.isMetric ? 20.0 : 45.0;
    final plates = unit.isMetric ? _kilograms : _pounds;
    // The figure the lifter sees, so the plates add up to the number on the
    // screen and not to a conversion of it.
    final shown = total.displayValue(unit);
    if (shown < bar - 0.001) return null;
    var left = (shown - bar) / 2;
    final side = <double>[];
    for (final plate in plates) {
      while (left >= plate - 0.001) {
        side.add(plate);
        left -= plate;
      }
    }
    return BarLoad(bar: bar, side: side, left: left < 0.001 ? 0 : left);
  }

  /// `20 + 1.25`, or `Bar only` with no plates on it.
  String get sideLabel {
    if (side.isEmpty) return 'Bar only';
    return side.map(plateLabel).join(' + ');
  }

  /// `1.25` and `20`: a plate's weight as it is stamped on it.
  static String plateLabel(double plate) {
    if (plate == plate.roundToDouble()) return plate.round().toString();
    final text = plate.toStringAsFixed(2);
    return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
  }
}
