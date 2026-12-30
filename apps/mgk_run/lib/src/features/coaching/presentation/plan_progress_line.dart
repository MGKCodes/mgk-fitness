import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../domain/plan_build_step.dart';
import '../domain/plan_shape.dart';

/// How far along its line the dot is while a plan is made.
///
/// **It moves on what has finished, and on nothing else that is known.** A
/// plan is three steps ([PlanBuildStep]) and each owns a stretch of the line.
/// Inside a step the dot creeps toward the end of its stretch and slows as it
/// nears it, so it never stands still and never arrives before the work has.
/// When a step really finishes, the dot closes whatever gap was left and the
/// next stretch begins.
///
/// There is no clock in this and no promise of one. The phone does not know
/// how long the model will take, and the only figures there were when this was
/// drawn (two plans, in December 2026) are not enough to state a usual time.
/// The paces below are how quickly the dot *looks* busy, not a forecast.
///
/// The numbers are the ones in the film this was chosen from
/// (`design/coach-wait/src/Progress.tsx`). Change one and change the other.
abstract final class PlanProgress {
  /// How far along the line each step may take the dot. The last stops short
  /// of the end: the end is for the plan arriving.
  static const List<double> marks = <double>[0.55, 0.8, 0.96];

  /// How quickly the dot closes on the end of its stretch, in seconds.
  static const List<double> pace = <double>[3.4, 1.9, 1.5];

  /// How long the dot takes to close the gap a finished step left.
  static const double catchUp = 0.45;

  /// The same, where nobody says which step is being done: one long stretch.
  static const double unknownPace = 6;

  /// Where the dot is.
  ///
  /// [done] is how many steps have finished, [since] the seconds since the
  /// last of them did (or since the wait began), and [from] where the dot was
  /// at that moment.
  static double at({
    required int done,
    required double since,
    required double from,
  }) {
    final double t = math.max(0, since);
    if (done >= marks.length) {
      return from +
          (1 - from) * Curves.easeInOut.transform((t / 0.6).clamp(0.0, 1.0));
    }
    final double floor = done == 0 ? 0 : marks[done - 1];
    final double caught =
        from +
        (floor - from) *
            AppMotion.entrance.transform((t / catchUp).clamp(0.0, 1.0));
    final double crept =
        (marks[done] - floor) * (1 - math.exp(-t / pace[done]));
    return caught + crept;
  }

  /// Where the dot rests with nothing moving: at the end of what has finished.
  static double resting(int done) => done <= 0
      ? 0
      : done >= marks.length
      ? 1
      : marks[done - 1];

  /// Where the dot is when no step is reported: creeping the whole way.
  static double unknown(double since) =>
      marks.last * (1 - math.exp(-math.max(0, since) / unknownPace));
}

/// The name each step is shown by. Approved with the films on 30 December
/// 2026. They name a step and nothing else: no seconds, no "nearly there".
String planBuildStepName(PlanBuildStep step) => switch (step) {
  PlanBuildStep.outline => 'The outline',
  PlanBuildStep.firstWeek => 'Your first week',
  PlanBuildStep.weekAfter => 'The week after',
};

/// The wait for a plan: the plan's own dotted line, laid once, with the dot as
/// far along as the work has got.
///
/// It is the drawing "The whole block" makes on the Plan tab, where what is to
/// come is dotted and a dot marks where the runner is. Nothing of a new plan
/// has been run, so all of it is dotted: faint where the dot has not been,
/// bright behind it. The runner can see what is left from the first frame.
///
/// **The line's shape says what kind of plan is being made, not what is in
/// it.** The outline does not exist yet, so this cannot be the runner's own
/// weeks. It is one of three plain shapes, chosen by [shape]: a build that
/// peaks and tapers, a build with no taper, and a level one for a rhythm,
/// which goes nowhere on purpose (ADR-0011) and must not be drawn climbing.
///
/// With [progress] it names the step under way and counts it. Without, there
/// is nothing honest to count, so it draws the line alone.
///
/// Under Reduce Motion nothing creeps or breathes: the dot rests at the end of
/// what has finished and moves on when the next step does.
class PlanProgressLine extends StatefulWidget {
  const PlanProgressLine({
    super.key,
    this.progress,
    this.shape = PlanShape.block,
  });

  /// The step last finished, or null while the first is under way. Null for
  /// the listenable itself where nobody reports steps.
  final ValueListenable<PlanBuildStep?>? progress;

  final PlanShape shape;

  /// How tall the line is drawn.
  static const double height = 44;

  @override
  State<PlanProgressLine> createState() => _PlanProgressLineState();
}

