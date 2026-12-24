/// Lift's own look, as one mix of the three in `lift_directions.dart`.
///
/// Matthew's word, 24 December: draw the mix and add the other screens. The
/// mix is the one recommended to him:
///
/// * **The sheet is the structure.** A session is lifts down and sets across,
///   a square to a set, and the same squares say a week, a month and a change
///   the coach proposes.
/// * **The figures are heavy.** The day's name and the figure that leads a
///   screen are set in black, and small labels in tracked capitals.
/// * **The bar is a detail.** On a set of a barbell lift the loaded bar is
///   drawn from the weight. A lift with no bar shows its form drawing there.
///
/// Nine screens: the day, a barbell set, a dumbbell set, the rest between
/// sets, the session finished, the week, the coach, You and the screen that
/// asks for Health. Figures are typed into this file. Nothing in `lib/`
/// reads it and nothing asserts.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_mix.dart
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

void main() {
  testWidgets('M1 Today', (WidgetTester tester) async {
    await plate(tester, 'm-1-today', const _Today());
  });
  testWidgets('M2 A set of a barbell lift', (WidgetTester tester) async {
    await plate(tester, 'm-2-set-bar', const _BarbellSet());
  });
  testWidgets('M3 A set of a dumbbell lift', (WidgetTester tester) async {
    await plate(tester, 'm-3-set-dumbbell', const _DumbbellSet());
  });
  testWidgets('M4 Resting', (WidgetTester tester) async {
    await plate(tester, 'm-4-rest', const _Rest());
  });
  testWidgets('M5 Finished', (WidgetTester tester) async {
    await plate(tester, 'm-5-finished', const _Finished());
  });
  testWidgets('M6 Plan', (WidgetTester tester) async {
    await plate(tester, 'm-6-plan', const _Plan());
  });
  testWidgets('M7 Coach', (WidgetTester tester) async {
    await plate(tester, 'm-7-coach', const _Coach());
  });
  testWidgets('M8 You', (WidgetTester tester) async {
    await plate(tester, 'm-8-you', const _You());
  });
  testWidgets('M9 Health is asked for', (WidgetTester tester) async {
    await plate(tester, 'm-9-health', const _HealthAsk());
  });
}

// ---------------------------------------------------------------- the day

const AssetImage _windowPhoto = AssetImage(
  'assets/images/backgrounds/hero_sign_in.webp',
);

/// Lift, reps to a set, weight in kilograms.
const List<(String, int, String)> _lifts = <(String, int, String)>[
  ('Bench press', 8, '62.5'),
  ('Incline dumbbell press', 10, '22'),
  ('Shoulder press', 8, '40'),
  ('Cable fly', 12, '15'),
  ('Triceps pushdown', 12, '25'),
];

/// What was done: the reps of each set, and the change on last time.
const List<(List<int>, String)> _done = <(List<int>, String)>[
  (<int>[8, 8, 7], '+2.5 kg'),
  (<int>[10, 10, 10], ''),
  (<int>[8, 8, 8], '+1 rep'),
  (<int>[12, 12, 12], ''),
  (<int>[12, 12, 12], '+2 reps'),
];

const String _question =
    'My shoulder is sore on shoulder press. What can I do instead?';
const String _answer =
    'Swap it for a landmine press for two weeks. It loads the shoulder at '
    'an easier angle and keeps the pressing in your week. If it hurts at '
    'rest, get it looked at.';

// ---------------------------------------------------------------- pieces

const FontWeight _regular = FontWeight.w400;
const FontWeight _medium = FontWeight.w500;
const FontWeight _semi = FontWeight.w600;
const FontWeight _bold = FontWeight.w700;
const FontWeight _black = FontWeight.w900;

const Color _white = AppColors.textPrimary;
const Color _ink = AppColors.onPrimary;

/// Text in Inter with every figure the same width, at any weight and
/// tracking.
Widget _x(
  String text,
  double size,
  FontWeight weight,
  Color color, {
  double? spacing,
  double? height,
  TextAlign? align,
  int? maxLines,
  bool struck = false,
}) {
  return Text(
    text,
    textAlign: align,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: AppTheme.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      decoration: struck ? TextDecoration.lineThrough : TextDecoration.none,
      decorationColor: color,
    ),
  );
}

/// A small word in capitals, tracked out.
Widget _cap(String text, {Color color = AppColors.textLabel}) =>
    _x(text.toUpperCase(), 13, _bold, color, spacing: 1.4);

