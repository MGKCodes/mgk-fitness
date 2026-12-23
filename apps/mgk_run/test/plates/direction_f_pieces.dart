/// Direction F again, drawn from the shared pieces in `packages/mgk_ui`.
///
/// `direction_f.dart` is the look Matthew approved, drawn from widgets private
/// to that file. This draws the same five screens at the same sizes from the
/// package, so the pieces can be held against the picture they came from:
/// each `fp-*.png` belongs beside its `f-*.png`. What is still private here is
/// what belongs to Run: the week strip, the volume line, the route and the
/// track a rep's pace sits on.
///
/// Like every plate, nothing here asserts and nothing in `lib/` reads it.
///
/// Regenerate with:
///
///     flutter test test/plates/direction_f.dart
///     flutter test test/plates/direction_f_pieces.dart
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

void main() {
  testWidgets('F1 Today', (WidgetTester tester) async {
    await plate(tester, 'fp-1-today', const _Today());
  });

  testWidgets('F2 Plan', (WidgetTester tester) async {
    await plate(tester, 'fp-2-plan', const _Plan());
  });

  testWidgets('F3 Running', (WidgetTester tester) async {
    await plate(tester, 'fp-3-running', const _Running());
  });

  testWidgets('F3 Running, the narrowest phone', (WidgetTester tester) async {
    await plate(
      tester,
      'fp-3-running-small',
      const _Running(),
      size: kSmallPhone,
    );
  });

  testWidgets('F3 Running, the widest phone', (WidgetTester tester) async {
    await plate(tester, 'fp-3-running-max', const _Running(), size: kMaxPhone);
  });

  testWidgets('F4 Finished', (WidgetTester tester) async {
    await plate(tester, 'fp-4-finished', const _Finished());
  });

  testWidgets('F5 Coach', (WidgetTester tester) async {
    await plate(tester, 'fp-5-coach', const _Coach());
  });
}

// ---------------------------------------------------------------- the day

const AssetImage _summaryPhoto = AssetImage(
  'assets/images/backgrounds/summary.jpg',
);
const AssetImage _onboardingPhoto = AssetImage(
  'assets/images/backgrounds/onboarding.jpg',
);
const AssetImage _finishedPhoto = AssetImage(
  'assets/images/backgrounds/finished.jpg',
);

enum _DayState { rest, done, today, next }

/// Day, date, session, kilometres planned, kilometres ran, state.
const List<(String, int, String, String, String, _DayState)> _week =
    <(String, int, String, String, String, _DayState)>[
      ('Mon', 11, 'Rest', '', '', _DayState.rest),
      ('Tue', 12, 'Easy', '6', '6.1', _DayState.done),
      ('Wed', 13, 'Rest', '', '', _DayState.rest),
      ('Thu', 14, 'Threshold', '8', '', _DayState.today),
      ('Fri', 15, 'Rest', '', '', _DayState.rest),
      ('Sat', 16, 'Easy', '5', '', _DayState.next),
      ('Sun', 17, 'Long', '16', '', _DayState.next),
    ];

/// Step, how it is run, how far.
const List<(String, String, String)> _steps = <(String, String, String)>[
  ('Warm up', 'easy', '2 km'),
  ('4 \u00D7 1 km', '4:45 to 4:55', '4 km'),
  ('Jog between', '90 seconds', '1 km'),
  ('Cool down', 'easy', '1 km'),
];

/// Rep, its pace, and the seconds past 4:00 that place it on the track.
const List<(String, String, int)> _reps = <(String, String, int)>[
  ('1', '4:51', 51),
  ('2', '4:49', 49),
  ('3', '4:52', 52),
  ('4', '4:47', 47),
];

/// Kilometres a week across the twelve weeks of the plan.
const List<int> _volume = <int>[24, 27, 30, 24, 32, 35, 38, 30, 41, 43, 30, 14];

const String _question =
    "My calf's a bit tight. Should I still do Sunday's 16?";
const String _answer =
    'Make it 12. Your calf gets an easier day and you still get the long '
    "run. If it's pain rather than tightness, skip it and get it looked at.";

// ---------------------------------------------------------------- pieces

const FontWeight _light = FontWeight.w300;
const FontWeight _medium = FontWeight.w500;
const FontWeight _semi = FontWeight.w600;

/// Text in the package's own styles.
Widget _t(
  String text,
  double size,
  FontWeight weight,
  Color color, {
  double? line,
  bool tabular = false,
}) {
  return Text(
    text,
    style: AppType.text(
      size,
      weight: weight,
      color: color,
      line: line,
      tabular: tabular,
    ),
  );
}

