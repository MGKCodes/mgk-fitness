/// Three looks for Lift that are Lift's own, to choose between.
///
/// `direction_f.dart` beside this is Lift drawn the way Run is. Matthew's
/// word on it, 24 December: not the exact same as Run, alter it more for
/// Lift. These three keep what the suite shares (the greys, Inter, the tabs,
/// the coach's mark) and each takes its character from lifting:
///
/// * **A, heavy.** Black type, solid blocks and square corners. The weight of
///   the type stands for the weight on the bar.
/// * **B, the bar.** The loaded barbell is drawn from the weight, plate by
///   plate, and tells you what to put on each side.
/// * **C, the sheet.** The session is a training log: lifts down, sets
///   across, a square for every set that fills in as it is done.
///
/// Each is drawn three times: the day, a set, and the session finished.
/// Figures are typed into this file. Nothing in `lib/` reads it and nothing
/// asserts.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_directions.dart
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

void main() {
  testWidgets('A1 Today, heavy', (WidgetTester tester) async {
    await plate(tester, 'la-1-today', const _HeavyToday());
  });
  testWidgets('A2 A set, heavy', (WidgetTester tester) async {
    await plate(tester, 'la-2-set', const _HeavySet());
  });
  testWidgets('A3 Finished, heavy', (WidgetTester tester) async {
    await plate(tester, 'la-3-finished', const _HeavyFinished());
  });

  testWidgets('B1 Today, the bar', (WidgetTester tester) async {
    await plate(tester, 'lb-1-today', const _BarToday());
  });
  testWidgets('B2 A set, the bar', (WidgetTester tester) async {
    await plate(tester, 'lb-2-set', const _BarSet());
  });
  testWidgets('B3 Finished, the bar', (WidgetTester tester) async {
    await plate(tester, 'lb-3-finished', const _BarFinished());
  });

  testWidgets('C1 Today, the sheet', (WidgetTester tester) async {
    await plate(tester, 'lc-1-today', const _SheetToday());
  });
  testWidgets('C2 A set, the sheet', (WidgetTester tester) async {
    await plate(tester, 'lc-2-set', const _SheetSet());
  });
  testWidgets('C3 Finished, the sheet', (WidgetTester tester) async {
    await plate(tester, 'lc-3-finished', const _SheetFinished());
  });
}

// ---------------------------------------------------------------- the day

const AssetImage _windowPhoto = AssetImage(
  'assets/images/backgrounds/hero_sign_in.webp',
);
const AssetImage _duskPhoto = AssetImage(
  'assets/images/backgrounds/hero_track.webp',
);

/// Lift, sets, reps, weight in kilograms.
const List<(String, int, int, String)> _lifts = <(String, int, int, String)>[
  ('Bench press', 3, 8, '62.5'),
  ('Incline dumbbell press', 3, 10, '22'),
  ('Shoulder press', 3, 8, '40'),
  ('Cable fly', 3, 12, '15'),
  ('Triceps pushdown', 3, 12, '25'),
];

/// What was done: the reps of each set, and the change on last time.
const List<(List<int>, String)> _done = <(List<int>, String)>[
  (<int>[8, 8, 7], '+2.5 kg'),
  (<int>[10, 10, 10], ''),
  (<int>[8, 8, 8], '+1 rep'),
  (<int>[12, 12, 12], ''),
  (<int>[12, 12, 12], '+2 reps'),
];

/// A share of the session's kilograms for each lift, for a line's length.
const List<double> _share = <double>[1, 0.46, 0.67, 0.38, 0.63];

const String _finding = 'Bench press went up.';
const String _findingBody =
    '62.5 kg for 8, 8 and 7. One more rep on the last set and it moves '
    'to 65.';

// ---------------------------------------------------------------- pieces

const FontWeight _light = FontWeight.w300;
const FontWeight _regular = FontWeight.w400;
const FontWeight _medium = FontWeight.w500;
const FontWeight _semi = FontWeight.w600;
const FontWeight _bold = FontWeight.w700;
const FontWeight _black = FontWeight.w900;