/// A heavy figure with its unit after it, shrunk to fit if it must be.
Widget _hero(String figure, double size, {String? unit}) {
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        _x(figure, size, _black, _white, spacing: -size * 0.035, height: 0.98),
        if (unit != null) ...<Widget>[
          SizedBox(width: size * 0.09),
          _x(unit, math.max(18, size * 0.22), _black, AppColors.textSoft),
        ],
      ],
    ),
  );
}

/// A button with square corners and its word in capitals.
Widget _slab(String label, {bool filled = true, double height = 58}) {
  return Container(
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: filled ? _white : null,
      border: filled ? null : Border.all(color: AppColors.choiceEdge),
      borderRadius: BorderRadius.circular(14),
    ),
    child: _x(
      label.toUpperCase(),
      15,
      _black,
      filled ? _ink : _white,
      spacing: 1.2,
    ),
  );
}

/// A solid block with a label and a figure in it.
Widget _tile(String label, String figure, {String? unit}) {
  return Container(
    height: 74,
    padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: _x(
            label.toUpperCase(),
            13,
            _bold,
            AppColors.textLabel,
            spacing: 0.8,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              _x(figure, 26, _black, _white, spacing: -0.6, height: 1),
              if (unit != null) ...<Widget>[
                const SizedBox(width: 4),
                _x(unit, 13, _bold, AppColors.textLabel),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// The small solid mark that says a lift moved.
Widget _chip(String text) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: BorderRadius.circular(5),
    ),
    child: _x(text, 13, _black, _ink, height: 1.15),
  );
}

/// A word in a thin frame.
Widget _tag(String text, {bool solid = false}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: solid ? AppColors.elevated : null,
      border: solid ? null : Border.all(color: AppColors.choiceEdge),
      borderRadius: BorderRadius.circular(8),
    ),
    child: _x(text, 13, _semi, solid ? _white : AppColors.textSoft),
  );
}

/// The coach's line with its mark, in a frame that opens the conversation.
Widget _coachFrame(String line) {
  return Container(
    padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.choiceEdge),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: <Widget>[
        const CoachBadge(),
        const SizedBox(width: 11),
        Expanded(child: _x(line, 15, _medium, _white, height: 1.3)),
        const Icon(Icons.chevron_right, size: 20, color: AppColors.textLabel),
      ],
    ),
  );
}