void _nothing() {}

const List<NavPillDestination> _destinations = <NavPillDestination>[
  NavPillDestination(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_outlined,
    label: 'Today',
  ),
  NavPillDestination(
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month_outlined,
    label: 'Plan',
  ),
  NavPillDestination(
    icon: Icons.forum_outlined,
    selectedIcon: Icons.forum_outlined,
    label: 'Coach',
  ),
  NavPillDestination(
    icon: Icons.person_outline,
    selectedIcon: Icons.person_outline,
    label: 'You',
  ),
];

Widget _tabs(int on) => Positioned(
  left: 0,
  right: 0,
  bottom: 0,
  child: IconTabBar(
    selectedIndex: on,
    onSelected: (_) {},
    destinations: _destinations,
  ),
);

// ---------------------------------------------------------------- F1 Today

class _Today extends StatelessWidget {
  const _Today();

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;

    return Material(
      child: PhotoGround(
        image: _summaryPhoto,
        ground: AppColors.groundPhoto,
        // The photograph at the screen's width, less the 246 in 390 of sky
        // that the sketch lifts off the top.
        height: width * (1344 / 768 - 246 / 390),
        alignment: Alignment.bottomCenter,
        scrim: const <ScrimStop>[
          (0, 0.6),
          (0.18, 0.48),
          (0.28, 0.08),
          (0.52, 0.12),
          (0.74, 0.86),
          (1, 1),
        ],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              top: 58,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _t('Thursday 14 January', 15, _semi, AppColors.textPrimary),
                  _t('45 days to go', 15, _medium, AppColors.textSoft),
                ],
              ),
            ),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: IconTabBar.heightOf(context) + 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _t('Threshold, 8 km', 17, _semi, AppColors.textPrimary),
                  const ThinNumeral('4 \u00D7 1 km'),
                  const SizedBox(height: 10),
                  _stepsTable(),
                  const SizedBox(height: 18),
                  const PillButton(label: 'Start', onPressed: _nothing),
                  const SizedBox(height: AppSpacing.md),
                  const CoachBar(
                    line: 'You kept Tuesday easy, so this is on.',
                    onTap: _nothing,
                  ),
                  const SizedBox(height: 18),
                  const _WeekStrip(),
                ],
              ),
            ),
            _tabs(0),
          ],
        ),
      ),
    );
  }

  Widget _stepsTable() {
    return RuledTable(
      rows: <RuledRow>[
        for (int i = 0; i < _steps.length; i++)
          RuledRow(
            height: 36,
            cells: <RuledCell>[
              RuledCell.label(
                128,
                _t(
                  _steps[i].$1,
                  16,
                  i == 1 ? _semi : FontWeight.w400,
                  AppColors.textPrimary,
                ),
              ),
              RuledCell(
                _t(
                  _steps[i].$2,
                  15,
                  FontWeight.w400,
                  i == 1 ? AppColors.textPrimary : AppColors.textQuiet,
                  tabular: true,
                ),
              ),
              RuledCell.fit(
                _t(
                  _steps[i].$3,
                  17,
                  _light,
                  AppColors.textPrimary,
                  tabular: true,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The week in one line: a letter, a mark and a distance for each day.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final (String, int, String, String, String, _DayState) day
            in _week)
          Expanded(child: _day(day)),
      ],
    );
  }

  Widget _day((String, int, String, String, String, _DayState) day) {
    final _DayState state = day.$6;
    final bool lit = state == _DayState.today || state == _DayState.done;
    final Color color = lit ? AppColors.textPrimary : AppColors.textLabel;
    final String distance = day.$5.isNotEmpty ? day.$5 : day.$4;

    final Widget mark = switch (state) {
      _DayState.done => Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: AppColors.textPrimary,
          shape: BoxShape.circle,
        ),
      ),
      _DayState.today => Container(
        width: 22,
        height: 3,
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      _DayState.next => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.textLabel, width: 1.5),
        ),
      ),
      _DayState.rest => Container(
        width: 8,
        height: 1.5,
        color: AppColors.textTertiary,
      ),
    };

    return Column(
      children: <Widget>[
        _t(
          day.$1.substring(0, 1),
          13,
          state == _DayState.today ? FontWeight.w700 : FontWeight.w500,
          color,
        ),
        const SizedBox(height: 6),
        SizedBox(height: 10, child: Center(child: mark)),
        const SizedBox(height: 6),
        _t(
          distance.isEmpty ? ' ' : distance,
          13,
          FontWeight.w600,
          color,
          tabular: true,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- F2 Plan

class _Plan extends StatelessWidget {
  const _Plan();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: PhotoGround(
        image: _onboardingPhoto,
        height: 400,
        opacity: 0.62,
        scrim: const <ScrimStop>[(0, 0.62), (0.45, 0.5), (1, 1)],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              top: 62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('Half marathon', style: AppType.title),
                  const SizedBox(height: 2),
                  _t(
                    'Sunday 28 February. Week 6 of 12.',
                    16,
                    FontWeight.w400,
                    AppColors.textSoft,
                  ),
                  const SizedBox(height: 18),
                  const SizedBox(
                    height: 84,
                    width: double.infinity,
                    child: CustomPaint(painter: _ArcPainter()),
                  ),
                ],
              ),
            ),
            Positioned(left: 0, right: 0, top: 250, child: _weekTable()),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: IconTabBar.heightOf(context) + 14,
              child: const CoachBar(
                line: 'Sunday is your longest run so far.',
                onTap: _nothing,
              ),
            ),
            _tabs(1),
          ],
        ),
      ),
    );
  }

  Widget _weekTable() {
    return RuledTable(
      inset: AppSpacing.screen,
      header: RuledHeader(
        cells: <RuledCell>[
          RuledCell(_t('11 to 17 January', 13, _medium, AppColors.textBody)),
          RuledCell.end(44, _t('Plan', 13, _medium, AppColors.textBody)),
          RuledCell.end(52, _t('Ran', 13, _medium, AppColors.textBody)),
        ],
      ),
      rows: <RuledRow>[
        for (final (String, int, String, String, String, _DayState) day
            in _week)
          _day(day),
        RuledRow(
          height: 44,
          cells: <RuledCell>[
            RuledCell(_t('Total', 16, _semi, AppColors.textPrimary)),
            RuledCell.end(
              44,
              _t('35', 16, _light, AppColors.textPrimary, tabular: true),
            ),
            RuledCell.end(
              52,
              _t('6.1', 16, _semi, AppColors.textPrimary, tabular: true),
            ),
          ],
        ),
      ],
    );
  }

  RuledRow _day((String, int, String, String, String, _DayState) day) {
    final _DayState state = day.$6;
    final bool today = state == _DayState.today;
    final bool ran = state == _DayState.done;
    final bool rest = state == _DayState.rest;

    return RuledRow(
      height: today
          ? 62
          : rest
          ? 40
          : 48,
      highlighted: today,
      cells: <RuledCell>[
        RuledCell.label(
          66,
          _t(
            '${day.$1} ${day.$2}',
            15,
            today ? _semi : _medium,
            today ? AppColors.textPrimary : AppColors.textLabel,
            tabular: true,
          ),
        ),
        RuledCell(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _t(
                day.$3,
                17,
                today || ran ? _semi : _medium,
                rest ? AppColors.textLabel : AppColors.textPrimary,
              ),
              if (today) ...<Widget>[
                const SizedBox(height: 1),
                _t(
                  '4 \u00D7 1 km at 4:45 to 4:55',
                  14,
                  FontWeight.w400,
                  AppColors.textBody,
                ),
              ],
            ],
          ),
        ),
        RuledCell.end(
          44,
          _t(
            day.$4,
            16,
            _light,
            ran ? AppColors.textLabel : AppColors.textPrimary,
            tabular: true,
          ),
        ),
        RuledCell.end(
          52,
          _t(day.$5, 16, _semi, AppColors.textPrimary, tabular: true),
        ),
      ],
    );
  }
}