const Color _white = AppColors.textPrimary;
const Color _ink = AppColors.onPrimary;

/// Text in Inter with every figure the same width, at any weight and
/// tracking. The package's own `AppType` has no black cut and no tracking,
/// and direction A is made of both.
Widget _x(
  String text,
  double size,
  FontWeight weight,
  Color color, {
  double? spacing,
  double? height,
  TextAlign? align,
  int? maxLines,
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
      decoration: TextDecoration.none,
    ),
  );
}

/// A small word in capitals, tracked out: the label of direction A.
Widget _cap(String text, {Color color = AppColors.textLabel}) =>
    _x(text.toUpperCase(), 13, _bold, color, spacing: 1.4);

void _nothing() {}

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

Widget _tabs() => Positioned(
  left: 0,
  right: 0,
  bottom: 0,
  child: IconTabBar(
    selectedIndex: 0,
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

/// The coach's line with its mark and no frame.
Widget _coachLine(String line) {
  return Row(
    children: <Widget>[
      const CoachBadge(),
      const SizedBox(width: 11),
      Expanded(child: _x(line, 15, _medium, _white, height: 1.3)),
    ],
  );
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

  static Offset _at((double, double) beat) =>
      Offset(beat.$1, 104 - (beat.$2 - 92) * 1.5);

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = math.min(
      size.width / _box.width,
      size.height / _box.height,
    );
    canvas.translate(
      (size.width - _box.width * scale) / 2,
      (size.height - _box.height * scale) / 2,
    );
    canvas.scale(scale);

    final int beats = whole ? _beats.length : 10;
    final int sets = whole ? _sets.length : 2;

    final Paint mark = Paint()
      ..color = AppColors.elevated
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < sets; i++) {
      canvas.drawLine(Offset(_sets[i].$1, 122), Offset(_sets[i].$2, 122), mark);
    }

    final Path trace = Path()..moveTo(_at(_beats[0]).dx, _at(_beats[0]).dy);
    for (int i = 1; i < beats - 1; i++) {
      final Offset here = _at(_beats[i]);
      final Offset next = _at(_beats[i + 1]);
      trace.quadraticBezierTo(
        here.dx,
        here.dy,
        (here.dx + next.dx) / 2,
        (here.dy + next.dy) / 2,
      );
    }
    final Offset end = _at(_beats[beats - 1]);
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

/// The two form frames of a lift, as white line on the dark ground.
class _FormDrawing extends StatelessWidget {
  const _FormDrawing({required this.ground});

  final Color ground;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < 100) return const SizedBox.shrink();
        final double side = math.min(
          box.maxHeight - 16,
          (box.maxWidth - 12) / 2,
        );
        return Center(
          child: ClipRect(
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(ground, BlendMode.lighten),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final int frame in const <int>[1, 2]) ...<Widget>[
                    if (frame == 2) const SizedBox(width: 12),
                    Image(
                      image: AssetImage(
                        'assets/exercises/bench-press-$frame.webp',
                      ),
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

// ================================================================ A, heavy

/// A button with square corners and its word in capitals.
Widget _slab(
  String label, {
  bool filled = true,
  double height = 58,
  double size = 15,
}) {
  return Container(
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: filled ? _white : AppColors.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: _x(
      label.toUpperCase(),
      size,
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
        _x(label.toUpperCase(), 13, _bold, AppColors.textLabel, spacing: 0.8),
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

class _HeavyToday extends StatelessWidget {
  const _HeavyToday();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: PhotoGround(
        image: _windowPhoto,
        height: 450,
        alignment: const Alignment(0, 0.15),
        scrim: const <ScrimStop>[
          (0, 0.78),
          (0.18, 0.42),
          (0.4, 0.3),
          (0.72, 0.94),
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
                  _x('PUSH', 104, _black, _white, spacing: -4, height: 0.92),
                  const SizedBox(height: 6),
                  _x(
                    '5 lifts.  15 sets.  About 55 minutes.',
                    15,
                    _semi,
                    AppColors.textSoft,
                  ),
                  const SizedBox(height: 14),
                  Container(height: 3, color: _white),
                  for (int i = 0; i < _lifts.length; i++) _row(i),
                  const SizedBox(height: 16),
                  _slab('Start session'),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.choiceEdge),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: _coachLine('Every set landed, so bench goes up.'),
                  ),
                ],
              ),
            ),
            _tabs(),
          ],
        ),
      ),
    );
  }

  Widget _row(int i) {
    final (String, int, int, String) lift = _lifts[i];
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 30,
            child: _x('0${i + 1}', 13, _bold, AppColors.textTertiary),
          ),
          Expanded(
            child: Row(
              children: <Widget>[
                Flexible(
                  child: _x(
                    lift.$1,
                    16,
                    i == 0 ? _bold : _semi,
                    _white,
                    maxLines: 1,
                  ),
                ),
                if (i == 0) ...<Widget>[
                  const SizedBox(width: 8),
                  _chip('+2.5'),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _x('${lift.$2} \u00D7 ${lift.$3}', 14, _medium, AppColors.textLabel),
          SizedBox(
            width: 64,
            child: _x(
              lift.$4,
              19,
              _black,
              _white,
              spacing: -0.4,
              align: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeavySet extends StatelessWidget {
  const _HeavySet();

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _cap('Bench press', color: _white),
            _cap('12:40'),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(child: _setBlock('Set 1', '8', done: true)),
            const SizedBox(width: 8),
            Expanded(child: _setBlock('Set 2', '8', now: true)),
            const SizedBox(width: 8),
            Expanded(child: _setBlock('Set 3', '8')),
          ],
        ),
        const Expanded(child: _FormDrawing(ground: AppColors.groundLive)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              _x('62.5', 118, _black, _white, spacing: -5, height: 0.95),
              const SizedBox(width: 10),
              _x('KG \u00D7 8', 24, _black, AppColors.textSoft, spacing: 0.4),
            ],
          ),
        ),
        const SizedBox(height: 4),
        _x('Up from 60. Last time 8, 8, 8.', 16, _semi, AppColors.textSoft),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(child: _tile('Heart', '128', unit: 'bpm')),
            const SizedBox(width: 8),
            Expanded(child: _tile('This set', '0:42')),
            const SizedBox(width: 8),
            Expanded(child: _tile('Then rest', '2:00')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            SizedBox(width: 60, child: _slab('\u2212', filled: false)),
            const SizedBox(width: 8),
            Expanded(child: _slab('Done, 8 reps')),
            const SizedBox(width: 8),
            SizedBox(width: 60, child: _slab('+', filled: false)),
          ],
        ),
      ],
    );
  }

  Widget _setBlock(
    String label,
    String reps, {
    bool done = false,
    bool now = false,
  }) {
    final Color ink = done
        ? _ink
        : now
        ? _white
        : AppColors.textTertiary;
    return Container(
      height: 70,
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 7),
      decoration: BoxDecoration(
        color: done ? _white : null,
        border: done
            ? null
            : Border.all(
                color: now ? _white : AppColors.elevated,
                width: now ? 2.5 : 1.5,
              ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          _x(label.toUpperCase(), 13, _bold, ink, spacing: 0.8),
          _x(reps, 26, _black, ink, height: 1),
        ],
      ),
    );
  }
}