const List<NavPillDestination> _destinations = <NavPillDestination>[
  NavPillDestination(
    icon: Icons.fitness_center_outlined,
    selectedIcon: Icons.fitness_center_outlined,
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

/// A screen with no tabs: the phone's own insets and the side margin.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.color = AppColors.groundLive});

  final List<Widget> children;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return Material(
      color: color,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen,
          math.max(safe.top + 6, 24),
          AppSpacing.screen,
          math.max(safe.bottom + 6, 20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

/// A tab's screen: the same margins, and room left for the tabs.
class _Tab extends StatelessWidget {
  const _Tab({required this.on, required this.children});

  final int on;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.ground,
      child: Stack(
        children: <Widget>[
          Positioned(
            left: AppSpacing.screen,
            right: AppSpacing.screen,
            top: 62,
            bottom: IconTabBar.heightOf(context) + 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
          _tabs(on),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- the sheet

enum _Square { planned, done, beat, now, old }

/// One row of the sheet: a lift, a square for each set, and its end.
class _Line {
  const _Line(
    this.name,
    this.squares,
    this.end, {
    this.strong = false,
    this.mark,
    this.faded = false,
  });

  final String name;
  final List<(String, _Square)> squares;
  final String end;

  /// The lift being done, or one that moved.
  final bool strong;

  /// A solid mark after the name, such as `+2.5`.
  final String? mark;

  /// A lift being taken out: greyed and struck through.
  final bool faded;
}

/// The session as a training log: a row to a lift, a square to a set.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.lines,
    this.endHeader = 'kg',
    this.rowHeight = 44,
    this.endWidth = 64,
  });

  final List<_Line> lines;
  final String endHeader;
  final double rowHeight;

  /// How wide the last column is.
  final double endWidth;

  static const double _cell = 40;
  static const double _gap = 6;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 22,
          child: Row(
            children: <Widget>[
              const Spacer(),
              for (int set = 1; set <= 3; set++) ...<Widget>[
                SizedBox(
                  width: _cell,
                  child: _x(
                    '$set',
                    13,
                    _bold,
                    AppColors.textLabel,
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(width: _gap),
              ],
              SizedBox(
                width: endWidth,
                child: _x(
                  endHeader.toUpperCase(),
                  13,
                  _bold,
                  AppColors.textLabel,
                  spacing: 0.8,
                  align: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        for (final _Line line in lines) _row(line),
        Container(height: 1, color: AppColors.hairline),
      ],
    );
  }

  Widget _row(_Line line) {
    final Color name = line.faded ? AppColors.textTertiary : _white;
    return Container(
      height: rowHeight,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: _x(
                      line.name,
                      15,
                      line.strong ? _black : _medium,
                      name,
                      height: 1.15,
                      maxLines: 2,
                      struck: line.faded,
                    ),
                  ),
                  if (line.mark != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _chip(line.mark!),
                  ],
                ],
              ),
            ),
          ),
          for (final (String, _Square) square in line.squares) ...<Widget>[
            _square(square),
            const SizedBox(width: _gap),
          ],
          SizedBox(
            width: endWidth,
            child: _x(
              line.end,
              line.strong ? 17 : 16,
              line.strong ? _black : _regular,
              line.end == 'same' || line.faded ? AppColors.textLabel : _white,
              align: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _square((String, _Square) square) {
    final _Square state = square.$2;
    return Container(
      width: _cell,
      height: rowHeight - 12,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: switch (state) {
          _Square.beat => _white,
          _Square.done => AppColors.elevated,
          _ => null,
        },
        border: switch (state) {
          _Square.now => Border.all(color: _white, width: 2.5),
          _Square.planned => Border.all(color: AppColors.choiceEdge),
          _Square.old => Border.all(color: AppColors.elevated),
          _ => null,
        },
        borderRadius: BorderRadius.circular(8),
      ),
      child: _x(
        square.$1,
        16,
        state == _Square.planned || state == _Square.old ? _regular : _black,
        switch (state) {
          _Square.beat => _ink,
          _Square.planned => AppColors.textLabel,
          _Square.old => AppColors.textTertiary,
          _ => _white,
        },
      ),
    );
  }
}

/// A lift's three squares, all standing the same way.
List<(String, _Square)> _three(int reps, _Square state) => <(String, _Square)>[
  for (int set = 0; set < 3; set++) ('$reps', state),
];

/// The day's sheet with nothing lifted yet, to change a row or two of.
List<_Line> _plannedLines() => <_Line>[
  for (final (String, int, String) lift in _lifts)
    _Line(lift.$1, _three(lift.$2, _Square.planned), lift.$3),
];

// ---------------------------------------------------------------- drawings

/// A loaded barbell, drawn from the plates on one side of it.
class _BarPainter extends CustomPainter {
  const _BarPainter(this.side);

  /// The plates on one side, from the collar outwards, in kilograms.
  final List<double> side;

  /// How thick a plate is on a 390 wide screen, and how tall beside a 20.
  static (double, double) _plate(double kilograms) {
    if (kilograms >= 25) return (24, 1);
    if (kilograms >= 20) return (21, 1);
    if (kilograms >= 15) return (18, 0.88);
    if (kilograms >= 10) return (15, 0.74);
    if (kilograms >= 5) return (11, 0.54);
    if (kilograms >= 2.5) return (8, 0.4);
    return (6, 0.32);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double u = w / 390;
    final double mid = size.height / 2;
    final double full = math.min(size.height, 148 * u);
    final Paint steel = Paint()..color = AppColors.textLabel;
    final Paint plate = Paint()..color = _white;

    canvas.drawRect(
      Rect.fromLTRB(-40, mid - 2.5 * u, w + 40, mid + 2.5 * u),
      steel,
    );
    final double collar = 112 * u;
    for (final bool left in const <bool>[true, false]) {
      final double edge = left ? collar : w - collar;
      canvas.drawRect(
        Rect.fromLTRB(
          left ? -40 : edge,
          mid - 5 * u,
          left ? edge : w + 40,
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

      double at = left ? edge - 3 * u : edge + 3 * u;
      for (final double kilograms in side) {
        final (double, double) shape = _plate(kilograms);
        final double thick = shape.$1 * u;
        final double tall = shape.$2 * full;
        final Rect rect = left
            ? Rect.fromLTRB(at - thick, mid - tall / 2, at, mid + tall / 2)
            : Rect.fromLTRB(at, mid - tall / 2, at + thick, mid + tall / 2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(4 * u)),
          plate,
        );
        at += (left ? -1 : 1) * (thick + 3 * u);
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) => oldDelegate.side != side;
}

/// The bar across the whole width, with what goes on each side under it.
///
/// Out of the page's side margin on purpose: the bar runs off both edges.
class _Bar extends StatelessWidget {
  const _Bar();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < 96) return const SizedBox.shrink();
        return OverflowBox(
          maxWidth: box.maxWidth + 2 * AppSpacing.screen,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                height: math.min(120, box.maxHeight - 40),
                width: double.infinity,
                child: const CustomPaint(
                  painter: _BarPainter(<double>[20, 1.25]),
                ),
              ),
              const SizedBox(height: 10),
              _cap('Each side  20 + 1.25'),
            ],
          ),
        );
      },
    );
  }
}

/// The two form frames of a lift, as white line on the dark ground.
class _FormDrawing extends StatelessWidget {
  const _FormDrawing(this.name);

  /// The lift's file name in `assets/exercises`, without its frame.
  final String name;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < 96) return const SizedBox.shrink();
        final double side = math.min(
          box.maxHeight - 12,
          (box.maxWidth - 12) / 2,
        );
        return Center(
          child: ClipRect(
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                AppColors.groundLive,
                BlendMode.lighten,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final int frame in const <int>[1, 2]) ...<Widget>[
                    if (frame == 2) const SizedBox(width: 12),
                    Image(
                      image: AssetImage('assets/exercises/$name-$frame.webp'),
                      width: side,
                      height: side,
                      color: _white,
                      colorBlendMode: BlendMode.difference,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Heart rate across a session: up in a set, down in the rest, with a mark
/// under each set.
class _HeartPainter extends CustomPainter {
  const _HeartPainter({this.whole = false});

  /// The whole session, to its end, or only as far as the second set.
  final bool whole;

  static const Size _box = Size(390, 130);

  static const List<(double, double)> _beats = <(double, double)>[
    (10, 96),
    (40, 100),
    (58, 128),
    (74, 148),
    (86, 150),
    (104, 132),
    (124, 118),
    (140, 124),
    (154, 146),
    (166, 156),
    (180, 142),
    (198, 126),
    (214, 120),
    (228, 140),
    (240, 152),
    (254, 138),
    (272, 122),
    (290, 128),
    (304, 144),
    (318, 136),
    (338, 120),
    (356, 126),
    (368, 138),
    (380, 124),
  ];

  static const List<(double, double)> _sets = <(double, double)>[
    (44, 86),
    (132, 166),
    (218, 240),
    (282, 304),
    (350, 368),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final int beats = whole ? _beats.length : 11;
    final int sets = whole ? _sets.length : 2;
    final double sx = size.width / (whole ? _box.width : 190);
    final double sy = math.min(size.height / _box.height, sx * 1.5);
    final double top = (size.height - _box.height * sy) / 2;
    Offset at((double, double) beat) =>
        Offset(beat.$1 * sx, top + (104 - (beat.$2 - 92) * 1.5) * sy);

    final Paint mark = Paint()
      ..color = AppColors.elevated
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < sets; i++) {
      canvas.drawLine(
        Offset(_sets[i].$1 * sx, top + 122 * sy),
        Offset(_sets[i].$2 * sx, top + 122 * sy),
        mark,
      );
    }

    final Path trace = Path()..moveTo(at(_beats[0]).dx, at(_beats[0]).dy);
    for (int i = 1; i < beats - 1; i++) {
      final Offset here = at(_beats[i]);
      final Offset next = at(_beats[i + 1]);
      trace.quadraticBezierTo(
        here.dx,
        here.dy,
        (here.dx + next.dx) / 2,
        (here.dy + next.dy) / 2,
      );
    }
    final Offset end = at(_beats[beats - 1]);
    trace.lineTo(end.dx, end.dy);
    canvas.drawPath(
      trace,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _white,
    );
    if (!whole) canvas.drawCircle(end, 5, Paint()..color = _white);
  }

  @override
  bool shouldRepaint(_HeartPainter oldDelegate) => oldDelegate.whole != whole;
}

// ---------------------------------------------------------------- M1 Today

class _Today extends StatelessWidget {
  const _Today();

  @override
  Widget build(BuildContext context) {
    final List<_Line> lines = _plannedLines();
    lines[0] = _Line(
      _lifts[0].$1,
      _three(8, _Square.planned),
      _lifts[0].$3,
      strong: true,
      mark: '+2.5',
    );

    return Material(
      child: PhotoGround(
        image: _windowPhoto,
        height: 380,
        alignment: const Alignment(0, -0.1),
        scrim: const <ScrimStop>[
          (0, 0.78),
          (0.22, 0.42),
          (0.5, 0.4),
          (0.86, 0.96),
          (1, 1),
        ],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              top: 62,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _cap('Thu 14 Jan', color: _white),
                  _cap('Session 3 of 4', color: AppColors.textSoft),
                ],
              ),
            ),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: IconTabBar.heightOf(context) + 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _x('PUSH', 100, _black, _white, spacing: -4, height: 0.92),
                  const SizedBox(height: 6),
                  _x(
                    '5 lifts.  15 sets.  About 55 minutes.',
                    15,
                    _semi,
                    AppColors.textSoft,
                  ),
                  const SizedBox(height: 14),
                  _Sheet(lines: lines, endWidth: 52),
                  const SizedBox(height: 14),
                  _coachFrame('Every set landed. Bench goes up.'),
                  const SizedBox(height: 12),
                  _slab('Start session'),
                ],
              ),
            ),
            _tabs(0),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- M2, M3 A set

/// The top of a screen used mid-session: the day, the heart and the clock.
Widget _liveHeader(String heart, String clock) {
  return Row(
    children: <Widget>[
      _cap('Push', color: _white),
      const Spacer(),
      const Icon(Icons.favorite, size: 14, color: _white),
      const SizedBox(width: 5),
      _x(heart, 16, _black, _white),
      const SizedBox(width: 16),
      _x(clock, 16, _semi, AppColors.textBody),
    ],
  );
}

/// A figure with a minus and a plus under it.
Widget _dial(String label, String figure, String unit) {
  Widget step(IconData icon) => Container(
    width: 44,
    height: 40,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 20, color: _white),
  );

  return Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.choiceEdge),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _x(label.toUpperCase(), 13, _bold, AppColors.textLabel, spacing: 0.8),
        const SizedBox(height: 4),
        SizedBox(
          height: 56,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                _x(figure, 54, _black, _white, spacing: -1.8, height: 1),
                if (unit.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  _x(unit, 15, _bold, AppColors.textLabel),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[step(Icons.remove), step(Icons.add)],
        ),
      ],
    ),
  );
}

