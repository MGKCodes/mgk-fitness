/// Design direction F for Run 2.0.0, drawn in the app's own engine.
///
/// Row F is direction A's layout with direction B's tables: a full photograph
/// and one thin numeral lead each still screen, with no cards and white pill
/// buttons, and the session's steps, the week, the reps and a change the coach
/// proposes are ruled tables. The sketch it follows, size for size, is the
/// block headed "F" in `design/run-2.0.0/directions.py`.
///
/// **Nothing here is the app.** These are five throwaway screens with the
/// same training day typed into each, so the direction can be judged in
/// Flutter's own text and image code before any real screen is rebuilt
/// (package U2 in `docs/run-2.0.0.md`). Every widget is private to this file
/// and nothing in `lib/` or `packages/mgk_ui` reads it.
///
/// **Where a value has no token it is written out, on purpose.** The next
/// package turns those into design-system pieces, and it can only do that from
/// a list. The palette class below is that list for colour; sizes and radii
/// that the scales lack are literals at the place they are used.
///
/// Three places leave the sketch, each for a rule the sketch broke:
///
/// - The week strip on Today is 13 points, not 12. Nothing in 2.0.0 is under
///   13.
/// - The tab bar and the controls at the foot of a screen sit above the home
///   indicator. The sketch was drawn on a phone with no safe areas.
/// - Running drops its map on a phone too short to show one, and keeps the
///   pace figure and both buttons at full size.
///
/// Regenerate with:
///
///     flutter test test/plates/direction_f.dart
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

void main() {
  testWidgets('F1 Today', (WidgetTester tester) async {
    await plate(tester, 'f-1-today', const _Today());
  });

  testWidgets('F2 Plan', (WidgetTester tester) async {
    await plate(tester, 'f-2-plan', const _Plan());
  });

  testWidgets('F3 Running', (WidgetTester tester) async {
    await plate(tester, 'f-3-running', const _Running());
  });

  testWidgets('F3 Running, the narrowest phone', (WidgetTester tester) async {
    await plate(
      tester,
      'f-3-running-small',
      const _Running(),
      size: kSmallPhone,
    );
  });

  testWidgets('F3 Running, the widest phone', (WidgetTester tester) async {
    await plate(tester, 'f-3-running-max', const _Running(), size: kMaxPhone);
  });

  testWidgets('F4 Finished', (WidgetTester tester) async {
    await plate(tester, 'f-4-finished', const _Finished());
  });

  testWidgets('F5 Coach', (WidgetTester tester) async {
    await plate(tester, 'f-5-coach', const _Coach());
  });
}

// ---------------------------------------------------------------- the day

const String _summaryPhoto = 'assets/images/backgrounds/summary.jpg';
const String _onboardingPhoto = 'assets/images/backgrounds/onboarding.jpg';
const String _inRunPhoto = 'assets/images/backgrounds/in-run.jpg';

/// The road with nobody on it, for the screen after a run. It is wide, where
/// the other three are upright, because it only ever fills a band.
const String _finishedPhoto = 'assets/images/backgrounds/finished.jpg';

/// All three photographs are 768 by 1344.
const double _photoHeightPerWidth = 1344 / 768;

/// The width the sketch was drawn at. A photograph is placed by this, so the
/// runner in it stays where the sketch put him on a wider phone.
const double _sketchWidth = 390;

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

// ---------------------------------------------------------------- colour

/// Every colour the direction uses, with the token where one fits.
///
/// The ones written as numbers have no token in `AppColors`.
abstract final class _Ink {
  /// Figures, headings, the fill of a main button.
  static const Color white = AppColors.textPrimary;

  /// Text on a white button or a white bubble.
  static const Color onWhite = AppColors.onPrimary;

  /// Four text greys, lightest first. `AppColors` has two, both darker.
  static const Color soft = Color(0xFFE3E5E8);
  static const Color body = Color(0xFFD5D8DD);
  static const Color quiet = Color(0xFFC9CDD3);
  static const Color label = Color(0xFFA9AFB9);

  /// Marks and edges that are not text.
  static const Color mark = AppColors.textTertiary;
  static const Color choiceEdge = Color(0xFF5A5F68);

  /// The hairline of every table.
  static const Color rule = Color.fromRGBO(255, 255, 255, 0.2);