/// Weekly distance across the plan: a solid line to this week, dots after it.
class _ArcPainter extends CustomPainter {
  const _ArcPainter();

  /// This week, counted from nought.
  static const int _now = 5;

  @override
  void paint(Canvas canvas, Size size) {
    // The sketch leaves 6 at each side for the dot, by drawing into a wider
    // box and scaling the whole thing down to fit.
    final double scale = size.width / (size.width + 12);
    canvas.translate(6 * scale, (size.height - size.height * scale) / 2);
    canvas.scale(scale);

    Offset at(int week) => Offset(
      week * size.width / (_volume.length - 1),
      size.height - 6 - (_volume[week] - 10) / 35 * (size.height - 14),
    );

    final Path ahead = Path()..moveTo(at(_now).dx, at(_now).dy);
    for (int i = _now + 1; i < _volume.length; i++) {
      ahead.lineTo(at(i).dx, at(i).dy);
    }
    final Paint dots = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = AppColors.textQuiet;
    for (final ui.PathMetric metric in ahead.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 2), dots);
      }
    }

    final Path behind = Path()..moveTo(at(0).dx, at(0).dy);
    for (int i = 1; i <= _now; i++) {
      behind.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      behind,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.textPrimary,
    );
    canvas.drawCircle(at(_now), 6, Paint()..color = AppColors.textPrimary);
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => false;
}