class _HeavyFinished extends StatelessWidget {
  const _HeavyFinished();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: PhotoGround(
        image: _duskPhoto,
        height: 300,
        opacity: 0.7,
        scrim: const <ScrimStop>[(0, 0.5), (0.5, 0.55), (1, 1)],
        child: _Page(
          color: Colors.transparent,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                _cap('Push, done', color: _white),
                const Icon(Icons.close, size: 22, color: _white),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  _x('4498', 100, _black, _white, spacing: -3, height: 0.95),
                  const SizedBox(width: 10),
                  _x('KG', 24, _black, AppColors.textSoft),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                const CoachBadge(),
                const SizedBox(width: 11),
                Expanded(child: _x(_finding, 19, _black, _white)),
              ],
            ),
            const SizedBox(height: 6),
            _x(_findingBody, 15, _regular, AppColors.textBody, height: 1.4),
            const SizedBox(height: 12),
            Container(height: 3, color: _white),
            for (int i = 0; i < _lifts.length; i++) _row(i),
            const SizedBox(height: 14),
            _cap('How did it feel?', color: _white),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                for (final (int, String) choice in const <String>[
                  'Easy',
                  'Fine',
                  'Hard',
                  'All out',
                ].indexed) ...<Widget>[
                  if (choice.$1 > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _slab(
                      choice.$2,
                      filled: choice.$1 == 2,
                      height: 46,
                      size: 13,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _slab('Done'),
          ],
        ),
      ),
    );
  }

  Widget _row(int i) {
    final (List<int>, String) done = _done[i];
    return Container(
      height: 34,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _x(
              _lifts[i].$1,
              15,
              done.$2.isEmpty ? _medium : _bold,
              _white,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: 10),
          _x(
            '${_lifts[i].$4} \u00D7 ${done.$1.join(', ')}',
            14,
            _medium,
            AppColors.textLabel,
          ),
          SizedBox(
            width: 72,
            child: Align(
              alignment: Alignment.centerRight,
              child: done.$2.isEmpty
                  ? _x('same', 13, _medium, AppColors.textTertiary)
                  : _chip(done.$2),
            ),
          ),
        ],
      ),
    );
  }
}