  /// Today's row in the week.
  static const Color todayRow = Color.fromRGBO(255, 255, 255, 0.14);

  /// The coach's line, and the field you write to it in.
  static const Color lineEdge = Color.fromRGBO(255, 255, 255, 0.22);
  static const Color lineFill = Color.fromRGBO(0, 0, 0, 0.34);
  static const Color fieldFill = Color.fromRGBO(0, 0, 0, 0.4);

  /// The second button of a pair. The sketch has #2E2E2E and #3A3A3A.
  static const Color secondFill = AppColors.surface;
  static const Color secondFillOnPhoto = AppColors.elevated;

  /// The part of the rep bar not yet run. The sketch has #4A4A4A.
  static const Color notYet = AppColors.elevated;

  /// Streets on the map. The sketch has #2B2B2B.
  static const Color street = AppColors.surface;

  /// Three grounds, all darker than `AppColors.bg`.
  static const Color groundToday = Color(0xFF0A0A0A);
  static const Color ground = Color(0xFF0E0E0E);
  static const Color groundRunning = Color(0xFF121212);
}

/// The margin at both sides of every screen. `AppSpacing` stops at 20 and
/// starts again at 32.
const double _margin = 24;

// ---------------------------------------------------------------- pieces

/// One run of text, with nothing inherited.
///
/// The theme's body style carries Material's own tracking and line height,
/// and a plate that picked those up would be judging the wrong letterforms.
/// The assert is the 13 point floor.
Widget _t(
  String text,
  double size,
  FontWeight weight,
  Color color, {
  double tracking = 0,
  double? line,
  bool tabular = false,
  TextAlign? align,
  bool wrap = true,
}) {
  assert(size >= 13, 'Nothing in 2.0.0 is set under 13 points.');
  return Text(
    text,
    textAlign: align,
    softWrap: wrap,
    overflow: wrap ? null : TextOverflow.visible,
    style: TextStyle(
      inherit: false,
      fontFamily: AppTheme.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: tracking,
      height: line == null ? null : line / size,
      leadingDistribution: TextLeadingDistribution.even,
      fontFeatures: tabular
          ? const <FontFeature>[FontFeature.tabularFigures()]
          : null,
      decoration: TextDecoration.none,
      textBaseline: TextBaseline.alphabetic,
    ),
  );
}

/// A scrim over a photograph: one colour, clear to solid down the screen.
LinearGradient _scrim(Color ground, List<(double, double)> stops) {
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      for (final (double, double) stop in stops)
        ground.withValues(alpha: stop.$2),
    ],
    stops: <double>[for (final (double, double) stop in stops) stop.$1],
  );
}

/// The foot of a screen: the home indicator's inset, or [least] where a phone
/// has none.
double _foot(BuildContext context, double least) {
  return math.max(MediaQuery.paddingOf(context).bottom, least);
}

class _Screen extends StatelessWidget {
  const _Screen({required this.ground, required this.children});

  final Color ground;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ground,
      child: Stack(fit: StackFit.expand, children: children),
    );
  }
}

/// A row of a ruled table: a hairline above, and below as well on the last.
class _Ruled extends StatelessWidget {
  const _Ruled({
    required this.height,
    required this.children,
    this.last = false,
  });

  final double height;
  final List<Widget> children;
  final bool last;

  @override
  Widget build(BuildContext context) {
    const BorderSide side = BorderSide(color: _Ink.rule);
    return Container(
      constraints: BoxConstraints(minHeight: height + (last ? 2 : 1)),
      decoration: BoxDecoration(
        border: Border(top: side, bottom: last ? side : BorderSide.none),
      ),
      child: Row(children: children),
    );
  }
}

/// A figure at the right of a table, in a column of its own width.
Widget _cell(double width, Widget child) {
  return SizedBox(width: width, child: child);
}

/// A pill button. White with dark text is the one to press.
class _Pill extends StatelessWidget {
  const _Pill(
    this.label, {
    this.height = 56,
    this.fill = _Ink.white,
    this.ink = _Ink.onWhite,
  });

  final String label;
  final double height;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: height),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: _t(label, 17, FontWeight.w600, ink),
    );
  }
}

/// The coach's mark: its letter on a white rounded square.
class _CoachLetter extends StatelessWidget {
  const _CoachLetter({this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _Ink.white,
        borderRadius: BorderRadius.circular((size / 3).floorToDouble()),
      ),
      child: _t(
        'C',
        (size * 0.52).floorToDouble(),
        FontWeight.w800,
        _Ink.onWhite,
      ),
    );
  }
}