/// The foot of a set: what is being lifted, the two dials and the buttons.
List<Widget> _setFoot({
  required String heading,
  required String last,
  required String weight,
  required String unit,
  required String reps,
}) {
  return <Widget>[
    _cap(heading, color: _white),
    const SizedBox(height: 3),
    _x(last, 15, _regular, AppColors.textQuiet),
    const SizedBox(height: 12),
    Row(
      children: <Widget>[
        Expanded(child: _dial('Weight', weight, unit)),
        const SizedBox(width: 10),
        Expanded(child: _dial('Reps', reps, '')),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      children: <Widget>[
        Expanded(flex: 3, child: _slab('Log set')),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: _slab('Rest 2:00', filled: false)),
      ],
    ),
  ];
}

class _BarbellSet extends StatelessWidget {
  const _BarbellSet();

  @override
  Widget build(BuildContext context) {
    final List<_Line> lines = _plannedLines();
    lines[0] = _Line(
      _lifts[0].$1,
      const <(String, _Square)>[
        ('8', _Square.beat),
        ('8', _Square.now),
        ('8', _Square.planned),
      ],
      _lifts[0].$3,
      strong: true,
    );

    return _Page(
      children: <Widget>[
        _liveHeader('128', '12:40'),
        const SizedBox(height: 8),
        _Sheet(lines: lines, rowHeight: 40),
        const Expanded(child: _Bar()),
        ..._setFoot(
          heading: 'Bench press, set 2 of 3',
          last: 'Up from 60. Last time 8, 8, 8.',
          weight: '62.5',
          unit: 'kg',
          reps: '8',
        ),
      ],
    );
  }
}