// ================================================================ B, the bar

/// A loaded barbell, drawn from the plates on one side of it.
///
/// Each plate is as tall and as thick as its weight makes it, so 62.5 reads
/// as one big plate and one small one before a figure is read.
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
    // A 20 kilogram plate is as tall as the room allows, up to a point: the
    // bar is a drawing of what to load, not a picture to fill the screen.
    final double full = math.min(size.height, 148 * u);
    final Paint steel = Paint()..color = AppColors.textLabel;
    final Paint plate = Paint()..color = _white;

    // The shaft runs off both edges. Each end is the thicker sleeve the
    // plates slide on, stopped by a collar.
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

const List<double> _benchSide = <double>[20, 1.25];

/// Three sets as three plates: solid when done, ringed when it is this one.
Widget _setPlates(int done) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (int i = 0; i < 3; i++) ...<Widget>[
        if (i > 0) const SizedBox(width: 8),
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < done ? _white : null,
            border: i < done
                ? null
                : Border.all(
                    color: i == done ? _white : AppColors.textTertiary,
                    width: i == done ? 3 : 1.5,
                  ),
          ),
        ),
      ],
    ],
  );
}

class _BarToday extends StatelessWidget {
  const _BarToday();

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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                _x('Thursday 14 January', 15, _semi, _white),
                _x('Push, session 3 of 4', 15, _medium, AppColors.textSoft),
              ],
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            top: 122,
            height: 150,
            child: CustomPaint(painter: _BarPainter(_benchSide)),
          ),
          Positioned(
            left: AppSpacing.screen,
            right: AppSpacing.screen,
            bottom: IconTabBar.heightOf(context) + 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _x('Bench press, 3 \u00D7 8', 17, _semi, _white),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    _x('62.5', 84, _light, _white, spacing: -2.5, height: 1.1),
                    const SizedBox(width: 8),
                    _x('kg', 20, _semi, _white),
                  ],
                ),
                _x(
                  'Each side: 20 and 1.25. Up from 60.',
                  15,
                  _regular,
                  AppColors.textQuiet,
                ),
                const SizedBox(height: 14),
                RuledTable(
                  rows: <RuledRow>[
                    for (int i = 1; i < _lifts.length; i++)
                      RuledRow(
                        height: 38,
                        cells: <RuledCell>[
                          RuledCell(_x(_lifts[i].$1, 16, _regular, _white)),
                          RuledCell.end(
                            64,
                            _x(
                              '${_lifts[i].$2} \u00D7 ${_lifts[i].$3}',
                              15,
                              _regular,
                              AppColors.textQuiet,
                            ),
                          ),
                          RuledCell.end(
                            68,
                            _x('${_lifts[i].$4} kg', 17, _light, _white),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const PillButton(label: 'Start', onPressed: _nothing),
                const SizedBox(height: AppSpacing.md),
                const CoachBar(
                  line: 'Every set landed, so bench goes up.',
                  onTap: _nothing,
                ),
              ],
            ),
          ),
          _tabs(),
        ],
      ),
    );
  }
}