/// One line from the coach, which opens the conversation on that subject.
class _CoachLine extends StatelessWidget {
  const _CoachLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.only(left: 13, right: 18),
      decoration: BoxDecoration(
        color: _Ink.lineFill,
        border: Border.all(color: _Ink.lineEdge),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        children: <Widget>[
          const _CoachLetter(),
          const SizedBox(width: 11),
          Expanded(child: _t(text, 15, FontWeight.w500, _Ink.white)),
        ],
      ),
    );
  }
}

/// The four tabs.
class _Tabs extends StatelessWidget {
  const _Tabs(this.on);

  final int on;

  static const List<(IconData, String)> _tabs = <(IconData, String)>[
    (Icons.home_outlined, 'Today'),
    (Icons.calendar_month_outlined, 'Plan'),
    (Icons.forum_outlined, 'Coach'),
    (Icons.person_outline, 'You'),
  ];

  /// The room the bar takes, home indicator included.
  static double heightOf(BuildContext context) => 6 + 52 + _foot(context, 20);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, _foot(context, 20)),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < _tabs.length; i++)
            Expanded(
              child: SizedBox(
                height: 52,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      _tabs[i].$1,
                      size: 22,
                      color: i == on ? _Ink.white : _Ink.label,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _t(
                      _tabs[i].$2,
                      13,
                      i == on ? FontWeight.w600 : FontWeight.w500,
                      i == on ? _Ink.white : _Ink.label,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A photograph laid across the top of a screen at the screen's width.
///
/// [top] is where the sketch put it, at the sketch's width. [show] is how much
/// of its height is kept, from its top edge down.
class _Photo extends StatelessWidget {
  const _Photo(
    this.asset, {
    this.top = 0,
    this.show,
    this.opacity = 1,
    this.alignment = Alignment.topCenter,
  });

  final String asset;
  final double top;
  final double? show;
  final double opacity;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    return Positioned(
      left: 0,
      top: top * width / _sketchWidth,
      width: width,
      height: show ?? width * _photoHeightPerWidth,
      child: Opacity(
        opacity: opacity,
        child: Image.asset(asset, fit: BoxFit.cover, alignment: alignment),
      ),
    );
  }
}

// ---------------------------------------------------------------- F1 Today

class _Today extends StatelessWidget {
  const _Today();

  /// How far up the sketch lifts the photograph, so the runner stands between
  /// the date and the session.
  static const double _lift = -246;

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final double photoFoot =
        width * _photoHeightPerWidth + _lift * width / _sketchWidth;

    return _Screen(
      ground: _Ink.groundToday,
      children: <Widget>[
        const _Photo(_summaryPhoto, top: _lift),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: photoFoot + 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // The sketch runs 0.6 straight down to 0.08 at 0.24, which
              // leaves the end of the date on fog at about 3 to 1. Held near
              // 0.5 until the date is past, it reads at 5 to 1.
              gradient: _scrim(_Ink.groundToday, const <(double, double)>[
                (0, 0.6),
                (0.18, 0.48),
                (0.28, 0.08),
                (0.52, 0.12),
                (0.74, 0.86),
                (1, 1),
              ]),
            ),
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          top: 58,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _t('Thursday 14 January', 15, FontWeight.w600, _Ink.white),
              _t('45 days to go', 15, FontWeight.w500, _Ink.soft),
            ],
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          bottom: _Tabs.heightOf(context) + 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _t('Threshold, 8 km', 17, FontWeight.w600, _Ink.white),
              Transform.translate(
                offset: const Offset(-5, 0),
                child: _t(
                  '4 \u00D7 1 km',
                  80,
                  FontWeight.w100,
                  _Ink.white,
                  tracking: -4,
                  line: 84,
                  wrap: false,
                ),
              ),
              const SizedBox(height: 10),
              const _StepsTable(),
              const SizedBox(height: 18),
              const _Pill('Start'),
              const SizedBox(height: AppSpacing.md),
              const _CoachLine('You kept Tuesday easy, so this is on.'),
              const SizedBox(height: 18),
              const _WeekStrip(),
            ],
          ),
        ),
        const Positioned(left: 0, right: 0, bottom: 0, child: _Tabs(0)),
      ],
    );
  }
}

