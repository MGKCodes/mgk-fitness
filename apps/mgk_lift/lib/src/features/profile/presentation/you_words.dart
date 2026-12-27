import 'package:mgk_units/mgk_units.dart';

/// Tonnes past four figures. `47,500 kg` is a number you read; `47.5 t` is one
/// you take in. [value] is already in [unit].
///
/// Pounds get thousands separators instead: a short ton is 2,000 lb, and
/// nobody measures barbell volume in it.
String compactVolume(double value, MassUnit unit) {
  final (:figure, :tonnes) = volumeFigure(value, unit);
  return '$figure ${tonnes ? 't' : unit.suffix}';
}

/// The figure of [compactVolume] on its own, and whether it is in tonnes, for
/// a figure set apart from its unit.
({String figure, bool tonnes}) volumeFigure(double value, MassUnit unit) {
  if (unit == MassUnit.pounds) {
    return (
      figure: value >= 10000 ? _thousands(value.round()) : '${value.round()}',
      tonnes: false,
    );
  }
  if (value >= 1000) {
    return (figure: (value / 1000).toStringAsFixed(1), tonnes: true);
  }
  return (figure: '${value.round()}', tonnes: false);
}

String _thousands(int n) {
  final digits = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