class _DumbbellSet extends StatelessWidget {
  const _DumbbellSet();

  @override
  Widget build(BuildContext context) {
    final List<_Line> lines = _plannedLines();
    lines[0] = _Line(_lifts[0].$1, const <(String, _Square)>[
      ('8', _Square.beat),
      ('8', _Square.beat),
      ('7', _Square.beat),
    ], _lifts[0].$3);
    lines[1] = _Line(
      _lifts[1].$1,
      const <(String, _Square)>[
        ('10', _Square.now),
        ('10', _Square.planned),
        ('10', _Square.planned),
      ],
      _lifts[1].$3,
      strong: true,
    );

    return _Page(
      children: <Widget>[
        _liveHeader('119', '21:05'),
        const SizedBox(height: 8),
        _Sheet(lines: lines, rowHeight: 40),
        const Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 30),
            child: _FormDrawing('dumbbell-incline-bench-press'),
          ),
        ),
        ..._setFoot(
          heading: 'Incline dumbbell press, set 1 of 3',
          last: 'Last time 22 kg for 10, 10, 9.',
          weight: '22',
          unit: 'kg each',
          reps: '10',
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- M4 Resting

class _Rest extends StatelessWidget {
  const _Rest();

  @override
  Widget build(BuildContext context) {
    final List<_Line> lines = _plannedLines();
    lines[0] = _Line(
      _lifts[0].$1,
      const <(String, _Square)>[
        ('8', _Square.beat),
        ('8', _Square.beat),
        ('8', _Square.now),
      ],
      _lifts[0].$3,
      strong: true,
    );

    return _Page(
      children: <Widget>[
        _liveHeader('141', '14:05'),
        const SizedBox(height: 8),
        _Sheet(lines: lines, rowHeight: 40),
        const Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 14, bottom: 6),
            child: CustomPaint(painter: _HeartPainter()),
          ),
        ),
        _cap('Rest', color: _white),
        _hero('1:24', 116),
        const SizedBox(height: 2),
        _x('Next: set 3, 62.5 kg for 8.', 16, _semi, AppColors.textSoft),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(child: _tile('Heart', '141', unit: 'bpm')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Set peak', '156')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Rest set', '2:00')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(flex: 3, child: _slab('Start set 3')),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: _slab('+30 s', filled: false)),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- M5 Finished

/// The four answers to how it felt, as squares.
Widget _feel() {
  return Row(
    children: <Widget>[
      for (final (int, String) choice in const <String>[
        'Easy',
        'Fine',
        'Hard',
        'All out',
      ].indexed) ...<Widget>[
        if (choice.$1 > 0) const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: choice.$1 == 2 ? _white : null,
              border: choice.$1 == 2
                  ? null
                  : Border.all(color: AppColors.choiceEdge),
              borderRadius: BorderRadius.circular(10),
            ),
            child: _x(
              choice.$2.toUpperCase(),
              13,
              _black,
              choice.$1 == 2 ? _ink : _white,
              spacing: 0.8,
            ),
          ),
        ),
      ],
    ],
  );
}

