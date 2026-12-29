import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../tracking/domain/exercise.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/exercise_thumb.dart';
import '../../tracking/presentation/today_lines.dart';
import '../../tracking/presentation/today_words.dart';
import '../domain/movement_history.dart';
import '../domain/working_weights.dart';

/// One movement, over everything the log holds of it (R9): its heaviest, what
/// to load for each rep range, how the estimate has moved, the sessions it
/// came from, and how it is done.
///
/// **No one-rep max on show** (#3). It led with *Est. 1RM*, a number nobody
/// loads, next to the heaviest weight they did — so it read as a best they had
/// set. The estimate now turns into working weights instead, and stays only as
/// the line over time, where it is labelled for what it is.
///
/// **In Lift's look** (decision 0012): the heaviest weight leads in the black
/// cut, and everything under it is rows between hairlines, the line over time
/// among them.
///
/// Reached by tapping a movement's name wherever one is shown — a session, its
/// summary, a past session from the history, and Profile's most trained. It
/// replaced Profile's list of bests, which showed five numbers and nothing
/// behind them: the question a best raises is "since when?", and the answer
/// needs a line, not a row.
class ExerciseStatsScreen extends StatelessWidget {
  const ExerciseStatsScreen({
    super.key,
    required this.name,
    required this.log,
    this.catalogue,
    this.massUnit = MassUnit.kilograms,
    this.onOpenSession,
    this.now,
  });

  final String name;

  /// The log to read it from. In-progress sessions are ignored.
  final List<Session> log;

  /// Its catalogue entry, for the illustrations and what it trains. Null for
  /// a movement the lifter typed, which has neither and loses nothing else.
  final Exercise? catalogue;

  final MassUnit massUnit;

  /// Opens a session from the list. Null leaves the rows as text.
  final ValueChanged<Session>? onOpenSession;

  /// Injected so a date's year, shown only when it is not this one, is
  /// testable.
  final DateTime? now;

  /// Pushes the screen over [context].
  static Future<void> open(
    BuildContext context, {
    required String name,
    required List<Session> log,
    Exercise? catalogue,
    MassUnit massUnit = MassUnit.kilograms,
    ValueChanged<Session>? onOpenSession,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ExerciseStatsScreen(
        name: name,
        log: log,
        catalogue: catalogue,
        massUnit: massUnit,
        onOpenSession: onOpenSession,
      ),
    ),
  );

  /// How many sessions the list shows. The line carries the rest.
  static const int _recent = 8;

