import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/training_plan.dart';

/// Weekly distance across a plan as one line: solid up to this week, dotted
/// after it.
///
/// **A picture of a plan, not a chart to read values off.** The *shape* is
/// what has been decided: up through the build, down at each easier week, away
/// into the taper. The figures are in the tables under it.
///
/// **A plan of up to 105 weeks fits the same width** (ADR-0053). Past the
/// point where dots would run together the weeks to come are a thinner, dimmer
/// line instead, and a plan that opens with base weeks has them marked off and
/// named, because eighty weeks of the same distance otherwise reads as a plan
/// that is not working.
class PlanVolumeLine extends StatefulWidget {
  const PlanVolumeLine({
    super.key,
    required this.weeks,
    required this.unit,
    this.currentIndex,
    this.height = 84,
  });

  final List<SkeletonWeek> weeks;
  final UnitSystem unit;

  /// The 1-based week the runner is in. Null before the plan has started,
  /// which draws the whole of it as still to come.
  final int? currentIndex;

  final double height;

  @override
  State<PlanVolumeLine> createState() => _PlanVolumeLineState();
}

class _PlanVolumeLineState extends State<PlanVolumeLine>
    with SingleTickerProviderStateMixin {
  /// It draws itself once, left to right: a plan is a progression, and this is
  /// the one place that motion says so.
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: AppMotion.slow,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _draw.value = 1;
      return;
    }
    _draw.forward();
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  String _said() {
    if (widget.weeks.isEmpty) return '';
    final SkeletonWeek peak = widget.weeks.reduce(
      (a, b) => b.volumeMeters > a.volumeMeters ? b : a,
    );
    String far(SkeletonWeek week) => Distance.meters(
      week.volumeMeters,
    ).format(widget.unit, fractionDigits: 0);
    final SkeletonWeek first = widget.weeks.first;
    return far(first) == far(peak)
        ? 'Weekly distance, level at ${far(first)}'
        : 'Weekly distance, from ${far(first)} in week 1 to ${far(peak)} in '
              'week ${peak.index}';
  }

  @override
  Widget build(BuildContext context) {
    final int base = widget.weeks.where((w) => w.easyOnly).length;
    final int build = widget.weeks.length - base;
    final TextStyle named = AppType.text(13, color: AppColors.textQuiet);

    if (widget.weeks.length < 2) return const SizedBox.shrink();
    return Semantics(
      label: _said(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: widget.height,
            child: AnimatedBuilder(
              animation: _draw,
              builder: (context, _) => CustomPaint(
                painter: _LinePainter(
                  weeks: widget.weeks,
                  baseWeeks: base,
                  currentIndex: widget.currentIndex,
                  progress: AppMotion.entrance.transform(_draw.value),
                ),
              ),
            ),
          ),
          if (base > 0) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              // One at each end, as the two parts of the line are.
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Flexible(
                  child: Text(
                    base == 1 ? '1 base week' : '$base base weeks',
                    style: named,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Flexible(
                  child: Text(
                    '$build-week build',
                    textAlign: TextAlign.end,
                    style: named,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.weeks,
    required this.baseWeeks,
    required this.progress,
    this.currentIndex,
  });

  final List<SkeletonWeek> weeks;
  final int baseWeeks;
  final int? currentIndex;

  /// 0 to 1: how much of the line has been drawn.
  final double progress;

  /// Room for the dot at each end, and for half a stroke above and below.
  static const double _side = 6;
  static const double _above = 8;
  static const double _below = 8;

  /// The least room between two weeks that dots can be told apart in.
  static const double _dotted = 8;

  @override
  void paint(Canvas canvas, Size size) {
    if (weeks.length < 2) return;

    final Iterable<double> volumes = weeks.map((w) => w.volumeMeters);
    final double peak = volumes.reduce(math.max);
    final double least = volumes.reduce(math.min);
    final double step = (size.width - _side * 2) / (weeks.length - 1);
    final double room = size.height - _above - _below;

    // From the smallest week to the largest, so that a plan which never drops
    // below half its peak still has a shape. A plan of level weeks has none,
    // and is a level line half way up.
    Offset at(int i) => Offset(
      _side + step * i,
      _above +
          room *
              (peak == least
                  ? 0.5
                  : 1 - (weeks[i].volumeMeters - least) / (peak - least)),
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, -_above, size.width * progress, size.height + _below),
    );

    // Where the base ends and the build begins.
    if (baseWeeks > 0 && baseWeeks < weeks.length) {
      final double x = _side + step * (baseWeeks - 0.5);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()..color = AppColors.hairline,
      );
    }

    final int? current = currentIndex;
    final int now = current == null ? 0 : current.clamp(1, weeks.length) - 1;
    final bool close = step < _dotted;

    Path through(int from, int to) {
      final Path path = Path()..moveTo(at(from).dx, at(from).dy);
      for (int i = from + 1; i <= to; i++) {
        path.lineTo(at(i).dx, at(i).dy);
      }
      return path;
    }

    final Paint ahead = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = close ? 1.5 : 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = close ? AppColors.textLabel : AppColors.textQuiet;
    final Path rest = through(now, weeks.length - 1);
    if (close) {
      canvas.drawPath(rest, ahead);
    } else {
      for (final ui.PathMetric metric in rest.computeMetrics()) {
        for (double d = 0; d < metric.length; d += 8) {
          canvas.drawPath(metric.extractPath(d, d + 2), ahead);
        }
      }
    }

    if (current != null) {
      canvas.drawPath(
        through(0, now),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = close ? 2 : 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = AppColors.textPrimary,
      );
      canvas.drawCircle(at(now), 6, Paint()..color = AppColors.textPrimary);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.progress != progress ||
      old.currentIndex != currentIndex ||
      old.weeks != weeks;
}
