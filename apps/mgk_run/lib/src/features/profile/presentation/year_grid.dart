import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/training_history.dart';

/// **A year of running**: seven rows deep and fifty-odd columns wide.
///
/// Home's `ConsistencyGrid` answers "am I turning up" over eight weeks, which
/// is a question about the habit you are in now. This answers "what did this
/// year look like", which needs the opposite layout.
///
/// **Attendance, not amount.** Squares are two-tone: white for a day with a run
/// in it, grey for a day without. The amount is given exactly, in the line
/// under the grid, for the day you tap.
///
/// It is the grid `ActivityYearGrid` draws for both apps, set straight on the
/// page. That one is a card with eleven point labels, which this design has
/// neither of, and it cannot be told otherwise from here. When it can, this
/// goes back to being the words and the amounts.
class YearGrid extends StatefulWidget {
  const YearGrid({
    super.key,
    required this.weeks,
    this.unit = UnitSystem.metric,
  });

  /// Weeks as columns, oldest first, each running Monday to Sunday: the shape
  /// [runYear] returns.
  final List<List<RunYearDay>> weeks;

  final UnitSystem unit;

  @override
  State<YearGrid> createState() => _YearGridState();
}

/// Fades the grid out at a side it carries on past.
///
/// A phone shows about five of the twelve months, and a grid that ends on a
/// whole column says that is all there is. A mask rather than a strip of
/// colour: there is a photograph behind.
///
/// Always the mask, with nothing faded where there is nothing more, so the
/// grid under it is never taken out and put back as that changes.
class _MoreEitherSide extends StatelessWidget {
  const _MoreEitherSide({required this.scroll, required this.child});

  final ScrollController scroll;
  final Widget child;

  static const double _extent = 28;
  static const Color _gone = Color(0x00000000);
  static const Color _there = Color(0xFF000000);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scroll,
    child: child,
    builder: (BuildContext context, Widget? child) {
      final bool laidOut =
          scroll.hasClients && scroll.position.hasContentDimensions;
      final bool before = laidOut && scroll.offset > 0.5;
      final bool after =
          laidOut && scroll.offset < scroll.position.maxScrollExtent - 0.5;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect box) {
          final double edge = box.width <= 0
              ? 0
              : (_extent / box.width).clamp(0.0, 0.5);
          return LinearGradient(
            colors: <Color>[
              before ? _gone : _there,
              _there,
              _there,
              after ? _gone : _there,
            ],
            stops: <double>[0, edge, 1 - edge, 1],
          ).createShader(box);
        },
        child: child,
      );
    },
  );
}

class _YearGridState extends State<YearGrid> {
  final ScrollController _scroll = ScrollController();

  /// The day that was tapped, or null. By date: the squares are made afresh
  /// each time the page is.
  DateTime? _picked;