class _BarSet extends StatelessWidget {
  const _BarSet();

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return Material(
      color: AppColors.groundLive,
      child: Padding(
        padding: EdgeInsets.only(
          top: math.max(safe.top + 6, 24),
          bottom: math.max(safe.bottom + 6, 20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Row(
                children: <Widget>[
                  _setPlates(1),
                  const SizedBox(width: 12),
                  _x('Set 2 of 3', 16, _semi, _white),
                  const Spacer(),
                  _x('12:40', 16, _medium, AppColors.textBody),
                ],
              ),
            ),
            // The bar keeps the whole width: it runs off both edges.
            const Expanded(
              child: Center(
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: CustomPaint(painter: _BarPainter(_benchSide)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _x('Bench press', 16, _medium, AppColors.textLabel),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        _x(
                          '62.5',
                          112,
                          _light,
                          _white,
                          spacing: -3.5,
                          height: 1.08,
                        ),
                        const SizedBox(width: 8),
                        _x('kg \u00D7 8', 24, _semi, _white),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  RuledTable(
                    rows: <RuledRow>[
                      _figure('Each side', '20 + 1.25'),
                      _figure('Heart rate', '128'),
                      _figure('Then', 'rest 2:00'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Row(
                    children: <Widget>[
                      Expanded(
                        child: PillButton(
                          label: 'Done, 8 reps',
                          size: PillButtonSize.live,
                          onPressed: _nothing,
                        ),
                      ),
                      SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: PillButton(
                          label: 'Change',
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

  RuledRow _figure(String label, String figure) {
    return RuledRow(
      height: 46,
      cells: <RuledCell>[
        RuledCell(_x(label, 16, _medium, AppColors.textLabel)),
        RuledCell.fit(_x(figure, 22, _light, _white)),
      ],
    );
  }
}

class _BarFinished extends StatelessWidget {
  const _BarFinished();

  @override
  Widget build(BuildContext context) {
    return _Page(
      color: AppColors.ground,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _x('Push', 17, _semi, _white),
            const Icon(Icons.close, size: 22, color: _white),
          ],
        ),
        const SizedBox(height: 10),
        const SizedBox(
          height: 96,
          child: CustomPaint(painter: _HeartPainter(whole: true)),
        ),
        _x(
          'Heart rate: 124 average, 156 highest',
          14,
          _medium,
          AppColors.textLabel,
        ),
        const Spacer(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            _x('4498', 78, _light, _white, spacing: -2.5, height: 1.1),
            const SizedBox(width: 8),
            _x('kg lifted', 20, _semi, _white),
          ],
        ),
        Row(
          children: <Widget>[
            for (final (int, String) figure in const <String>[
              '52:10',
              '15 sets',
              '318 kcal',
            ].indexed) ...<Widget>[
              if (figure.$1 > 0) const SizedBox(width: 18),
              _x(figure.$2, 16, _medium, AppColors.textBody),
            ],
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            const CoachBadge(),
            const SizedBox(width: 11),
            Expanded(child: Text(_finding, style: AppType.finding)),
          ],
        ),
        const SizedBox(height: 6),
        Text(_findingBody, style: AppType.body),
        const SizedBox(height: 12),
        RuledTable(
          rows: <RuledRow>[
            for (int i = 0; i < _lifts.length; i++)
              RuledRow(
                height: 34,
                cells: <RuledCell>[
                  RuledCell.label(
                    160,
                    _x(
                      _lifts[i].$1,
                      14,
                      _done[i].$2.isEmpty ? _regular : _semi,
                      _white,
                      maxLines: 1,
                    ),
                  ),
                  RuledCell.drawing(
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: _LoadLine(
                        share: _share[i],
                        moved: _done[i].$2.isNotEmpty,
                      ),
                    ),
                  ),
                  RuledCell.fit(
                    _x(
                      _done[i].$2.isEmpty ? 'same' : _done[i].$2,
                      14,
                      _done[i].$2.isEmpty ? _regular : _semi,
                      _done[i].$2.isEmpty ? AppColors.textLabel : _white,
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        _x('How did it feel?', 16, _semi, _white),
        const SizedBox(height: 10),
        ChoicePills(
          labels: const <String>['Easy', 'Fine', 'Hard', 'All out'],
          selectedIndex: 2,
          onSelected: (_) {},
        ),
        const SizedBox(height: 16),
        const PillButton(label: 'Done', onPressed: _nothing),
      ],
    );
  }
}

/// A lift's kilograms as a length, with a plate on its end if it moved.
class _LoadLine extends StatelessWidget {
  const _LoadLine({required this.share, required this.moved});

  final double share;
  final bool moved;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double length = (box.maxWidth - 6) * share;
          return Stack(
            children: <Widget>[
              Positioned(
                left: 0,
                top: 5.5,
                width: length,
                height: 3,
                child: ColoredBox(
                  color: moved ? _white : AppColors.textTertiary,
                ),
              ),
              Positioned(
                left: length,
                top: 0,
                width: 5,
                height: 14,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: moved ? _white : AppColors.textTertiary,
                    borderRadius: BorderRadius.circular(2),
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

// ================================================================ C, the sheet

enum _Square { planned, done, beat, now }

/// The session as a training log: a row to a lift, a square to a set.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.squares,
    required this.ends,
    this.endHeader = 'kg',
    this.rowHeight = 46,
    this.boldEnd = const <int>{},
    this.onRow,
  });

  /// For each lift, what its three squares say and how they stand.
  final List<List<(String, _Square)>> squares;

  /// What stands at the end of each row.
  final List<String> ends;
  final String endHeader;
  final double rowHeight;
  final Set<int> boldEnd;

  /// The row being lifted now, whose name is bold.
  final int? onRow;

  static const double _cell = 40;
  static const double _gap = 6;
  static const double _end = 62;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 24,
          child: Row(
            children: <Widget>[
              const Spacer(),
              for (int set = 1; set <= 3; set++) ...<Widget>[
                SizedBox(
                  width: _cell,
                  child: _x(
                    '$set',
                    13,
                    _medium,
                    AppColors.textLabel,
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(width: _gap),
              ],
              SizedBox(
                width: _end,
                child: _x(
                  endHeader,
                  13,
                  _medium,
                  AppColors.textLabel,
                  align: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        for (int i = 0; i < squares.length; i++)
          Container(
            height: rowHeight,
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.hairline)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _x(
                      _lifts[i].$1,
                      15,
                      i == onRow ? _bold : _medium,
                      _white,
                      height: 1.15,
                      maxLines: 2,
                    ),
                  ),
                ),
                for (final (String, _Square) square in squares[i]) ...<Widget>[
                  _square(square),
                  const SizedBox(width: _gap),
                ],
                SizedBox(
                  width: _end,
                  child: _x(
                    ends[i],
                    boldEnd.contains(i) ? 15 : 16,
                    boldEnd.contains(i) ? _bold : _regular,
                    ends[i] == 'same' ? AppColors.textLabel : _white,
                    align: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _square((String, _Square) square) {
    final _Square state = square.$2;
    final bool solid = state == _Square.beat;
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
          _ => null,
        },
        borderRadius: BorderRadius.circular(8),
      ),
      child: _x(
        square.$1,
        16,
        state == _Square.planned ? _regular : _bold,
        solid
            ? _ink
            : state == _Square.planned
            ? AppColors.textLabel
            : _white,
      ),
    );
  }
}

/// A button with the sheet's own corners.
Widget _key(String label, {bool filled = true, double height = 58}) {
  return Container(
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: filled ? _white : null,
      border: filled ? null : Border.all(color: AppColors.choiceEdge),
      borderRadius: BorderRadius.circular(12),
    ),
    child: _x(label, 17, _semi, filled ? _ink : _white),
  );
}

/// The squares of the day before anything is lifted.
List<List<(String, _Square)>> _plannedSquares() => <List<(String, _Square)>>[
  for (final (String, int, int, String) lift in _lifts)
    <(String, _Square)>[
      for (int set = 0; set < 3; set++) ('${lift.$3}', _Square.planned),
    ],
];

class _SheetToday extends StatelessWidget {
  const _SheetToday();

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
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    _x('Push', 40, _bold, _white, spacing: -1.2, height: 1.1),
                    _x('Session 3 of 4', 15, _medium, AppColors.textSoft),
                  ],
                ),
                _x('Thursday 14 January', 15, _regular, AppColors.textQuiet),
                const SizedBox(height: 20),
                _Sheet(
                  squares: _plannedSquares(),
                  ends: <String>[
                    for (final (String, int, int, String) lift in _lifts)
                      lift.$4,
                  ],
                  boldEnd: const <int>{0},
                ),
                Container(height: 1, color: AppColors.hairline),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    _chipOutline('Bench +2.5 kg today'),
                    const SizedBox(width: 8),
                    _chipOutline('15 sets'),
                    const SizedBox(width: 8),
                    _chipOutline('55 min'),
                  ],
                ),
                const SizedBox(height: 16),
                _x(
                  'Last Push: 52 min, 124 bpm average, 318 kcal.',
                  14,
                  _regular,
                  AppColors.textLabel,
                ),
                const Spacer(),
                const _WeekSquares(),
                const Spacer(),
                _coachLine('Every set landed, so bench goes up.'),
                const SizedBox(height: 14),
                _key('Start'),
              ],
            ),
          ),
          _tabs(),
        ],
      ),
    );
  }

  Widget _chipOutline(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.choiceEdge),
        borderRadius: BorderRadius.circular(8),
      ),
      child: _x(text, 13, _medium, AppColors.textSoft),
    );
  }
}

/// The week as seven squares: solid when lifted, ringed today.
class _WeekSquares extends StatelessWidget {
  const _WeekSquares();

  /// Day, workout, and how the day stands.
  static const List<(String, String, _Square?)> _days =
      <(String, String, _Square?)>[
        ('M', 'Legs', _Square.beat),
        ('T', 'Pull', _Square.beat),
        ('W', '', null),
        ('T', 'Push', _Square.now),
        ('F', '', null),
        ('S', 'Legs', _Square.planned),
        ('S', '', null),
      ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (final (int, (String, String, _Square?)) day
            in _days.indexed) ...<Widget>[
          if (day.$1 > 0) const SizedBox(width: 6),
          Expanded(child: _day(day.$2)),
        ],
      ],
    );
  }

