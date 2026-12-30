import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// What the coach's row says while it thinks, and how long each word stays.
///
/// Approved with the films on 30 December 2026 (`design/coach-wait`), where
/// what a word here may not do is written down: it may not say what the coach
/// is reading or checking (a lookup has its own true line, and keeps it), how
/// far along it is, or anything that sounds like trouble.
abstract final class CoachWaitingWords {
  static const List<String> words = <String>[
    'Lacing up…',
    'Warming up…',
    'Finding a rhythm…',
    'Settling into pace…',
    'Stretching it out…',
    'Picking up the pace…',
  ];

  /// What the row says where nothing may move, and what it is called aloud.
  static const String still = 'Thinking…';
  static const String spoken = 'The coach is thinking';

  /// Seconds a word stays: two of the mark's steps.
  static const double each = 2.4;

  /// Seconds for one step of the mark.
  static const double step = 1.2;
}

/// The coach composing a reply: Run's mark running on the spot, with what it
/// is doing beside it.
///
/// **Run's own wait.** Lift's coach waits with `CoachOrb`, a sphere that
/// breathes, and this used to as well. On a phone the orb's movement was too
/// slight to read as anything happening, so Run's is the mark the app opens
/// on: a step passes from the trailing chevron to the leading one, the mark
/// gives a little with it, and the same light carries on along the word.
///
/// While the coach only thinks, the word is one of [CoachWaitingWords.words],
/// taking turns. Each wait opens on the word after the one the last opened on,
/// so a runner with short waits does not read "Lacing up…" every time. While
/// it looks something up, the row says what, in its own plain words, and
/// those do not take turns.
///
/// **The mark is set like a capital letter**: on the word's baseline, to its
/// cap height, a fixed gap before it. Centred on the row instead it hung
/// below the baseline and read as out of line.
///
/// Under Reduce Motion the mark holds still and the word is "Thinking…". To a
/// screen reader it is "The coach is thinking" throughout: the words taking
/// turns are for the eye, and read aloud they would be chatter.
class CoachThinking extends StatefulWidget {
  const CoachThinking(this.lookingUp, {super.key, this.startAt});

  /// What it is looking up, or null while it only thinks.
  final String? lookingUp;

  /// Which word this wait opens on. Left out, it is the one after the word
  /// the last wait opened on.
  final int? startAt;

  static int _opened = 0;

  @override
  State<CoachThinking> createState() => _CoachThinkingState();
}