  @override
  void initState() {
    super.initState();
    // Opens on the present: the question a year is asked is almost always about
    // the last month.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _distance(double meters, int digits) =>
      Distance.meters(meters).format(widget.unit, fractionDigits: digits);

  /// What a day held. `ran` rather than `meters > 0`, so a run the phone logged
  /// without a distance still marks the day it happened on.
  String _said(RunYearDay day) => day.ran ? _distance(day.meters, 1) : 'no run';

  @override
  Widget build(BuildContext context) {
    final List<RunYearDay> days = widget.weeks.expand((w) => w).toList();
    final List<RunYearDay> ran = days.where((d) => d.ran).toList();
    final double total = ran.fold<double>(0, (sum, d) => sum + d.meters);
    final RunYearDay? picked = days.where((d) => d.date == _picked).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            'The year',
            style: AppType.text(17, weight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          ran.isEmpty
              ? 'Every run you record shows up here.'
              : '${ran.length} ${ran.length == 1 ? 'day' : 'days'} run · '
                    '${_distance(total, 0)}',
          style: AppType.body,
        ),
        const SizedBox(height: AppSpacing.md),
        // Names stop growing here, as they do on the tabs: past this they would
        // not fit the squares they name.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Outside the scroll view, or it would be a label that leaves.
              const _WeekdayGutter(),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MoreEitherSide(
                  scroll: _scroll,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _MonthRow(weeks: widget.weeks),
                        Row(
                          children: <Widget>[
                            for (final List<RunYearDay> week in widget.weeks)
                              Column(
                                children: <Widget>[
                                  for (final RunYearDay day in week) _cell(day),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (picked == null) const _Key() else _readout(picked),
      ],
    );
  }

  Widget _cell(RunYearDay day) => _Cell(
    day: day,
    said: _said(day),
    selected: day.date == _picked,
    onTap: day.isFuture
        ? null
        : () => setState(() => _picked = day.date == _picked ? null : day.date),
  );

  Widget _readout(RunYearDay day) {
    final DateTime d = day.date;
    return Text(
      '${d.day} ${_months[d.month - 1]} ${d.year} · ${_said(day)}',
      style: AppType.text(14, line: _Key.line),
    );
  }
}

/// A square and the gap after it. The gutter and the grid have to agree.
const double _pitch = 14;
const double _square = 11;

/// The month names, and the room under them.
const double _monthRow = 22;

final TextStyle _axis = AppType.text(
  13,
  weight: FontWeight.w500,
  color: AppColors.textLabel,
  line: _pitch,
);

/// Mon, Wed and Fri down the left. Without them the rows are seven anonymous
/// stripes.
class _WeekdayGutter extends StatelessWidget {
  const _WeekdayGutter();

  static const List<String> _labels = <String>['M', '', 'W', '', 'F', '', ''];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: _monthRow),
    child: Column(
      children: <Widget>[
        for (final String label in _labels)
          SizedBox(
            height: _pitch,
            child: Text(label, style: _axis, overflow: TextOverflow.visible),
          ),
      ],
    ),
  );
}

/// Month names over the column each month starts in, and nowhere else.
class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.weeks});

  final List<List<RunYearDay>> weeks;

  int _month(int week) => weeks[week].first.date.month;

  /// A new month here, and room to write it: the year can open on the last week
  /// or two of a month, whose name would run into the next one.
  bool _named(int week) {
    if (week > 0 && _month(week) == _month(week - 1)) return false;
    const int needs = 3;
    return week + needs >= weeks.length ||
        _month(week + needs - 1) == _month(week);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _monthRow,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (int i = 0; i < weeks.length; i++)
          SizedBox(
            width: _pitch,
            child: _named(i)
                ? Text(
                    _months[_month(i) - 1],
                    style: _axis,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                  )
                : null,
          ),
      ],
    ),
  );
}

/// One day. The gap round the square is part of the target.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.day,
    required this.said,
    required this.selected,
    required this.onTap,
  });

  final RunYearDay day;
  final String said;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill = day.isFuture
        // Not an absence: barely drawn.
        ? AppColors.elevated.withValues(alpha: 0.45)
        : day.ran
        ? AppColors.textPrimary
        : AppColors.elevated;
    // Today is outlined rather than filled: an open day is not a finished one.
    final bool open = day.isToday && !day.ran;

    return Semantics(
      label: '${day.date.day}/${day.date.month}: $said',
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: _pitch,
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: _square,
              height: _square,
              decoration: BoxDecoration(
                // A picked day with a run in it is white already, so its ring
                // needs a dark middle to be seen.
                color: selected && day.ran ? AppColors.ground : fill,
                borderRadius: BorderRadius.circular(3),
                border: selected || open
                    ? Border.all(
                        color: AppColors.textPrimary,
                        width: selected && day.ran ? 3 : 1.6,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the two tones mean, while no day is picked.
class _Key extends StatelessWidget {
  const _Key();

  static const double line = 20;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      for (final (Color fill, String label) in const <(Color, String)>[
        (AppColors.textPrimary, 'Ran'),
        (AppColors.elevated, 'Rest'),
      ]) ...<Widget>[
        Container(
          width: _square,
          height: _square,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppType.text(14, color: AppColors.textLabel, line: line),
        ),
        const SizedBox(width: AppSpacing.lg),
      ],
    ],
  );
}

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