  Widget _day((String, String, _Square?) day) {
    final _Square? state = day.$3;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _x(
          day.$1,
          13,
          state == _Square.now ? _bold : _medium,
          state == _Square.now ? _white : AppColors.textLabel,
        ),
        const SizedBox(height: 6),
        Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: state == _Square.beat ? _white : null,
            border: switch (state) {
              _Square.now => Border.all(color: _white, width: 2.5),
              _Square.planned => Border.all(color: AppColors.choiceEdge),
              _ => null,
            },
            borderRadius: BorderRadius.circular(8),
          ),
          child: state == null
              ? Container(width: 8, height: 1.5, color: AppColors.textTertiary)
              : _x(
                  day.$2,
                  13,
                  _semi,
                  state == _Square.beat
                      ? _ink
                      : state == _Square.now
                      ? _white
                      : AppColors.textLabel,
                ),
        ),
      ],
    );
  }
}

class _SheetSet extends StatelessWidget {
  const _SheetSet();

  @override
  Widget build(BuildContext context) {
    final List<List<(String, _Square)>> squares = _plannedSquares();
    squares[0] = <(String, _Square)>[
      ('8', _Square.beat),
      ('8', _Square.now),
      ('8', _Square.planned),
    ];

    return _Page(
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _x('Push', 17, _semi, _white),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.favorite_border,
                  size: 16,
                  color: AppColors.textBody,
                ),
                const SizedBox(width: 5),
                _x('128', 16, _semi, _white),
                const SizedBox(width: 16),
                _x('12:40', 16, _medium, AppColors.textBody),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Sheet(
          squares: squares,
          ends: <String>[
            for (final (String, int, int, String) lift in _lifts) lift.$4,
          ],
          rowHeight: 42,
          onRow: 0,
          boldEnd: const <int>{0},
        ),
        Container(height: 1, color: AppColors.hairline),
        const Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 34),
            child: _FormDrawing(ground: AppColors.groundLive),
          ),
        ),
        _x('Bench press, set 2 of 3', 18, _semi, _white),
        const SizedBox(height: 2),
        _x('Last time 60 kg for 8, 8, 8.', 15, _regular, AppColors.textQuiet),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(child: _dial('Weight', '62.5', 'kg')),
            const SizedBox(width: 10),
            Expanded(child: _dial('Reps', '8', '')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(flex: 3, child: _key('Log set')),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: _key('Rest 2:00', filled: false)),
          ],
        ),
      ],
    );
  }

  /// A figure with a minus and a plus beside it.
  Widget _dial(String label, String figure, String unit) {
    Widget step(IconData icon) => Container(
      width: 40,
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
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _x(label, 13, _medium, AppColors.textLabel),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              _x(figure, 44, _semi, _white, spacing: -1.2, height: 1.15),
              if (unit.isNotEmpty) ...<Widget>[
                const SizedBox(width: 5),
                _x(unit, 15, _medium, AppColors.textLabel),
              ],
            ],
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
}