  @override
  Widget build(BuildContext context) {
    final history = MovementHistory.of(log, name);
    final exercise = catalogue;
    final today = now ?? DateTime.now();
    final logged = history.sessions.isNotEmpty;
    final weights = WorkingWeights.of(
      log,
      name,
      now: today,
      unit: massUnit,
      kit: exercise?.category,
    );

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        // The page runs on to the foot of the phone and clears it at its end.
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Which lift this is, so nearly all of any name is kept.
            PageHead(name, titleLines: 4),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.xs,
                  AppSpacing.screen,
                  MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                ),
                children: <Widget>[
                  Text(
                    aboutLift(exercise),
                    style: LiftType.text(15, color: AppColors.textQuiet),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _Lead(history: history, massUnit: massUnit),
                  if (logged) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    _Tiles(history: history, today: today),
                    // Hidden, not emptied, when nothing in the last six weeks
                    // qualifies: an old best is not what somebody can load
                    // today.
                    if (weights != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxl),
                      _WorkingWeights(
                        weights: weights,
                        massUnit: massUnit,
                        today: today,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                    _OverTime(
                      points: history.estimates,
                      massUnit: massUnit,
                      today: today,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    LiftRows(
                      label: 'Recent sessions',
                      rows: <Widget>[
                        for (final s in history.sessions.take(_recent))
                          _sessionRow(s, today),
                      ],
                    ),
                  ],
                  if (exercise != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxl),
                    const CapLabel('How it is done'),
                    const SizedBox(height: AppSpacing.md),
                    _Drawings(exercise),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// No estimate at the end of the row (#3): unlabelled, it read as a weight
  /// lifted that day. The sets are the record; the line above is where the
  /// estimate is drawn, and says what it is.
  Widget _sessionRow(MovementSession entry, DateTime today) {
    final open = onOpenSession;
    return LiftRow(
      name: '${_date(entry.on, today)}, ${entry.session.name}',
      under: _setsWritten(entry.sets, massUnit),
      onTap: open == null ? null : () => open(entry.session),
    );
  }
}

/// The figure the screen leads with: the heaviest weight lifted for a working
/// set. A lift with no weight on it leads with its most reps, or its longest
/// time, because it has a best too.
class _Lead extends StatelessWidget {
  const _Lead({required this.history, required this.massUnit});

  final MovementHistory history;
  final MassUnit massUnit;

  static const double _size = 80;

  @override
  Widget build(BuildContext context) {
    final sets = <SessionSet>[for (final s in history.sessions) ...s.sets];
    final heaviest = history.heaviest;
    final reps = sets.fold(0, (most, s) => math.max(most, s.reps));
    final seconds = sets.fold(0, (most, s) => math.max(most, s.durationS ?? 0));

    final (HeroFigure? figure, String line) = switch (heaviest) {
      _ when sets.isEmpty => (
        const HeroFigure(
          'NOTHING YET',
          size: _size,
          semanticsLabel: 'Nothing logged on this yet',
        ),
        'Its history starts with the first working set you log.',
      ),
      final SessionSet top => (
        HeroFigure(
          weightShown(top.weightKg, massUnit),
          size: _size,
          unit: massUnit.suffix.toUpperCase(),
          semanticsLabel: Mass.kilograms(top.weightKg).label(massUnit),
        ),
        top.reps > 0
            ? 'Your heaviest, for ${countOf(top.reps, 'rep')}.'
            : 'Your heaviest.',
      ),
      null when reps > 0 => (
        HeroFigure('$reps', size: _size, unit: reps == 1 ? 'REP' : 'REPS'),
        'Your most in one set.',
      ),
      null when seconds > 0 => (
        HeroFigure('$seconds', size: _size, unit: 'SECONDS'),
        'Your longest set.',
      ),
      null => (null, 'No weight or reps logged on this yet.'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (figure != null) ...<Widget>[
          figure,
          const SizedBox(height: AppSpacing.sm),
        ],
        Text(
          line,
          style: LiftType.text(
            15,
            weight: LiftType.semi,
            color: AppColors.textSoft,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

/// How often it has been done, and when it last was.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.history, required this.today});

  final MovementHistory history;
  final DateTime today;

  @override
  // One height, though a long date is drawn smaller to fit.
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: FigureTile(
            label: 'Sessions',
            figure: '${history.sessions.length}',
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: FigureTile(
            label: 'Last done',
            figure: _date(history.sessions.first.on, today),
          ),
        ),
      ],
    ),
  );
}

/// What to load for each rep range, and the set it was worked out from.
class _WorkingWeights extends StatelessWidget {
  const _WorkingWeights({
    required this.weights,
    required this.massUnit,
    required this.today,
  });

  final WorkingWeights weights;
  final MassUnit massUnit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final from = weights.from;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LiftRows(
          label: 'Working weights',
          rows: <Widget>[
            for (final band in weights.bands)
              LiftRow(
                name: '${band.range.min} to ${band.range.max} reps',
                end: _load(band),
                // Epley is least sure here, and the row says so rather than
                // only a footnote.
                under: band.range.isRough ? 'The roughest guess' : null,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Note(
          // The set behind the numbers, so they can be traced to a session
          // the lifter remembers.
          'A guide, not a target. Worked out from '
          '${from.weight.label(massUnit)} for ${from.reps} on '
          '${_date(from.on, today)}, your best set of the last six weeks, '
          'with a rep left in the tank.',
        ),
      ],
    );
  }

  /// `70 to 77.5 kg`, or `10 kg` when both ends round to one weight.
  String _load(WeightBand band) {
    final high = band.high.label(massUnit);
    return band.isSingle
        ? high
        : '${weightOf(band.low.displayValue(massUnit))} to $high';
  }
}

/// The estimate over time, or what has to happen before there is a line.
class _OverTime extends StatelessWidget {
  const _OverTime({
    required this.points,
    required this.massUnit,
    required this.today,
  });

  final List<({DateTime on, Mass estimate})> points;
  final MassUnit massUnit;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const CapLabel('Estimated 1RM over time'),
      const SizedBox(height: AppSpacing.md),
      if (points.length < 2)
        Text(
          points.isEmpty
              ? 'A line appears once a session has a working set of 12 reps or '
                    'fewer with weight on it.'
              : 'One session so far. The line starts with the next.',
          style: LiftType.text(16, color: AppColors.textBody, height: 1.4),
        )
      else
        _EstimateChart(points: points, massUnit: massUnit, today: today),
      const SizedBox(height: AppSpacing.md),
      const _Note(
        // Said where the number is. It is the reason a lift somebody is proud
        // of may not count.
        "Estimated with Epley from each session's best working set, not a "
        'tested max. Nothing over 12 reps counts, because past that the '
        'formula is guessing.',
      ),
    ],
  );
}

/// How a figure was arrived at, said quietly under it.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
  );
}

/// The start and the end of the lift, side by side.
class _Drawings extends StatelessWidget {
  const _Drawings(this.exercise);