class _Finished extends StatelessWidget {
  const _Finished();

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _cap('Push, done', color: _white),
            const Icon(Icons.close, size: 22, color: _white),
          ],
        ),
        const SizedBox(height: 10),
        _hero('4498', 88, unit: 'KG'),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(child: _tile('Time', '52:10')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Sets', '15')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Heart', '124')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Kcal', '318')),
          ],
        ),
        const SizedBox(height: 12),
        _Sheet(
          endHeader: 'vs last',
          endWidth: 84,
          rowHeight: 38,
          lines: <_Line>[
            for (int i = 0; i < _lifts.length; i++)
              _Line(
                _lifts[i].$1,
                <(String, _Square)>[
                  for (final int reps in _done[i].$1)
                    (
                      '$reps',
                      _done[i].$2.isEmpty ? _Square.done : _Square.beat,
                    ),
                ],
                _done[i].$2.isEmpty ? 'same' : _done[i].$2,
                strong: _done[i].$2.isNotEmpty,
              ),
          ],
        ),
        const Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: CustomPaint(painter: _HeartPainter(whole: true)),
          ),
        ),
        Row(
          children: <Widget>[
            const CoachBadge(),
            const SizedBox(width: 11),
            Expanded(child: _x('Bench press went up.', 18, _black, _white)),
          ],
        ),
        const SizedBox(height: 5),
        _x(
          '62.5 kg for 8, 8 and 7. One more rep on the last set and it '
          'moves to 65.',
          15,
          _regular,
          AppColors.textBody,
          height: 1.35,
        ),
        const SizedBox(height: 12),
        _cap('How did it feel?', color: _white),
        const SizedBox(height: 8),
        _feel(),
        const SizedBox(height: 10),
        _slab('Done'),
      ],
    );
  }
}

// ---------------------------------------------------------------- M6 Plan

enum _Day { rest, lifted, today, ahead }

/// The week as a sheet: a row to a day, a square to a lift of its workout.
class _WeekSheet extends StatelessWidget {
  const _WeekSheet();

