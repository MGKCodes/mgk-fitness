import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../features/tracking/domain/bar_load.dart';
import 'lift_type.dart';

/// The bar as it has to be loaded, with what goes on each side under it.
///
/// Lift's detail on a set of a barbell lift (decision 0012). It answers the
/// sum a lifter otherwise does in their head at the rack, and it is drawn
/// from the weight on the screen, so changing the weight changes the bar.
///
/// It says the bar it assumed. A lifter on a lighter bar sees at once why the
/// plates are not theirs.
class LoadedBar extends StatelessWidget {
  const LoadedBar({
    super.key,
    required this.load,
    required this.unit,
    this.height = 120,
    this.bleed = 0,
    this.oneLine = false,
  });

  final BarLoad load;
  final MassUnit unit;

  /// How tall the drawing stands. A 20 kg plate is as tall as this.
  final double height;

  /// How far the bar runs past each side of the width given, to reach the
  /// screen's edges from inside a page's margins.
  final double bleed;

  /// The bar's own weight beside the plates and not under them, where the
  /// drawing needs the height.
  final bool oneLine;

  String get _caption {
    final each = 'Each side  ${load.sideLabel}';
    if (load.isExact) return each;
    return '$each, and ${BarLoad.plateLabel(load.left)} more';
  }

  @override
  Widget build(BuildContext context) {
    final bar = BarLoad.plateLabel(load.bar);
    final barWeight = Text(
      '$bar ${unit.suffix} bar',
      style: LiftType.text(13, color: AppColors.textTertiary),
    );
    return Semantics(
      label: 'On a $bar ${unit.suffix} bar. $_caption.',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: height,
            child: LayoutBuilder(
              builder: (context, box) => OverflowBox(
                maxWidth: box.maxWidth + 2 * bleed,
                child: SizedBox(
                  width: box.maxWidth + 2 * bleed,
                  height: height,
                  child: CustomPaint(
                    painter: _BarPainter(load.side, metric: unit.isMetric),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Never wrapped, however many plates: a second line would push the
          // bar up.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CapLabel(_caption),
                if (oneLine) ...<Widget>[const SizedBox(width: 12), barWeight],
              ],
            ),
          ),
          if (!oneLine) ...<Widget>[const SizedBox(height: 2), barWeight],
        ],
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter(this.side, {required this.metric});

  final List<double> side;
  final bool metric;

  /// How thick a plate is on a 390 wide screen, and how tall beside the
  /// biggest.
  (double, double) _plate(double weight) {
    final big = metric ? 20.0 : 45.0;
    final share = weight / big;
    if (share > 1.01) return (24, 1);
    if (share > 0.99) return (21, 1);
    if (share >= 0.74) return (18, 0.88);
    if (share >= 0.49) return (15, 0.74);
    if (share >= 0.2) return (11, 0.54);
    if (share >= 0.1) return (8, 0.4);
    return (6, 0.32);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final u = w / 390;
    final mid = size.height / 2;
    final full = math.min(size.height, 148 * u);
    final steel = Paint()..color = AppColors.textLabel;
    final plate = Paint()..color = AppColors.textPrimary;

    canvas.drawRect(Rect.fromLTRB(0, mid - 2.5 * u, w, mid + 2.5 * u), steel);
    final collar = 112 * u;
    // A bar with more on it than the sleeve shows has its plates drawn
    // thinner, all of them, so the count is still right.
    final asked = side.fold<double>(0, (sum, p) => sum + _plate(p).$1 + 3) * u;
    final squeeze = math.min(1.0, (collar - 10 * u) / math.max(asked, 1));

    for (final left in const <bool>[true, false]) {
      final edge = left ? collar : w - collar;
      canvas.drawRect(
        Rect.fromLTRB(
          left ? 0 : edge,
          mid - 5 * u,
          left ? edge : w,
          mid + 5 * u,
        ),
        steel,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            left ? edge : edge - 7 * u,
            mid - 15 * u,
            left ? edge + 7 * u : edge,
            mid + 15 * u,
          ),
          Radius.circular(2 * u),
        ),
        steel,
      );

      var at = left ? edge - 3 * u : edge + 3 * u;
      for (final weight in side) {
        final shape = _plate(weight);
        final thick = shape.$1 * u * squeeze;
        final tall = shape.$2 * full;
        final rect = left
            ? Rect.fromLTRB(at - thick, mid - tall / 2, at, mid + tall / 2)
            : Rect.fromLTRB(at, mid - tall / 2, at + thick, mid + tall / 2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(4 * u * squeeze)),
          plate,
        );
        at += (left ? -1 : 1) * (thick + 3 * u * squeeze);
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) =>
      oldDelegate.metric != metric || !_same(oldDelegate.side, side);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