  final Exercise exercise;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = (box.maxWidth - AppSpacing.sm) / 2;
      return Row(
        children: <Widget>[
          ExerciseThumb(asset: exercise.startImage, size: size),
          const SizedBox(width: AppSpacing.sm),
          ExerciseThumb(asset: exercise.endImage, size: size),
        ],
      );
    },
  );
}

/// The estimate, session by session: a line, not a library.
///
/// Drawn by hand: one series against time is all it says, and a chart
/// dependency for that would be the heaviest thing on the screen.
class _EstimateChart extends StatelessWidget {
  const _EstimateChart({
    required this.points,
    required this.massUnit,
    required this.today,
  });

  final List<({DateTime on, Mass estimate})> points;
  final MassUnit massUnit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final values = <double>[for (final p in points) p.estimate.kilograms];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final first = points.first;
    final last = points.last;

    String kg(double v) => Mass.kilograms(v).label(massUnit);
    final style = LiftType.text(14, color: AppColors.textLabel);
    // The two ends of a line, or one over the other at large text.
    Widget ends(String start, String end) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      children: <Widget>[
        Text(start, style: style),
        Text(end, style: style),
      ],
    );

    return Semantics(
      // What the line says, for anybody who cannot see it, as a stop of its
      // own rather than run into the heading.
      container: true,
      label:
          'Estimated one-rep max, ${first.estimate.label(massUnit)} on '
          '${_date(first.on, today)} to ${last.estimate.label(massUnit)} on '
          '${_date(last.on, today)}, over ${points.length} sessions.',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (low == high)
            Text(kg(high), style: style)
          else
            ends('High ${kg(high)}', 'Low ${kg(low)}'),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 140,
            child: CustomPaint(
              painter: _LinePainter(values: values, low: low, high: high),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isLargeText(context))
            Text(
              'From ${_date(first.on, today)} to ${_date(last.on, today)}',
              style: style,
            )
          else
            ends(_date(first.on, today), _date(last.on, today)),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.values, required this.low, required this.high});

  final List<double> values;
  final double low;
  final double high;

  /// The largest point, which the line is drawn inside of so no point is cut
  /// or crosses a rule.
  static const double _dot = 5;

  /// Past this many the points run into each other, and the line says it.
  static const int _mostDots = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTRB(
      _dot,
      _dot * 2,
      size.width - _dot,
      size.height - _dot * 2,
    );
    // A flat line sits in the middle rather than on the floor, where it would
    // read as a drop to nothing.
    final span = high - low;
    double y(double v) =>
        span == 0 ? box.center.dy : box.bottom - (v - low) / span * box.height;
    double x(int i) => values.length == 1
        ? box.center.dx
        : box.left + i / (values.length - 1) * box.width;

    final rule = Paint()
      ..color = AppColors.hairline
      ..strokeWidth = 1;
    canvas
      ..drawLine(const Offset(0, 0.5), Offset(size.width, 0.5), rule)
      ..drawLine(
        Offset(0, size.height - 0.5),
        Offset(size.width, size.height - 0.5),
        rule,
      );

    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.textPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final dot = Paint()..color = AppColors.textPrimary;
    for (var i = 0; i < values.length; i++) {
      final newest = i == values.length - 1;
      if (!newest && values.length > _mostDots) continue;
      canvas.drawCircle(Offset(x(i), y(values[i])), newest ? _dot : 3, dot);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.low != low || old.high != high || old.values != values;
}

/// `100 kg for 5, 5, 5`, `100 kg for 5, 105 kg for 3`, `9, 8, 7 reps`.
///
/// The weight is said once and then only when it changes, as a lifting log is
/// written. An unloaded set is its reps, since `0 kg for 9` reads as a bug
/// rather than as a pull-up.
String _setsWritten(List<SessionSet> sets, MassUnit unit) {
  final parts = <String>[];
  for (var i = 0; i < sets.length;) {
    final kg = sets[i].weightKg;
    final run = sets.skip(i).takeWhile((s) => s.weightKg == kg).toList();
    i += run.length;
    final done = <String>[
      for (final s in run) setWritten(s).isEmpty ? '0' : setWritten(s),
    ].join(', ');
    // Timed sets say their own unit.
    final counted = run.last.reps > 0 || (run.last.durationS ?? 0) <= 0;
    parts.add(
      kg > 0
          ? '${Mass.kilograms(kg).label(unit)} for $done'
          : !counted
          ? done
          : '$done ${run.length == 1 && run.single.reps == 1 ? 'rep' : 'reps'}',
    );
  }
  return parts.join(', ');
}

String _date(DateTime d, DateTime now) {
  const months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return d.year == now.year
      ? '${d.day} ${months[d.month - 1]}'
      : '${d.day} ${months[d.month - 1]} ${d.year}';
}