// ---------------------------------------------------------------- F3 Running

class _Running extends StatelessWidget {
  const _Running();

  static const List<(String, String)> _rows = <(String, String)>[
    ('Left in this rep', '380 m'),
    ('Then', '90 s jog'),
    ('Heart rate', '168'),
  ];

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return Material(
      color: AppColors.groundLive,
      child: Padding(
        padding: EdgeInsets.only(
          top: math.max(safe.top + 3, 24),
          bottom: math.max(safe.bottom + 6, 20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Column(
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      _t('Rep 3 of 4', 16, _semi, AppColors.textPrimary),
                      _t(
                        '27:45',
                        16,
                        _medium,
                        AppColors.textBody,
                        tabular: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const SegmentProgress(total: 4, completed: 2, current: 0.62),
                ],
              ),
            ),
            const Expanded(child: _Map()),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _t('Pace', 16, _medium, AppColors.textLabel),
                  const ThinNumeral('4:52', scale: NumeralScale.live),
                  _t(
                    'On pace. Hold 4:45 to 4:55.',
                    17,
                    _medium,
                    AppColors.textPrimary,
                    line: 24,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  RuledTable(
                    rows: <RuledRow>[
                      for (final (String, String) row in _rows)
                        RuledRow(
                          cells: <RuledCell>[
                            RuledCell(
                              _t(row.$1, 16, _medium, AppColors.textLabel),
                            ),
                            RuledCell.fit(
                              _t(
                                row.$2,
                                22,
                                _light,
                                AppColors.textPrimary,
                                tabular: true,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const Row(
                    children: <Widget>[
                      Expanded(
                        child: PillButton(
                          label: 'Pause',
                          size: PillButtonSize.live,
                          onPressed: _nothing,
                        ),
                      ),
                      SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: PillButton(
                          label: 'Skip rep',
                          size: PillButtonSize.live,
                          kind: PillButtonKind.quiet,
                          onPressed: _nothing,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The route so far over faint streets, fading into the ground above and
/// below. On a phone too short to show a map it is left out, and the room
/// stays empty: the figures are what the screen is for.
class _Map extends StatelessWidget {
  const _Map();

  /// Under this the route is a scribble, not a map.
  static const double _least = 150;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < _least) return const SizedBox.shrink();
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // The streets fill the band, so they fade out and are never cut
            // off; the route keeps clear of the bar above and the word below.
            const CustomPaint(
              painter: _RoutePainter(
                stroke: 4,
                streets: true,
                keepClear: EdgeInsets.only(top: 12, bottom: 24),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: PhotoGround.gradient(
                  AppColors.groundLive,
                  const <ScrimStop>[(0, 1), (0.24, 0), (0.69, 0), (1, 1)],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The route: a closed curve, decorative, the same one on Running and
/// Finished. Drawn in the sketch's own 390 by 290 box and fitted whole into
/// whatever room it is given.
class _RoutePainter extends CustomPainter {
  const _RoutePainter({
    required this.stroke,
    this.streets = false,
    this.keepClear = EdgeInsets.zero,
  });

  final double stroke;
  final bool streets;

  /// Room the route stays out of. The streets still run through it.
  final EdgeInsets keepClear;

  static const Size _box = Size(390, 290);

  /// From, to, width.
  static const List<(Offset, Offset, double)> _streetLines =
      <(Offset, Offset, double)>[
        (Offset(-10, 60), Offset(400, 20), 5),
        (Offset(-10, 150), Offset(400, 110), 3),
        (Offset(-10, 236), Offset(400, 206), 6),
        (Offset(-10, 290), Offset(400, 270), 3),
        (Offset(40, -10), Offset(70, 300), 3),
        (Offset(130, -10), Offset(150, 300), 5),
        (Offset(218, -10), Offset(232, 300), 3),
        (Offset(300, -10), Offset(322, 300), 5),
        (Offset(365, -10), Offset(380, 300), 3),
      ];

  static Path _route() => Path()
    ..moveTo(64, 214)
    ..cubicTo(40, 170, 52, 112, 104, 92)
    ..cubicTo(150, 74, 168, 40, 224, 46)
    ..cubicTo(286, 52, 330, 92, 322, 142)
    ..cubicTo(316, 184, 268, 186, 250, 216)
    ..cubicTo(230, 250, 180, 262, 138, 250)
    ..cubicTo(104, 242, 80, 240, 64, 214);

  @override
  void paint(Canvas canvas, Size size) {
    final Rect room = keepClear.deflateRect(Offset.zero & size);
    final double scale = math.min(
      room.width / _box.width,
      room.height / _box.height,
    );
    canvas.clipRect(Offset.zero & size);
    canvas.translate(
      room.left + (room.width - _box.width * scale) / 2,
      room.top + (room.height - _box.height * scale) / 2,
    );
    canvas.scale(scale);

    if (streets) {
      for (final (Offset, Offset, double) line in _streetLines) {
        // Run on past both ends, so a street leaves by the edge of the
        // screen. In the sketch they stopped short of it.
        final Offset run = line.$2 - line.$1;
        canvas.drawLine(
          line.$1 - run,
          line.$2 + run,
          Paint()
            ..color = AppColors.surface
            ..strokeWidth = line.$3,
        );
      }
    }
    canvas.drawPath(
      _route(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.textPrimary,
    );
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) =>
      oldDelegate.stroke != stroke ||
      oldDelegate.streets != streets ||
      oldDelegate.keepClear != keepClear;
}

// ---------------------------------------------------------------- F4 Finished

class _Finished extends StatelessWidget {
  const _Finished();

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return Material(
      child: PhotoGround(
        image: _finishedPhoto,
        height: 290,
        alignment: Alignment.center,
        scrim: const <ScrimStop>[(0, 0.25), (0.55, 0), (1, 1)],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: (screen.width - 228) / 2,
              top: 54,
              width: 228,
              height: 170,
              child: const CustomPaint(painter: _RoutePainter(stroke: 5)),
            ),
            Positioned(
              left: 12,
              top: math.max(44, safe.top - 11),
              width: 44,
              height: 44,
              child: const Center(
                child: Icon(
                  Icons.close,
                  size: 22,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: screenFoot(context, least: 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const ThinNumeral(
                    '8.02',
                    scale: NumeralScale.result,
                    unit: 'km',
                  ),
                  Row(
                    children: <Widget>[
                      for (final (int, String) figure in const <String>[
                        '42:49',
                        '5:20 /km',
                        '162 bpm',
                        '612 kcal',
                      ].indexed) ...<Widget>[
                        if (figure.$1 > 0) const SizedBox(width: 18),
                        _t(
                          figure.$2,
                          16,
                          _medium,
                          AppColors.textBody,
                          tabular: true,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      const CoachBadge(),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          'Your last rep was the quickest.',
                          style: AppType.finding,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'All four landed inside 4:45 to 4:55, five seconds apart. '
                    'Next Thursday can go to five.',
                    style: AppType.body,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _repsTable(),
                  const SizedBox(height: AppSpacing.md),
                  _t('How did it feel?', 16, _semi, AppColors.textPrimary),
                  const SizedBox(height: 10),
                  ChoicePills(
                    labels: const <String>['Easy', 'Fine', 'Hard', 'All out'],
                    selectedIndex: 2,
                    onSelected: (_) {},
                  ),
                  const SizedBox(height: 18),
                  const PillButton(label: 'Done', onPressed: _nothing),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _repsTable() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        RuledTable(
          rows: <RuledRow>[
            for (final (String, String, int) rep in _reps)
              RuledRow(
                height: 36,
                cells: <RuledCell>[
                  RuledCell.label(
                    60,
                    _t('Rep ${rep.$1}', 15, _medium, AppColors.textLabel),
                  ),
                  RuledCell.drawing(
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.xl),
                      child: _RepTrack(seconds: rep.$3),
                    ),
                  ),
                  RuledCell.fit(
                    _t(
                      rep.$2,
                      16,
                      rep == _reps.last ? _semi : FontWeight.w400,
                      AppColors.textPrimary,
                      tabular: true,
                    ),
                  ),
                ],
              ),
          ],
        ),
        SizedBox(
          height: 24,
          child: Row(
            children: <Widget>[
              const SizedBox(width: 60),
              _t('4:45', 13, _medium, AppColors.textLabel, tabular: true),
              const Spacer(),
              _t('4:55', 13, _medium, AppColors.textLabel, tabular: true),
              const SizedBox(width: 56),
            ],
          ),
        ),
      ],
    );
  }
}

/// A track with a tick at each end and one dot for where the rep landed.
class _RepTrack extends StatelessWidget {
  const _RepTrack({required this.seconds});

  /// Seconds past 4:00. 45 is the left tick and 55 the right.
  final int seconds;

  @override
  Widget build(BuildContext context) {
    const BorderSide tick = BorderSide(color: AppColors.textLabel);
    return Container(
      height: 14,
      decoration: const BoxDecoration(
        border: Border(left: tick, right: tick),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          return Stack(
            children: <Widget>[
              Positioned(
                // The sketch's own sum: a tenth of the track a second, less
                // 3 hundredths so the dot sits about on its second.
                left: box.maxWidth * ((seconds - 45) * 10 - 3) / 100,
                top: 2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: AppColors.textPrimary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- F5 Coach

class _Coach extends StatefulWidget {
  const _Coach();

  @override
  State<_Coach> createState() => _CoachState();
}

class _CoachState extends State<_Coach> {
  final TextEditingController _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    // The sketch lays the photograph 1688 tall on a 390 wide screen, with 330
    // off the top and 392.3 off the left. As a crop, that is a zoom and the
    // share of the overhang that falls on each side.
    final double scale = screen.width / 390;
    final double photoHeight = 1688 * scale;
    final double photoWidth = photoHeight * 768 / 1344;
    final double left = 300 * scale + (photoWidth - 780 * scale) / 2;
    final double top = 330 * scale;
    final double composerFoot = IconTabBar.heightOf(context) + 14;

    return Material(
      child: PhotoGround(
        image: _summaryPhoto,
        zoom: photoHeight / screen.height,
        alignment: Alignment(
          2 * left / (photoWidth - screen.width) - 1,
          2 * top / (photoHeight - screen.height) - 1,
        ),
        opacity: 0.5,
        scrim: const <ScrimStop>[(0, 0.4), (0.34, 0.78), (0.56, 1), (1, 1)],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              top: 58,
              child: Row(
                children: <Widget>[
                  const CoachBadge(size: 30),
                  const SizedBox(width: 11),
                  _t('Coach', 18, _semi, AppColors.textPrimary),
                ],
              ),
            ),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: composerFoot + MessageComposer.height + 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const QuestionBubble(_question),
                  const SizedBox(height: AppSpacing.lg),
                  _t(
                    "Checked Tuesday's run and this week's plan",
                    14,
                    _medium,
                    AppColors.textQuiet,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(_answer, style: AppType.answer),
                  const SizedBox(height: AppSpacing.lg),
                  _changeTable(),
                  const SizedBox(height: 18),
                  const Row(
                    children: <Widget>[
                      Expanded(
                        child: PillButton(
                          label: 'Change it',
                          size: PillButtonSize.compact,
                          onPressed: _nothing,
                        ),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: PillButton(
                          label: 'Keep 16',
                          size: PillButtonSize.compact,
                          kind: PillButtonKind.quietOnPhoto,
                          onPressed: _nothing,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: composerFoot,
              child: MessageComposer(controller: _message, onSend: _nothing),
            ),
            _tabs(2),
          ],
        ),
      ),
    );
  }

  Widget _changeTable() {
    const Color quiet = AppColors.textQuiet;
    const Color white = AppColors.textPrimary;
    return RuledTable(
      header: RuledHeader(
        cells: <RuledCell>[
          RuledCell(_t('Sunday 17 January', 14, _medium, quiet)),
          RuledCell.end(60, _t('Now', 14, _medium, quiet)),
          RuledCell.end(70, _t('Instead', 14, _medium, quiet)),
        ],
      ),
      rows: <RuledRow>[
        RuledRow(
          height: 54,
          cells: <RuledCell>[
            RuledCell(_t('Long run', 17, _semi, white)),
            RuledCell.end(60, _t('16', 20, _light, quiet, tabular: true)),
            RuledCell.end(70, _t('12', 26, _semi, white, tabular: true)),
          ],
        ),
        RuledRow(
          height: 46,
          cells: <RuledCell>[
            RuledCell(_t('Week total', 16, _medium, white)),
            RuledCell.end(60, _t('35', 17, _light, quiet, tabular: true)),
            RuledCell.end(70, _t('31', 17, _semi, white, tabular: true)),
          ],
        ),
      ],
    );
  }
}