  /// Day, date, workout, lifts, sets planned, sets done, how the day stands.
  static const List<(String, String, String, int, String, _Day)> _days =
      <(String, String, String, int, String, _Day)>[
        ('Mon', '11', 'Legs', 5, '16', _Day.lifted),
        ('Tue', '12', 'Pull', 5, '15', _Day.lifted),
        ('Wed', '13', 'Rest', 0, '', _Day.rest),
        ('Thu', '14', 'Push', 5, '15', _Day.today),
        ('Fri', '15', 'Rest', 0, '', _Day.rest),
        ('Sat', '16', 'Legs', 5, '16', _Day.ahead),
        ('Sun', '17', 'Rest', 0, '', _Day.rest),
      ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 22,
          child: Row(
            children: <Widget>[
              Expanded(child: _cap('11 to 17 January')),
              _cap('Lifts'),
              const SizedBox(width: 30),
              SizedBox(
                width: 44,
                child: _x(
                  'SETS',
                  13,
                  _bold,
                  AppColors.textLabel,
                  spacing: 0.8,
                  align: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        for (final (String, String, String, int, String, _Day) day in _days)
          _row(day),
        Container(height: 1, color: AppColors.hairline),
      ],
    );
  }

  Widget _row((String, String, String, int, String, _Day) day) {
    final _Day state = day.$6;
    final bool rest = state == _Day.rest;
    final bool today = state == _Day.today;
    return Container(
      height: today
          ? 58
          : rest
          ? 32
          : 44,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 62,
            child: _x(
              '${day.$1} ${day.$2}',
              14,
              today ? _black : _medium,
              today ? _white : AppColors.textLabel,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _x(
                  today ? day.$3.toUpperCase() : day.$3,
                  today ? 18 : 16,
                  rest
                      ? _regular
                      : today
                      ? _black
                      : _semi,
                  rest ? AppColors.textTertiary : _white,
                ),
                if (today)
                  _x('Bench to 62.5 kg', 13, _medium, AppColors.textBody),
              ],
            ),
          ),
          for (int lift = 0; lift < day.$4; lift++) ...<Widget>[
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: state == _Day.lifted ? _white : null,
                border: switch (state) {
                  _Day.today => Border.all(color: _white, width: 2),
                  _Day.ahead => Border.all(color: AppColors.choiceEdge),
                  _ => null,
                },
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            SizedBox(width: lift == day.$4 - 1 ? 0 : 5),
          ],
          SizedBox(
            width: 44,
            child: _x(
              day.$5,
              16,
              state == _Day.lifted || today ? _black : _regular,
              state == _Day.ahead ? AppColors.textLabel : _white,
              align: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan();

  /// A part of the body and how often the week trains it.
  static const List<(String, int)> _muscles = <(String, int)>[
    ('Legs', 2),
    ('Back', 1),
    ('Chest', 1),
    ('Shoulders', 1),
    ('Arms', 2),
  ];

  @override
  Widget build(BuildContext context) {
    return _Tab(
      on: 1,
      children: <Widget>[
        _cap('Your week', color: _white),
        const SizedBox(height: 4),
        _hero('2 OF 4', 64),
        _x(
          'Push, pull and legs twice. 31 of 62 sets done.',
          15,
          _semi,
          AppColors.textSoft,
        ),
        const SizedBox(height: 12),
        const _WeekSheet(),
        const SizedBox(height: 16),
        _cap('Times a week'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final (String, int) muscle in _muscles)
              _tag('${muscle.$1} ${muscle.$2}', solid: muscle.$2 > 1),
          ],
        ),
        const Spacer(),
        _coachFrame('Back and chest get one day each.'),
        const SizedBox(height: 12),
        _slab('Edit the week', filled: false),
      ],
    );
  }
}

// ---------------------------------------------------------------- M7 Coach

class _Coach extends StatelessWidget {
  const _Coach();

  @override
  Widget build(BuildContext context) {
    return _Tab(
      on: 2,
      children: <Widget>[
        Row(
          children: <Widget>[
            const CoachBadge(size: 28),
            const SizedBox(width: 10),
            _cap('Coach', color: _white),
          ],
        ),
        const SizedBox(height: 18),
        _cap('Today, after Push'),
        const SizedBox(height: 8),
        _x(
          'Bench press went up. 62.5 kg for 8, 8 and 7. One more rep on '
          'the last set and it moves to 65.',
          17,
          _regular,
          AppColors.textBody,
          height: 1.4,
        ),
        const Spacer(),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: _x(_question, 16, _medium, _ink, height: 1.35),
          ),
        ),
        const SizedBox(height: 16),
        _cap('Checked your last 4 push sessions'),
        const SizedBox(height: 10),
        _x(_answer, 17, _regular, _white, height: 1.4),
        const SizedBox(height: 16),
        _Sheet(
          lines: <_Line>[
            _Line('Shoulder press', _three(8, _Square.old), '40', faded: true),
            _Line(
              'Landmine press',
              _three(10, _Square.now),
              '30',
              strong: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(child: _slab('Change it', height: 52)),
            const SizedBox(width: 10),
            Expanded(child: _slab('Keep it', filled: false, height: 52)),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: Container(
                height: 52,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.choiceEdge),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: _x('Ask your coach', 16, _regular, AppColors.textLabel),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.arrow_upward, size: 22, color: _ink),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- M8 You

/// Four weeks as a sheet of days: solid when lifted, ringed today.
class _MonthSheet extends StatelessWidget {
  const _MonthSheet();

  /// 1 for a day lifted, 2 for today, 3 for a day still planned.
  static const List<List<int>> _weeks = <List<int>>[
    <int>[1, 1, 0, 1, 0, 1, 0],
    <int>[1, 0, 0, 1, 0, 1, 0],
    <int>[1, 1, 0, 1, 0, 1, 0],
    <int>[1, 1, 0, 2, 0, 3, 0],
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final (int, String) day in const <String>[
              'M',
              'T',
              'W',
              'T',
              'F',
              'S',
              'S',
            ].indexed) ...<Widget>[
              if (day.$1 > 0) const SizedBox(width: 6),
              Expanded(
                child: _x(
                  day.$2,
                  13,
                  _bold,
                  AppColors.textLabel,
                  align: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
        for (final List<int> week in _weeks) ...<Widget>[
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              for (final (int, int) day in week.indexed) ...<Widget>[
                if (day.$1 > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 20,
                    decoration: BoxDecoration(
                      color: switch (day.$2) {
                        1 => _white,
                        0 => AppColors.surface,
                        _ => null,
                      },
                      border: switch (day.$2) {
                        2 => Border.all(color: _white, width: 2),
                        3 => Border.all(color: AppColors.choiceEdge),
                        _ => null,
                      },
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// A row that names something and says how it stands.
Widget _setting(String label, String state) {
  return Container(
    height: 40,
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.hairline)),
    ),
    child: Row(
      children: <Widget>[
        Expanded(child: _x(label, 16, _medium, _white)),
        _x(state, 15, _medium, AppColors.textLabel),
      ],
    ),
  );
}

class _You extends StatelessWidget {
  const _You();

  @override
  Widget build(BuildContext context) {
    return _Tab(
      on: 3,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _cap('Body weight', color: _white),
            const Icon(
              Icons.settings_outlined,
              size: 22,
              color: AppColors.textSoft,
            ),
          ],
        ),
        _hero('78.4', 92, unit: 'KG'),
        _x(
          'From Health. Down 0.6 kg in 4 weeks.',
          15,
          _semi,
          AppColors.textSoft,
        ),
        const SizedBox(height: 18),
        _cap('Last 4 weeks, 14 sessions'),
        const SizedBox(height: 8),
        const _MonthSheet(),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(child: _tile('Lifting', '1:47')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Kcal', '641')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Heart', '122')),
            const SizedBox(width: 8),
            Expanded(child: _tile('At rest', '54')),
          ],
        ),
        const SizedBox(height: 16),
        _cap('Apple Health'),
        const SizedBox(height: 8),
        _setting('Heart rate in a session', 'On'),
        _setting('Active energy', 'On'),
        _setting('Save workouts to Health', 'On'),
        _setting('Body weight', 'On'),
        Container(height: 1, color: AppColors.hairline),
        const Spacer(),
        _slab('Progress photos', filled: false, height: 52),
      ],
    );
  }
}

// ---------------------------------------------------------------- M9 Health

class _HealthAsk extends StatelessWidget {
  const _HealthAsk();

  static const List<(String, String)> _read = <(String, String)>[
    ('Heart rate', 'during a session'),
    ('Active energy', 'during a session'),
    ('Body weight', 'your latest'),
    ('Workouts', 'saved to Health'),
  ];

  @override
  Widget build(BuildContext context) {
    return _Page(
      color: AppColors.ground,
      children: <Widget>[
        const SizedBox(
          height: 150,
          child: CustomPaint(painter: _HeartPainter(whole: true)),
        ),
        const Spacer(),
        _x(
          'HEART RATE\nAND CALORIES',
          44,
          _black,
          _white,
          spacing: -1.6,
          height: 0.98,
        ),
        const SizedBox(height: 12),
        _x(
          'Lift can show your heart rate while you train and what a session '
          'burned. It needs a watch, a strap or earbuds that measure heart '
          'rate.',
          16,
          _regular,
          AppColors.textBody,
          height: 1.4,
        ),
        const SizedBox(height: 16),
        for (final (String, String) row in _read) _setting(row.$1, row.$2),
        Container(height: 1, color: AppColors.hairline),
        const SizedBox(height: 14),
        _x(
          'These figures stay on this phone. They are not backed up and '
          'your coach does not see them.',
          15,
          _regular,
          AppColors.textBody,
          height: 1.4,
        ),
        const SizedBox(height: 18),
        _slab('Connect Apple Health'),
        const SizedBox(height: 10),
        _slab('Not now', filled: false),
      ],
    );
  }
}
