import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../domain/route_metrics.dart';
import '../domain/run_point.dart';

/// The shape of a run, drawn on the Finished screen's photograph.
///
/// A picture and not a map: no streets, no pins, nothing to touch. The map is
/// further down the same page. Broken wherever recording stopped, by the rule
/// the map and the distance use ([traceSegments]).
///
/// **It draws itself when the run has just finished** and is simply there when
/// the run is opened from the log. It is there at once for somebody who has
/// asked their phone for less motion.
class RouteSketch extends StatefulWidget {
  const RouteSketch({super.key, required this.points, required this.animate});

  final List<RunPoint> points;
  final bool animate;

  @override
  State<RouteSketch> createState() => _RouteSketchState();
}

class _RouteSketchState extends State<RouteSketch>
    with SingleTickerProviderStateMixin {
  /// Long enough to read as a route being traced, short enough that nobody
  /// waiting for their splits resents it.
  static const Duration _draw = Duration(milliseconds: 1100);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _draw,
    value: widget.animate ? 0 : 1,
  );

  late final Animation<double> _reveal = CurvedAnimation(
    parent: _controller,
    // Sets off at once and eases into the finish.
    curve: Curves.easeOutCubic,
  );

  /// Worked out once: a trace is thousands of points and the line is redrawn
  /// every frame while it draws itself.
  late List<List<Offset>> _lines = _flatten(widget.points);

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.animate) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
      return;
    }
    _controller.forward();
  }

  @override
  void didUpdateWidget(RouteSketch old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) _lines = _flatten(widget.points);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SketchPainter(_lines, _reveal),
  );

  /// The most points the line is drawn with. More cannot be seen at this size.
  static const int _most = 400;

  /// The trace on a flat page, north up, in one unit both ways.
  static List<List<Offset>> _flatten(List<RunPoint> points) {
    final List<List<RunPoint>> segments = <List<RunPoint>>[
      for (final List<RunPoint> s in traceSegments(points))
        if (s.length > 1) s,
    ];
    if (segments.isEmpty) return const <List<Offset>>[];
    final int total = segments.fold(0, (n, s) => n + s.length);
    final int step = math.max(1, (total / _most).ceil());
    // A degree of longitude is shorter than one of latitude, by this much.
    final double across = math.cos(
      segments.first.first.latitude * math.pi / 180,
    );
    Offset flat(RunPoint p) => Offset(p.longitude * across, -p.latitude);
    return <List<Offset>>[
      for (final List<RunPoint> s in segments)
        <Offset>[
          for (int i = 0; i < s.length - 1; i += step) flat(s[i]),
          flat(s.last),
        ],
    ];
  }
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.lines, this.reveal) : super(repaint: reveal);

  final List<List<Offset>> lines;
  final Animation<double> reveal;

  static const double _stroke = 5;

  @override
  void paint(Canvas canvas, Size size) {
    if (lines.isEmpty) return;
    double left = double.infinity, top = double.infinity;
    double right = -double.infinity, bottom = -double.infinity;
    for (final Offset p in lines.expand((l) => l)) {
      left = math.min(left, p.dx);
      right = math.max(right, p.dx);
      top = math.min(top, p.dy);
      bottom = math.max(bottom, p.dy);
    }
    final Rect room = (Offset.zero & size).deflate(_stroke / 2);
    // Never nought: an out-and-back due north has no width at all.
    final double scale = math.min(
      room.width / math.max(right - left, 1e-9),
      room.height / math.max(bottom - top, 1e-9),
    );
    final Offset middle = Offset((left + right) / 2, (top + bottom) / 2);
    Offset at(Offset p) => room.center + (p - middle) * scale;

    int budget = (lines.fold(0, (n, l) => n + l.length) * reveal.value).round();
    final Path path = Path();
    for (final List<Offset> line in lines) {
      if (budget < 2) break;
      path.addPolygon(line.take(budget).map(at).toList(), false);
      budget -= line.length;
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.textPrimary,
    );
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      !identical(old.lines, lines) || old.reveal != reveal;
}