/// The session as its steps: what, how, how far.
class _StepsTable extends StatelessWidget {
  const _StepsTable();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < _steps.length; i++)
          _Ruled(
            height: 36,
            last: i == _steps.length - 1,
            children: <Widget>[
              _cell(
                128,
                _t(
                  _steps[i].$1,
                  16,
                  i == 1 ? FontWeight.w600 : FontWeight.w400,
                  _Ink.white,
                ),
              ),
              Expanded(
                child: _t(
                  _steps[i].$2,
                  15,
                  FontWeight.w400,
                  i == 1 ? _Ink.white : _Ink.quiet,
                  tabular: true,
                ),
              ),
              _t(_steps[i].$3, 17, FontWeight.w300, _Ink.white, tabular: true),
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
    final Color color = lit ? _Ink.white : _Ink.label;
    final String distance = day.$5.isNotEmpty ? day.$5 : day.$4;

    final Widget mark = switch (state) {
      _DayState.done => Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: _Ink.white,
          shape: BoxShape.circle,
        ),
      ),
      _DayState.today => Container(
        width: 22,
        height: 3,
        decoration: BoxDecoration(
          color: _Ink.white,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      _DayState.next => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: _Ink.label, width: 1.5),
        ),
      ),
      _DayState.rest => Container(width: 8, height: 1.5, color: _Ink.mark),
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
    return _Screen(
      ground: _Ink.ground,
      children: <Widget>[
        // The sketch keeps 420 of the photograph, which is 14 into the
        // runner's head: a smudge above today's row. 400 stops in the fog.
        const _Photo(_onboardingPhoto, show: 400, opacity: 0.62),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 401,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: _scrim(_Ink.ground, const <(double, double)>[
                (0, 0.62),
                (0.45, 0.5),
                (1, 1),
              ]),
            ),
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          top: 62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _t(
                'Half marathon',
                34,
                FontWeight.w600,
                _Ink.white,
                tracking: -1,
              ),
              const SizedBox(height: 2),
              _t(
                'Sunday 28 February. Week 6 of 12.',
                16,
                FontWeight.w400,
                _Ink.soft,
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
        const Positioned(left: 0, right: 0, top: 250, child: _WeekTable()),
        Positioned(
          left: _margin,
          right: _margin,
          bottom: _Tabs.heightOf(context) + 14,
          child: const _CoachLine('Sunday is your longest run so far.'),
        ),
        const Positioned(left: 0, right: 0, bottom: 0, child: _Tabs(1)),
      ],
    );
  }
}

