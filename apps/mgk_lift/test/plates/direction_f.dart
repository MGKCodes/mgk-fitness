/// Lift in direction F: the look Run 2.0.0 took, drawn for lifting.
///
/// A sketch for a design call, not the app. Every screen here is drawn from
/// the shared pieces in `packages/mgk_ui` with figures typed into this file,
/// so the look can be agreed before a real screen is rebuilt. What is private
/// here is what belongs to Lift: the week strip, the form drawing of a lift
/// and the mark that says a lift moved.
///
/// Three things on these plates are not in the app yet, and each is a
/// decision of its own: the coach as a tab, heart rate and energy from Apple
/// Health, and the question after a session.
///
/// Like every plate, nothing here asserts and nothing in `lib/` reads it.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/direction_f.dart
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

void main() {
  testWidgets('L1 Today', (WidgetTester tester) async {
    await plate(tester, 'l-1-today', const _Today());
  });

  testWidgets('L2 A set', (WidgetTester tester) async {
    await plate(tester, 'l-2-set', const _Set());
  });

  testWidgets('L2 A set, the narrowest phone', (WidgetTester tester) async {
    await plate(tester, 'l-2-set-small', const _Set(), size: kSmallPhone);
  });

  testWidgets('L3 Resting', (WidgetTester tester) async {
    await plate(tester, 'l-3-rest', const _Rest());
  });

  testWidgets('L4 Finished', (WidgetTester tester) async {
    await plate(tester, 'l-4-finished', const _Finished());
  });

  testWidgets('L5 Plan', (WidgetTester tester) async {
    await plate(tester, 'l-5-plan', const _Plan());
  });

  testWidgets('L6 Coach', (WidgetTester tester) async {
    await plate(tester, 'l-6-coach', const _Coach());
  });

  testWidgets('L7 You', (WidgetTester tester) async {
    await plate(tester, 'l-7-you', const _You());
  });

  testWidgets('L8 Health is asked for', (WidgetTester tester) async {
    await plate(tester, 'l-8-health', const _HealthAsk());
  });
}

// ---------------------------------------------------------------- the week

const AssetImage _windowPhoto = AssetImage(
  'assets/images/backgrounds/hero_sign_in.webp',
);
const AssetImage _rackPhoto = AssetImage(
  'assets/images/backgrounds/hero_paywall.webp',
);
const AssetImage _floorPhoto = AssetImage(
  'assets/images/backgrounds/hero_home.webp',
);
const AssetImage _duskPhoto = AssetImage(
  'assets/images/backgrounds/hero_track.webp',
);

enum _DayState { rest, done, today, next }

/// Day, date, workout, sets planned, sets done, state.
const List<(String, int, String, String, String, _DayState)> _week =
    <(String, int, String, String, String, _DayState)>[
      ('Mon', 11, 'Legs', '16', '16', _DayState.done),
      ('Tue', 12, 'Pull', '15', '15', _DayState.done),
      ('Wed', 13, 'Rest', '', '', _DayState.rest),
      ('Thu', 14, 'Push', '15', '', _DayState.today),
      ('Fri', 15, 'Rest', '', '', _DayState.rest),
      ('Sat', 16, 'Legs', '16', '', _DayState.next),
      ('Sun', 17, 'Rest', '', '', _DayState.rest),
    ];

/// Lift, sets and reps, weight. The first is the one that moves today.
const List<(String, String, String)> _lifts = <(String, String, String)>[
  ('Bench press', '3 \u00D7 8', '62.5 kg'),
  ('Incline dumbbell press', '3 \u00D7 10', '22 kg'),
  ('Shoulder press', '3 \u00D7 8', '40 kg'),
  ('Cable fly', '3 \u00D7 12', '15 kg'),
  ('Triceps pushdown', '3 \u00D7 12', '25 kg'),
];

/// Lift, its best set today, and what that is against last time.
const List<(String, String, String)> _done = <(String, String, String)>[
  ('Bench press', '62.5 \u00D7 8', '+2.5 kg'),
  ('Incline dumbbell press', '22 \u00D7 10', 'same'),
  ('Shoulder press', '40 \u00D7 8', '+1 rep'),
  ('Cable fly', '15 \u00D7 12', 'same'),
  ('Triceps pushdown', '25 \u00D7 12', '+2 reps'),
];

const String _question =
    'My shoulder is sore on shoulder press. What can I do instead?';
const String _answer =
    'Swap it for a landmine press for two weeks. It loads the shoulder at an '
    'easier angle and keeps the pressing in your week. If it hurts at rest, '
    'get it looked at.';

// ---------------------------------------------------------------- pieces