class _PlanProgressLineState extends State<PlanProgressLine>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);

  /// Seconds since the wait began.
  double _now = 0;

  /// When the last step finished, on the same clock, and where the dot was.
  double _stepAt = 0;
  double _from = 0;
  int _done = 0;
  bool _still = false;

  int get _reported => widget.progress?.value?.number ?? 0;

  @override
  void initState() {
    super.initState();
    _done = _reported;
    _from = PlanProgress.resting(_done);
    widget.progress?.addListener(_stepped);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(PlanProgressLine old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      old.progress?.removeListener(_stepped);
      widget.progress?.addListener(_stepped);
      _stepped();
    }
  }

  @override
  void dispose() {
    widget.progress?.removeListener(_stepped);
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) =>
      setState(() => _now = elapsed.inMicroseconds / 1e6);

  void _stepped() {
    final int reported = _reported;
    if (reported == _done || !mounted) return;
    setState(() {
      // A count that starts again (a second attempt) starts the line again.
      _from = reported < _done ? 0 : _reached;
      _done = reported;
      _stepAt = _now;
    });
  }

  double get _reached {
    if (_still) return PlanProgress.resting(_done);
    if (widget.progress == null) return PlanProgress.unknown(_now);
    return PlanProgress.at(done: _done, since: _now - _stepAt, from: _from);
  }

  @override
  Widget build(BuildContext context) {
    final PlanBuildStep under =
        PlanBuildStep.values[_done.clamp(0, PlanBuildStep.values.length - 1)];
    final TextStyle label = AppType.text(
      13,
      color: AppColors.textLabel,
      line: 18,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ExcludeSemantics(
          child: SizedBox(
            height: PlanProgressLine.height,
            child: CustomPaint(
              painter: _LinePainter(
                reached: _reached,
                // The dot breathes while it waits on a step, so a slow
                // stretch still reads as working.
                breath: _still || _done >= PlanBuildStep.values.length
                    ? 0
                    : math.sin(2 * math.pi * _now / 1.2),
                heights: _shapes[widget.shape]!,
              ),
            ),
          ),
        ),
        if (widget.progress != null) ...<Widget>[
          const SizedBox(height: 14),
          // Said as it changes: this is the only news there is on the screen.
          Semantics(
            liveRegion: true,
            container: true,
            child: AnimatedSwitcher(
              duration: _still ? Duration.zero : AppMotion.base,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: <Widget>[...previous, ?current],
              ),
              child: Row(
                key: ValueKey<PlanBuildStep>(under),
                children: <Widget>[
                  Expanded(child: Text(planBuildStepName(under), style: label)),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    '${under.number} of ${PlanBuildStep.values.length}',
                    style: label,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Twelve heights each, as shares of the line's height. Shapes of a kind of
/// plan, not anybody's weeks.
const Map<PlanShape, List<double>> _shapes = <PlanShape, List<double>>{
  // Builds, eases off every fourth week, peaks, tapers.
  PlanShape.block: <double>[
    0.28, 0.32, 0.44, 0.56, 0.08, 0.64, 0.76, 0.88, 0.4, 1, 0.56, 0, //
  ],
  // Builds the same way and keeps what it reaches.
  PlanShape.horizon: <double>[
    0.1, 0.14, 0.26, 0.38, 0.2, 0.48, 0.6, 0.72, 0.5, 0.86, 0.94, 1, //
  ],
  // Level, with the ordinary give of one week against the next.
  PlanShape.rhythm: <double>[
    0.45, 0.55, 0.45, 0.6, 0.5, 0.55, 0.45, 0.6, 0.5, 0.55, 0.45, 0.55, //
  ],
};

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.reached,
    required this.breath,
    required this.heights,
  });

  /// How far along the line the dot is, 0 to 1.
  final double reached;

  /// -1 to 1, the dot's breath.
  final double breath;

  final List<double> heights;

  /// The line is set in a little from the words' edges, as the film has it.
  static const double _inset = 4;
  static const double _apart = 6.4;
  static const double _dot = 1.3;
  static const double _head = 4.25;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width - 2 * _inset;
    if (w <= 0) return;
    final List<Offset> pts = <Offset>[
      for (int i = 0; i < heights.length; i++)
        Offset(
          _inset + i * w / (heights.length - 1),
          size.height * (1 - heights[i]),
        ),
    ];
    double total = 0;
    for (int i = 0; i < pts.length - 1; i++) {
      total += (pts[i + 1] - pts[i]).distance;
    }
    final double at = reached.clamp(0.0, 1.0) * total;

    final Paint ink = Paint()..style = PaintingStyle.fill;
    double done = 0;
    double next = 0;
    Offset head = pts.first;
    bool headFound = false;
    for (int i = 0; i < pts.length - 1; i++) {
      final Offset a = pts[i];
      final Offset b = pts[i + 1];
      final double len = (b - a).distance;
      if (!headFound && at <= done + len) {
        head = Offset.lerp(a, b, len == 0 ? 0 : (at - done) / len)!;
        headFound = true;
      }
      while (next <= done + len) {
        final Offset p = Offset.lerp(a, b, len == 0 ? 0 : (next - done) / len)!;
        // A dot comes up as the head passes it, not all at once.
        final double laid = AppMotion.entrance.transform(
          ((at - next - 2.5) / 7).clamp(0.0, 1.0),
        );
        ink.color = (laid > 0 ? AppColors.textPrimary : AppColors.primary)
            .withValues(alpha: 0.2 + 0.72 * laid);
        canvas.drawCircle(p, _dot, ink);
        next += _apart;
      }
      done += len;
    }
    if (!headFound) head = pts.last;
    canvas.drawCircle(
      head,
      _head + 0.45 * breath,
      ink..color = AppColors.textPrimary,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.reached != reached || old.breath != breath || old.heights != heights;
}