class _CoachThinkingState extends State<CoachThinking>
    with SingleTickerProviderStateMixin {
  static const double _total =
      CoachWaitingWords.each * 6; // once through the words
  static const double _size = 15;

  /// Inter's capitals, as a share of the type size.
  static const double _capOf = 0.727;

  /// Between the mark and the word.
  static const double _gap = 10;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_total * 1000).round()),
  );
  late final int _first = widget.startAt ?? CoachThinking._opened++;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    assert(CoachWaitingWords.words.length * CoachWaitingWords.each == _total);
    final bool still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextStyle style = AppType.text(
      _size,
      color: AppColors.textLabel,
      line: 22,
    );

    // The first line of the word, measured, so the mark can stand on it.
    final TextPainter line = TextPainter(
      text: TextSpan(text: 'T', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final double lineHeight = line.height;
    // Where the line is drawn, which is not quite where it measures: the
    // text engine sets a line's glyphs on the nearest whole point to its
    // baseline (SkParagraph's TextLine), and at 15 pt that is close to
    // half a point away. Measured on the plates before this was here.
    final double baseline =
        (line.computeDistanceToActualBaseline(TextBaseline.alphabetic) + 0.5)
            .floorToDouble();
    line.dispose();

    final double k = scaler.scale(_size) / _size;
    final double cap = _capOf * _size * k;
    final _Mark mark = _Mark.forInk(cap + 1.1 * k, give: 0.6 * k);
    final String? lookingUp = widget.lookingUp;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final double t = _controller.value * _total;
          final double p = (t / CoachWaitingWords.step) % 1;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: SizedBox(
                  width: mark.room,
                  height: lineHeight,
                  child: CustomPaint(
                    painter: _MarkPainter(
                      mark: mark,
                      centre: baseline - cap / 2,
                      phase: still ? null : p,
                    ),
                  ),
                ),
              ),
              SizedBox(width: _gap * k),
              Expanded(
                child: lookingUp != null
                    ? Text(lookingUp, style: style)
                    : Semantics(
                        label: CoachWaitingWords.spoken,
                        excludeSemantics: true,
                        child: still
                            ? Text(CoachWaitingWords.still, style: style)
                            : _word(t, p, style, scaler, k),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The word whose turn it is: it comes up, catches the light once a step,
  /// and goes.
  Widget _word(
    double t,
    double p,
    TextStyle style,
    TextScaler scaler,
    double k,
  ) {
    const List<String> words = CoachWaitingWords.words;
    const double each = CoachWaitingWords.each;
    final String word = words[(_first + (t / each).floor()) % words.length];
    final double u = t % each;
    final double shown =
        AppMotion.entrance.transform((u / 0.22).clamp(0.0, 1.0)) *
        (1 -
            Curves.easeInOut.transform(
              ((u - (each - 0.18)) / 0.18).clamp(0.0, 1.0),
            ));
    final double rise =
        (1 - AppMotion.entrance.transform((u / 0.3).clamp(0.0, 1.0))) * 4;

    // The light leaves the leading chevron at 0.45 of a step and takes 0.6 of
    // one to cross the word.
    final double q = ((p - 0.45) % 1) / 0.6;
    final double lit = q <= 1 ? math.sin(math.pi * q) : 0;
    final double band = 26 * k;

    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(0, rise),
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (Rect bounds) {
            final TextPainter measured = TextPainter(
              text: TextSpan(text: word, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final double width = math.min(measured.width, bounds.width);
            measured.dispose();
            final double x = -band + (width + 2 * band) * math.min(q, 1.0);
            return LinearGradient(
              colors: <Color>[
                AppColors.textLabel,
                Color.lerp(AppColors.textLabel, AppColors.textPrimary, lit)!,
                AppColors.textLabel,
              ],
            ).createShader(Rect.fromLTWH(x - band, 0, 2 * band, bounds.height));
          },
          child: Text(word, style: style),
        ),
      ),
    );
  }
}

/// Run's mark at one size: the two chevrons of the icon, in the icon's
/// proportions (`tool/build_app_icons.py`), as the launch draws them.
class _Mark {
  const _Mark._(this.m, this.give);

  /// The mark whose ink is [ink] tall, with [give] of room to sway each way.
  factory _Mark.forInk(double ink, {required double give}) =>
      _Mark._(ink / 0.48345, give);

  /// The canvas the icon's proportions are shares of.
  final double m;
  final double give;

  double get _w => 0.61 * m;
  double get stroke => 0.09 * m;
  double get half => 0.215 * _w;
  double get lean => 0.2 * _w;
  double get gap => 0.36 * _w;
  double get rise => 0.215 * _w;

  /// The ink's width, and the room it needs with its sway.
  double get width => gap + lean + stroke;
  double get room => width + 2 * give;
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({
    required this.mark,
    required this.centre,
    required this.phase,
  });

  final _Mark mark;

  /// The middle of the mark, down from the top of the row.
  final double centre;

  /// How far through its step the mark is, 0 to 1, or null to hold still.
  final double? phase;

  /// 1 at the middle of a window [width] wide around [at], 0 outside it.
  static double _bump(double p, double at, double width) {
    double d = (p - at).abs();
    if (d > 0.5) d = 1 - d;
    if (d > width / 2) return 0;
    final double c = math.cos(math.pi * d / width);
    return c * c;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double? p = phase;
    final double sway = p == null ? 0 : math.sin(2 * math.pi * p) * mark.give;
    final double cx = mark.give + mark.width / 2 + sway;
    final Paint pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mark.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (int i = 0; i < 2; i++) {
      final double x = cx - mark.gap / 2 - mark.lean / 2 + i * mark.gap;
      final double y = centre + mark.rise / 2 - i * mark.rise;
      // The step passes from the trailing chevron to the leading one. Held
      // still, the mark is as the icon has it: the leading one the brighter.
      final double lit = p == null
          ? (i == 0 ? 0.6 : 1)
          : 0.5 + 0.5 * _bump(p, 0.18 + i * 0.26, 0.6);
      canvas.drawPath(
        Path()
          ..moveTo(x, y - mark.half)
          ..lineTo(x + mark.lean, y)
          ..lineTo(x, y + mark.half),
        pen..color = AppColors.textPrimary.withValues(alpha: lit),
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.phase != phase || old.centre != centre || old.mark.m != mark.m;
}