/// The week, with what was planned beside what was run.
class _WeekTable extends StatelessWidget {
  const _WeekTable();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _margin),
          child: SizedBox(
            height: 30,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _t('11 to 17 January', 13, FontWeight.w500, _Ink.body),
                ),
                _cell(
                  44,
                  _t(
                    'Plan',
                    13,
                    FontWeight.w500,
                    _Ink.body,
                    align: TextAlign.right,
                  ),
                ),
                _cell(
                  52,
                  _t(
                    'Ran',
                    13,
                    FontWeight.w500,
                    _Ink.body,
                    align: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final (String, int, String, String, String, _DayState) day
            in _week)
          _day(day),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _margin),
          child: _Ruled(
            height: 44,
            last: true,
            children: <Widget>[
              Expanded(child: _t('Total', 16, FontWeight.w600, _Ink.white)),
              _cell(
                44,
                _t(
                  '35',
                  16,
                  FontWeight.w300,
                  _Ink.white,
                  align: TextAlign.right,
                  tabular: true,
                ),
              ),
              _cell(
                52,
                _t(
                  '6.1',
                  16,
                  FontWeight.w600,
                  _Ink.white,
                  align: TextAlign.right,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _day((String, int, String, String, String, _DayState) day) {
    final _DayState state = day.$6;
    final bool today = state == _DayState.today;
    final bool ran = state == _DayState.done;

    final List<Widget> cells = <Widget>[
      _cell(
        66,
        _t(
          '${day.$1} ${day.$2}',
          15,
          today ? FontWeight.w600 : FontWeight.w500,
          today ? _Ink.white : _Ink.label,
          tabular: true,
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _t(
              day.$3,
              17,
              today || ran ? FontWeight.w600 : FontWeight.w500,
              state == _DayState.rest ? _Ink.label : _Ink.white,
            ),
            if (today) ...<Widget>[
              const SizedBox(height: 1),
              _t(
                '4 \u00D7 1 km at 4:45 to 4:55',
                14,
                FontWeight.w400,
                _Ink.body,
              ),
            ],
          ],
        ),
      ),
      _cell(
        44,
        _t(
          day.$4,
          16,
          FontWeight.w300,
          ran ? _Ink.label : _Ink.white,
          align: TextAlign.right,
          tabular: true,
        ),
      ),
      _cell(
        52,
        _t(
          day.$5,
          16,
          FontWeight.w600,
          _Ink.white,
          align: TextAlign.right,
          tabular: true,
        ),
      ),
    ];

    if (today) {
      // Lifted off the table instead of ruled into it: 14 wider than the
      // rows at each side, so its text still lines up with theirs.
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: _margin - 14),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        constraints: const BoxConstraints(minHeight: 62),
        decoration: const BoxDecoration(
          color: _Ink.todayRow,
          borderRadius: AppRadius.controlAll,
        ),
        child: Row(children: cells),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _margin),
      child: _Ruled(height: state == _DayState.rest ? 40 : 48, children: cells),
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
      ..color = _Ink.quiet;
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
        ..color = _Ink.white,
    );
    canvas.drawCircle(at(_now), 6, Paint()..color = _Ink.white);
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => false;
}

// ---------------------------------------------------------------- F3 Running

class _Running extends StatelessWidget {
  const _Running();

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);

    return _Screen(
      ground: _Ink.groundRunning,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(
            top: math.max(safe.top + 3, 24),
            bottom: math.max(safe.bottom + 6, 20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _margin),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    _t('Rep 3 of 4', 16, FontWeight.w600, _Ink.white),
                    _t('27:45', 16, FontWeight.w500, _Ink.body, tabular: true),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: _margin),
                child: _RepBar(),
              ),
              const Expanded(child: _Map()),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: _margin),
                child: _RunningFigures(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Four reps as four bars: two run, the third 62 hundredths through.
class _RepBar extends StatelessWidget {
  const _RepBar();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < 4; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                color: i < 2 ? _Ink.white : _Ink.notYet,
                gradient: i == 2
                    ? const LinearGradient(
                        colors: <Color>[
                          _Ink.white,
                          _Ink.white,
                          _Ink.notYet,
                          _Ink.notYet,
                        ],
                        stops: <double>[0, 0.62, 0.62, 1],
                      )
                    : null,
              ),
            ),
          ),
        ],
      ],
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
                gradient: _scrim(_Ink.groundRunning, const <(double, double)>[
                  (0, 1),
                  (0.24, 0),
                  (0.69, 0),
                  (1, 1),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The pace, what the coach's rule says about it, and the three things worth
/// knowing mid-rep.
class _RunningFigures extends StatelessWidget {
  const _RunningFigures();

  static const List<(String, String)> _rows = <(String, String)>[
    ('Left in this rep', '380 m'),
    ('Then', '90 s jog'),
    ('Heart rate', '168'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _t('Pace', 16, FontWeight.w500, _Ink.label),
        Transform.translate(
          offset: const Offset(-8, 0),
          child: _t(
            '4:52',
            136,
            FontWeight.w100,
            _Ink.white,
            tracking: -8,
            line: 136,
            tabular: true,
            wrap: false,
          ),
        ),
        _t(
          'On pace. Hold 4:45 to 4:55.',
          17,
          FontWeight.w500,
          _Ink.white,
          line: 24,
        ),
        const SizedBox(height: AppSpacing.lg),
        for (int i = 0; i < _rows.length; i++)
          _Ruled(
            height: 48,
            last: i == _rows.length - 1,
            children: <Widget>[
              Expanded(child: _t(_rows[i].$1, 16, FontWeight.w500, _Ink.label)),
              _t(_rows[i].$2, 22, FontWeight.w300, _Ink.white, tabular: true),
            ],
          ),
        const SizedBox(height: 22),
        const Row(
          children: <Widget>[
            Expanded(child: _Pill('Pause', height: 64)),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: _Pill(
                'Skip rep',
                height: 64,
                fill: _Ink.secondFill,
                ink: _Ink.white,
              ),
            ),
          ],
        ),
      ],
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
            ..color = _Ink.street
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
        ..color = _Ink.white,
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

    return _Screen(
      ground: _Ink.ground,
      children: <Widget>[
        const _Photo(
          _finishedPhoto,
          show: 290,
          opacity: 1,
          alignment: Alignment.center,
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 291,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: _scrim(_Ink.ground, const <(double, double)>[
                (0, 0.25),
                (0.55, 0),
                (1, 1),
              ]),
            ),
          ),
        ),
        Positioned(
          left: (screen.width - 228) / 2,
          top: 54,
          width: 228,
          height: 170,
          child: const CustomPaint(painter: _RoutePainter(stroke: 5)),
        ),
        Positioned(
          left: 12,
          // The cross itself is 22, in the middle of a 44 target, and it
          // starts where the status bar ends.
          top: math.max(44, safe.top - 11),
          width: 44,
          height: 44,
          child: const Center(
            child: Icon(Icons.close, size: 22, color: _Ink.white),
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          bottom: math.max(34, safe.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Transform.translate(
                    offset: const Offset(-4, 0),
                    child: _t(
                      '8.02',
                      76,
                      FontWeight.w100,
                      _Ink.white,
                      tracking: -4,
                      line: 76,
                      wrap: false,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _t('km', 20, FontWeight.w500, _Ink.white),
                  ),
                ],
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
                      FontWeight.w500,
                      _Ink.body,
                      tabular: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  const _CoachLetter(),
                  const SizedBox(width: 11),
                  Expanded(
                    child: _t(
                      'Your last rep was the quickest.',
                      19,
                      FontWeight.w600,
                      _Ink.white,
                      line: 25,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              _t(
                'All four landed inside 4:45 to 4:55, five seconds apart. '
                'Next Thursday can go to five.',
                15,
                FontWeight.w400,
                _Ink.quiet,
                line: 22,
              ),
              const SizedBox(height: AppSpacing.md),
              const _RepsTable(),
              const SizedBox(height: AppSpacing.md),
              _t('How did it feel?', 16, FontWeight.w600, _Ink.white),
              const SizedBox(height: 10),
              const _Feel(),
              const SizedBox(height: 18),
              const _Pill('Done'),
            ],
          ),
        ),
      ],
    );
  }
}

/// Each rep as a dot on a track from 4:45 to 4:55, with its pace beside it.
class _RepsTable extends StatelessWidget {
  const _RepsTable();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final (String, String, int) rep in _reps)
          _Ruled(
            height: 36,
            last: rep == _reps.last,
            children: <Widget>[
              _cell(60, _t('Rep ${rep.$1}', 15, FontWeight.w500, _Ink.label)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xl),
                  child: _RepTrack(seconds: rep.$3),
                ),
              ),
              _t(
                rep.$2,
                16,
                rep == _reps.last ? FontWeight.w600 : FontWeight.w400,
                _Ink.white,
                tabular: true,
              ),
            ],
          ),
        SizedBox(
          height: 24,
          child: Row(
            children: <Widget>[
              const SizedBox(width: 60),
              _t('4:45', 13, FontWeight.w500, _Ink.label, tabular: true),
              const Spacer(),
              _t('4:55', 13, FontWeight.w500, _Ink.label, tabular: true),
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
    const BorderSide tick = BorderSide(color: _Ink.label);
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
                    color: _Ink.white,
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

/// How the run felt. One of four, and the chosen one is the white one.
class _Feel extends StatelessWidget {
  const _Feel();

  static const List<String> _choices = <String>[
    'Easy',
    'Fine',
    'Hard',
    'All out',
  ];
  static const int _chosen = 2;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < _choices.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: i == _chosen ? _Ink.white : null,
                border: i == _chosen
                    ? null
                    : Border.all(color: _Ink.choiceEdge),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: _t(
                _choices[i],
                14,
                FontWeight.w600,
                i == _chosen ? _Ink.onWhite : _Ink.white,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- F5 Coach

class _Coach extends StatelessWidget {
  const _Coach();

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final double scale = width / _sketchWidth;
    // The summary photograph at twice the screen, moved so the runner is off
    // to the lower left and the trees fill the top. The sketch gave it a box
    // of 780 by 1688 to cover, which the photograph does by its height.
    final double photoHeight = 1688 * scale;
    final double photoWidth = photoHeight / _photoHeightPerWidth;
    final double composerFoot = _Tabs.heightOf(context) + 14;

    return _Screen(
      ground: _Ink.ground,
      children: <Widget>[
        Positioned(
          left: -300 * scale - (photoWidth - 780 * scale) / 2,
          top: -330 * scale,
          width: photoWidth,
          height: photoHeight,
          child: Opacity(
            opacity: 0.5,
            child: Image.asset(_summaryPhoto, fit: BoxFit.cover),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: _scrim(_Ink.ground, const <(double, double)>[
              (0, 0.4),
              (0.34, 0.78),
              (0.56, 1),
              (1, 1),
            ]),
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          top: 58,
          child: Row(
            children: <Widget>[
              const _CoachLetter(size: 30),
              const SizedBox(width: 11),
              _t('Coach', 18, FontWeight.w600, _Ink.white),
            ],
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          bottom: composerFoot + 52 + 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 270),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 13,
                  ),
                  decoration: const BoxDecoration(
                    color: _Ink.white,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(22),
                      topRight: Radius.circular(22),
                      bottomLeft: Radius.circular(22),
                      bottomRight: Radius.circular(6),
                    ),
                  ),
                  child: _t(
                    _question,
                    16,
                    FontWeight.w500,
                    _Ink.onWhite,
                    line: 23,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _t(
                "Checked Tuesday's run and this week's plan",
                14,
                FontWeight.w500,
                _Ink.quiet,
              ),
              const SizedBox(height: AppSpacing.lg),
              _t(_answer, 18, FontWeight.w400, _Ink.white, line: 27),
              const SizedBox(height: AppSpacing.lg),
              const _ChangeTable(),
            ],
          ),
        ),
        Positioned(
          left: _margin,
          right: _margin,
          bottom: composerFoot,
          child: const _Composer(),
        ),
        const Positioned(left: 0, right: 0, bottom: 0, child: _Tabs(2)),
      ],
    );
  }
}

/// A change the coach proposes: what the plan says now beside what it would
/// say instead, and the two answers.
class _ChangeTable extends StatelessWidget {
  const _ChangeTable();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 30,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _t('Sunday 17 January', 14, FontWeight.w500, _Ink.quiet),
              ),
              _cell(
                60,
                _t(
                  'Now',
                  14,
                  FontWeight.w500,
                  _Ink.quiet,
                  align: TextAlign.right,
                ),
              ),
              _cell(
                70,
                _t(
                  'Instead',
                  14,
                  FontWeight.w500,
                  _Ink.quiet,
                  align: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
        _Ruled(
          height: 54,
          children: <Widget>[
            Expanded(child: _t('Long run', 17, FontWeight.w600, _Ink.white)),
            _cell(
              60,
              _t(
                '16',
                20,
                FontWeight.w300,
                _Ink.quiet,
                align: TextAlign.right,
                tabular: true,
              ),
            ),
            _cell(
              70,
              _t(
                '12',
                26,
                FontWeight.w600,
                _Ink.white,
                align: TextAlign.right,
                tabular: true,
              ),
            ),
          ],
        ),
        _Ruled(
          height: 46,
          last: true,
          children: <Widget>[
            Expanded(child: _t('Week total', 16, FontWeight.w500, _Ink.white)),
            _cell(
              60,
              _t(
                '35',
                17,
                FontWeight.w300,
                _Ink.quiet,
                align: TextAlign.right,
                tabular: true,
              ),
            ),
            _cell(
              70,
              _t(
                '31',
                17,
                FontWeight.w600,
                _Ink.white,
                align: TextAlign.right,
                tabular: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Row(
          children: <Widget>[
            Expanded(child: _Pill('Change it', height: 52)),
            SizedBox(width: 10),
            Expanded(
              child: _Pill(
                'Keep 16',
                height: 52,
                fill: _Ink.secondFillOnPhoto,
                ink: _Ink.white,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Where you write to the coach, and the button that sends it.
class _Composer extends StatelessWidget {
  const _Composer();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: _Ink.fieldFill,
              border: Border.all(color: _Ink.mark),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: _t('Ask your coach', 16, FontWeight.w400, _Ink.label),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: _Ink.white,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.arrow_upward, size: 22, color: _Ink.onWhite),
        ),
      ],
    );
  }
}