class _SheetFinished extends StatelessWidget {
  const _SheetFinished();

  @override
  Widget build(BuildContext context) {
    return _Page(
      color: AppColors.ground,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            _x('Push, done', 30, _bold, _white, spacing: -0.8, height: 1.1),
            const Spacer(),
            const Icon(Icons.close, size: 22, color: _white),
          ],
        ),
        _x(
          '52:10.  15 sets.  4,498 kg lifted.',
          15,
          _regular,
          AppColors.textQuiet,
        ),
        const SizedBox(height: 12),
        _Sheet(
          squares: <List<(String, _Square)>>[
            for (final (List<int>, String) lift in _done)
              <(String, _Square)>[
                for (final int reps in lift.$1)
                  ('$reps', lift.$2.isEmpty ? _Square.done : _Square.beat),
              ],
          ],
          ends: <String>[
            for (final (List<int>, String) lift in _done)
              lift.$2.isEmpty ? 'same' : lift.$2,
          ],
          endHeader: 'vs last',
          rowHeight: 40,
          boldEnd: <int>{
            for (int i = 0; i < _done.length; i++)
              if (_done[i].$2.isNotEmpty) i,
          },
        ),
        Container(height: 1, color: AppColors.hairline),
        const SizedBox(height: 14),
        const SizedBox(
          height: 104,
          child: CustomPaint(painter: _HeartPainter(whole: true)),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _x('124 bpm average', 14, _medium, AppColors.textLabel),
            _x('156 highest', 14, _medium, AppColors.textLabel),
            _x('318 kcal', 14, _medium, AppColors.textLabel),
          ],
        ),
        const Spacer(),
        Row(
          children: <Widget>[
            const CoachBadge(),
            const SizedBox(width: 11),
            Expanded(child: _x(_finding, 18, _semi, _white)),
          ],
        ),
        const SizedBox(height: 6),
        _x(_findingBody, 15, _regular, AppColors.textBody, height: 1.4),
        const SizedBox(height: 14),
        _x('How did it feel?', 15, _semi, _white),
        const SizedBox(height: 8),
        Row(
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
                    choice.$2,
                    15,
                    _semi,
                    choice.$1 == 2 ? _ink : _white,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _key('Done'),
      ],
    );
  }
}