const FontWeight _light = FontWeight.w300;
const FontWeight _regular = FontWeight.w400;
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

/// A row of a table with a name on the left and one figure on the right.
RuledRow _figureRow(String label, String figure, {double height = 48}) {
  return RuledRow(
    height: height,
    cells: <RuledCell>[
      RuledCell(_t(label, 16, _medium, AppColors.textLabel)),
      RuledCell.fit(
        _t(figure, 22, _light, AppColors.textPrimary, tabular: true),
      ),
    ],
  );
}

// ---------------------------------------------------------------- L1 Today

class _Today extends StatelessWidget {
  const _Today();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: PhotoGround(
        image: _windowPhoto,
        ground: AppColors.groundPhoto,
        // The lifter stands in the top of the screen, head clear of the date
        // and legs going down into the dark the table sits on.
        height: 470,
        alignment: const Alignment(0, 0.15),
        scrim: const <ScrimStop>[
          (0, 0.72),
          (0.16, 0.34),
          (0.3, 0.05),
          (0.48, 0.2),
          (0.7, 0.9),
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
                  _t('Session 3 of 4', 15, _medium, AppColors.textSoft),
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
                  _t('Push, 5 lifts', 17, _semi, AppColors.textPrimary),
                  const ThinNumeral(
                    '62.5',
                    unit: 'kg',
                    semanticsLabel: 'Bench press, 62.5 kilograms',
                  ),
                  const SizedBox(height: 10),
                  _liftsTable(),
                  const SizedBox(height: 18),
                  const PillButton(label: 'Start', onPressed: _nothing),
                  const SizedBox(height: AppSpacing.md),
                  const CoachBar(
                    line: 'Every set landed, so bench goes up.',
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

  Widget _liftsTable() {
    return RuledTable(
      rows: <RuledRow>[
        for (int i = 0; i < _lifts.length; i++)
          RuledRow(
            height: 36,
            cells: <RuledCell>[
              RuledCell(
                _t(
                  _lifts[i].$1,
                  16,
                  i == 0 ? _semi : _regular,
                  AppColors.textPrimary,
                ),
              ),
              RuledCell.end(
                64,
                _t(
                  _lifts[i].$2,
                  15,
                  _regular,
                  i == 0 ? AppColors.textPrimary : AppColors.textQuiet,
                  tabular: true,
                ),
              ),
              RuledCell.end(
                76,
                _t(
                  _lifts[i].$3,
                  17,
                  i == 0 ? _semi : _light,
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

/// The week in one line: a letter, a mark and the workout for each day.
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
          state == _DayState.today ? FontWeight.w700 : _medium,
          color,
        ),
        const SizedBox(height: 6),
        SizedBox(height: 10, child: Center(child: mark)),
        const SizedBox(height: 6),
        _t(state == _DayState.rest ? ' ' : day.$3, 13, _semi, color),
      ],
    );
  }
}

// ---------------------------------------------------------------- L2 A set

/// The two form frames of a lift, as white line on the dark ground.
///
/// The library's drawings are black line on white. Each is turned over, to
/// white line on black, and the black is lifted to the ground it sits on.
class _FormDrawing extends StatelessWidget {
  const _FormDrawing();

  static const double _least = 110;

  /// Lifts the black paper, once turned over, to the ground's own grey, so
  /// no edge of the drawing's square shows. One filter round both frames, and
  /// clipped: a filter's layer is not held to its child, and a second one
  /// paints its grey over the first frame.
  static const ColorFilter _onGround = ColorFilter.mode(
    AppColors.groundLive,
    BlendMode.lighten,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < _least) return const SizedBox.shrink();
        final double side = math.min(
          box.maxHeight - 28,
          (box.maxWidth - 2 * AppSpacing.screen - 12) / 2,
        );
        return Center(
          child: ClipRect(
            child: ColorFiltered(
              colorFilter: _onGround,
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
                      color: AppColors.textPrimary,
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

/// The frame of a screen used mid-session: what you are on, the clock, a bar
/// to a set, something in the middle, and the foot.
class _Live extends StatelessWidget {
  const _Live({
    required this.heading,
    required this.clock,
    required this.completed,
    required this.current,
    required this.middle,
    required this.foot,
  });

  final String heading;
  final String clock;
  final int completed;
  final double current;
  final Widget middle;
  final List<Widget> foot;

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
                      _t(heading, 16, _semi, AppColors.textPrimary),
                      _t(clock, 16, _medium, AppColors.textBody, tabular: true),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SegmentProgress(
                    total: 3,
                    completed: completed,
                    current: current,
                  ),
                ],
              ),
            ),
            Expanded(child: middle),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screen,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: foot,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Set extends StatelessWidget {
  const _Set();

  @override
  Widget build(BuildContext context) {
    return _Live(
      heading: 'Set 2 of 3',
      clock: '12:40',
      completed: 1,
      current: 0.5,
      middle: const _FormDrawing(),
      foot: <Widget>[
        _t('Bench press', 16, _medium, AppColors.textLabel),
        const ThinNumeral(
          '62.5',
          scale: NumeralScale.live,
          unit: 'kg',
          semanticsLabel: '62.5 kilograms',
        ),
        _t(
          '8 reps. Last time 60 kg for 8, 8, 8.',
          17,
          _medium,
          AppColors.textPrimary,
          line: 24,
        ),
        const SizedBox(height: AppSpacing.lg),
        RuledTable(
          rows: <RuledRow>[
            _figureRow('Set 1', '62.5 \u00D7 8'),
            _figureRow('Then', 'rest 2:00'),
            _figureRow('Heart rate', '128'),
          ],
        ),
        const SizedBox(height: 22),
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
    );
  }
}

// ---------------------------------------------------------------- L3 Resting

/// Heart rate across the session so far: up in a set, down in the rest.
///
/// Drawn from what the phone has heard since Start. Nothing here is kept
/// after the session but the average and the highest.
class _HeartTrace extends StatelessWidget {
  const _HeartTrace();

  static const double _least = 130;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        if (box.maxHeight < _least) return const SizedBox.shrink();
        return const Padding(
          padding: EdgeInsets.only(top: 26, bottom: 30),
          child: CustomPaint(painter: _HeartPainter()),
        );
      },
    );
  }
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter();

  static const Size _box = Size(390, 210);

  /// Where along the session, and beats a minute.
  static const List<(double, double)> _beats = <(double, double)>[
    (24, 96),
    (52, 98),
    (80, 103),
    (100, 126),
    (120, 145),
    (134, 150),
    (152, 139),
    (176, 125),
    (200, 117),
    (226, 112),
    (246, 118),
    (262, 139),
    (278, 153),
    (290, 156),
    (302, 151),
    (318, 144),
    (332, 141),
  ];

  /// The two sets done, as spans along the session.
  static const List<(double, double)> _sets = <(double, double)>[
    (84, 134),
    (242, 290),
  ];

  static Offset _at((double, double) beat) =>
      Offset(beat.$1, 176 - (beat.$2 - 90) * 2.3);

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

    // A bar under each set, so a rise reads as the set that made it.
    final Paint bar = Paint()
      ..color = AppColors.elevated
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final (double, double) set in _sets) {
      canvas.drawLine(Offset(set.$1, 196), Offset(set.$2, 196), bar);
    }

    final Path trace = Path()
      ..moveTo(_at(_beats.first).dx, _at(_beats.first).dy);
    for (int i = 1; i < _beats.length - 1; i++) {
      final Offset here = _at(_beats[i]);
      final Offset next = _at(_beats[i + 1]);
      trace.quadraticBezierTo(
        here.dx,
        here.dy,
        (here.dx + next.dx) / 2,
        (here.dy + next.dy) / 2,
      );
    }
    final Offset now = _at(_beats.last);
    trace.lineTo(now.dx, now.dy);

    canvas.drawPath(
      trace,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.textPrimary,
    );
    canvas.drawCircle(now, 6, Paint()..color = AppColors.textPrimary);
  }

  @override
  bool shouldRepaint(_HeartPainter oldDelegate) => false;
}

class _Rest extends StatelessWidget {
  const _Rest();

  @override
  Widget build(BuildContext context) {
    return _Live(
      heading: 'Set 2 of 3 done',
      clock: '14:05',
      completed: 2,
      current: 0,
      middle: const _HeartTrace(),
      foot: <Widget>[
        _t('Rest', 16, _medium, AppColors.textLabel),
        const ThinNumeral(
          '1:24',
          scale: NumeralScale.live,
          semanticsLabel: '1 minute 24 seconds of rest left',
        ),
        _t(
          'Next: set 3, 62.5 kg for 8.',
          17,
          _medium,
          AppColors.textPrimary,
          line: 24,
        ),
        const SizedBox(height: AppSpacing.lg),
        RuledTable(
          rows: <RuledRow>[
            _figureRow('Set 2', '62.5 \u00D7 8'),
            _figureRow('Heart rate', '141'),
            _figureRow('Highest this set', '156'),
            _figureRow('After this', 'Incline press'),
          ],
        ),
        const SizedBox(height: 22),
        const Row(
          children: <Widget>[
            Expanded(
              child: PillButton(
                label: 'Start set 3',
                size: PillButtonSize.live,
                onPressed: _nothing,
              ),
            ),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: PillButton(
                label: '+30 s',
                size: PillButtonSize.live,
                kind: PillButtonKind.quiet,
                onPressed: _nothing,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- L4 Finished

class _Finished extends StatelessWidget {
  const _Finished();

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return Material(
      child: PhotoGround(
        image: _rackPhoto,
        height: 300,
        // Below the crossbar, whose lettering is not real lettering.
        alignment: const Alignment(0, 0.1),
        scrim: const <ScrimStop>[(0, 0.3), (0.5, 0.1), (1, 1)],
        child: Stack(
          children: <Widget>[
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
                  _t('Push', 17, _semi, AppColors.textPrimary),
                  const ThinNumeral(
                    '4498',
                    scale: NumeralScale.result,
                    unit: 'kg lifted',
                    semanticsLabel: '4,498 kilograms lifted',
                  ),
                  Row(
                    children: <Widget>[
                      for (final (int, String) figure in const <String>[
                        '52:10',
                        '15 sets',
                        '124 bpm',
                        '318 kcal',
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
                          'Bench press went up.',
                          style: AppType.finding,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '62.5 kg for 8, 8 and 7. One more rep on the last set '
                    'and it moves to 65.',
                    style: AppType.body,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _doneTable(),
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

  Widget _doneTable() {
    return RuledTable(
      rows: <RuledRow>[
        for (final (String, String, String) lift in _done)
          RuledRow(
            height: 34,
            cells: <RuledCell>[
              RuledCell(
                _t(
                  lift.$1,
                  15,
                  lift == _done.first ? _semi : _regular,
                  AppColors.textPrimary,
                ),
              ),
              RuledCell.end(
                78,
                _t(lift.$2, 15, _regular, AppColors.textBody, tabular: true),
              ),
              RuledCell.end(
                70,
                _t(
                  lift.$3,
                  15,
                  lift.$3 == 'same' ? _regular : _semi,
                  lift.$3 == 'same'
                      ? AppColors.textLabel
                      : AppColors.textPrimary,
                  tabular: true,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- L5 Plan

class _Plan extends StatelessWidget {
  const _Plan();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: PhotoGround(
        image: _floorPhoto,
        height: 360,
        opacity: 0.6,
        scrim: const <ScrimStop>[(0, 0.6), (0.4, 0.55), (1, 1)],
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
                  Text('Your week', style: AppType.title),
                  const SizedBox(height: 2),
                  _t(
                    'Push, pull and legs twice. 4 sessions.',
                    16,
                    _regular,
                    AppColors.textSoft,
                  ),
                ],
              ),
            ),
            Positioned(left: 0, right: 0, top: 146, child: _weekTable()),
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: IconTabBar.heightOf(context) + 14,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  PillButton(
                    label: 'Edit the week',
                    size: PillButtonSize.compact,
                    kind: PillButtonKind.quiet,
                    onPressed: _nothing,
                  ),
                  SizedBox(height: AppSpacing.md),
                  CoachBar(
                    line: 'Chest is trained once this week.',
                    onTap: _nothing,
                  ),
                ],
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
          RuledCell.end(44, _t('Sets', 13, _medium, AppColors.textBody)),
          RuledCell.end(52, _t('Done', 13, _medium, AppColors.textBody)),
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
              _t('62', 16, _light, AppColors.textPrimary, tabular: true),
            ),
            RuledCell.end(
              52,
              _t('31', 16, _semi, AppColors.textPrimary, tabular: true),
            ),
          ],
        ),
      ],
    );
  }

  RuledRow _day((String, int, String, String, String, _DayState) day) {
    final _DayState state = day.$6;
    final bool today = state == _DayState.today;
    final bool lifted = state == _DayState.done;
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
                today || lifted ? _semi : _medium,
                rest ? AppColors.textLabel : AppColors.textPrimary,
              ),
              if (today) ...<Widget>[
                const SizedBox(height: 1),
                _t('Bench up to 62.5 kg', 14, _regular, AppColors.textBody),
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
            lifted ? AppColors.textLabel : AppColors.textPrimary,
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

// ---------------------------------------------------------------- L6 Coach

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
    final double composerFoot = IconTabBar.heightOf(context) + 14;

    return Material(
      child: PhotoGround(
        image: _duskPhoto,
        opacity: 0.5,
        scrim: const <ScrimStop>[(0, 0.4), (0.3, 0.8), (0.5, 1), (1, 1)],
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
                    'Checked your last 4 push sessions',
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
                          label: 'Keep it',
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

    RuledRow row(String label, String now, String instead) {
      return RuledRow(
        height: 44,
        cells: <RuledCell>[
          RuledCell.label(64, _t(label, 15, _medium, AppColors.textLabel)),
          RuledCell(_t(now, 16, _light, quiet, tabular: true)),
          RuledCell(_t(instead, 16, _semi, white, tabular: true)),
        ],
      );
    }

    return RuledTable(
      header: RuledHeader(
        cells: <RuledCell>[
          RuledCell.label(64, _t('Push', 14, _medium, quiet)),
          RuledCell(_t('Now', 14, _medium, quiet)),
          RuledCell(_t('Instead', 14, _medium, quiet)),
        ],
      ),
      rows: <RuledRow>[
        row('Lift', 'Shoulder press', 'Landmine press'),
        row('Sets', '3 \u00D7 8', '3 \u00D7 10'),
        row('Weight', '40 kg', '30 kg'),
      ],
    );
  }
}

// ---------------------------------------------------------------- L7 You

class _You extends StatelessWidget {
  const _You();

  static const List<(String, String)> _weekFigures = <(String, String)>[
    ('Sessions', '2 of 4'),
    ('Time lifting', '1 h 47'),
    ('Active energy', '641 kcal'),
    ('Heart rate, average', '122'),
  ];

  static const List<(String, String)> _health = <(String, String)>[
    ('Heart rate in a session', 'On'),
    ('Active energy', 'On'),
    ('Save workouts to Health', 'On'),
    ('Body weight', 'On'),
  ];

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text('You', style: AppType.title),
                    const Icon(
                      Icons.settings_outlined,
                      size: 24,
                      color: AppColors.textSoft,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _t('Body weight', 16, _medium, AppColors.textLabel),
                const ThinNumeral(
                  '78.4',
                  unit: 'kg',
                  semanticsLabel: 'Body weight, 78.4 kilograms',
                ),
                _t(
                  'From Health. Down 0.6 kg in 4 weeks.',
                  15,
                  _regular,
                  AppColors.textBody,
                ),
                const SizedBox(height: 22),
                RuledTable(
                  header: RuledHeader(
                    cells: <RuledCell>[
                      RuledCell(
                        _t('This week', 13, _medium, AppColors.textBody),
                      ),
                    ],
                  ),
                  rows: <RuledRow>[
                    for (final (String, String) row in _weekFigures)
                      _figureRow(row.$1, row.$2, height: 44),
                  ],
                ),
                const SizedBox(height: 22),
                RuledTable(
                  header: RuledHeader(
                    cells: <RuledCell>[
                      RuledCell(
                        _t('Apple Health', 13, _medium, AppColors.textBody),
                      ),
                    ],
                  ),
                  rows: <RuledRow>[
                    for (final (String, String) row in _health)
                      RuledRow(
                        height: 44,
                        cells: <RuledCell>[
                          RuledCell(
                            _t(row.$1, 16, _regular, AppColors.textPrimary),
                          ),
                          RuledCell.fit(
                            _t(row.$2, 15, _medium, AppColors.textLabel),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          _tabs(3),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- L8 Health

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
    return Material(
      child: PhotoGround(
        image: _rackPhoto,
        height: 330,
        alignment: const Alignment(0, 0.2),
        scrim: const <ScrimStop>[(0, 0.35), (0.5, 0.2), (1, 1)],
        child: Stack(
          children: <Widget>[
            Positioned(
              left: AppSpacing.screen,
              right: AppSpacing.screen,
              bottom: screenFoot(context, least: 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('Heart rate and calories', style: AppType.title),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Lift can show your heart rate while you train and what '
                    'a session burned. It needs a watch, a strap or earbuds '
                    'that measure heart rate.',
                    style: AppType.body,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  RuledTable(
                    rows: <RuledRow>[
                      for (final (String, String) row in _read)
                        RuledRow(
                          height: 44,
                          cells: <RuledCell>[
                            RuledCell(
                              _t(row.$1, 16, _medium, AppColors.textPrimary),
                            ),
                            RuledCell.fit(
                              _t(row.$2, 15, _regular, AppColors.textQuiet),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'These figures stay on this phone. They are not backed '
                    'up and your coach does not see them.',
                    style: AppType.body,
                  ),
                  const SizedBox(height: 22),
                  const PillButton(
                    label: 'Connect Apple Health',
                    onPressed: _nothing,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const PillButton(
                    label: 'Not now',
                    kind: PillButtonKind.quietOnPhoto,
                    onPressed: _nothing,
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
