import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../tracking/presentation/today_words.dart';

/// One day of the week as the sheet draws it.
@immutable
class PlanWeekDay {
  const PlanWeekDay({
    required this.date,
    required this.name,
    this.lifts = 0,
    this.sets = 0,
    this.lifted = false,
    this.under = const <String>[],
  });

  final DateTime date;

  /// The session planned, or null for a rest day.
  final String? name;

  final int lifts;
  final int sets;

  /// Whether this day's session was done this week.
  final bool lifted;

  /// What is worth knowing about the day, a line each.
  final List<String> under;
}

/// The week as a sheet: a row to a day and a square to a lift (decision 0012).
///
/// Rest days have a row, shorter and quiet, because rest is part of the shape
/// of a week. Pressing any row chooses that day.
///
/// The squares sit beside the name where there is room for every name, and
/// under it where there is not. At large text the day goes above the name as
/// well. All seven rows are laid out the same way.
class PlanWeekSheet extends StatelessWidget {
  const PlanWeekSheet({
    super.key,
    required this.days,
    required this.today,
    required this.chosen,
    required this.onChoose,
  });

  /// Monday to Sunday.
  final List<PlanWeekDay> days;

  /// Weekdays, `DateTime.monday`-style.
  final int today;
  final int chosen;
  final ValueChanged<int> onChoose;

  /// The room either side of a row, inside the fill that marks the chosen
  /// day. The page gives it back, so the words keep the page's margin.
  static const double bleed = 10;

  static const double _square = 18;
  static const double _gap = 5;
  static const int _mostAcross = 5;

  static const List<String> _months = <String>[
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  /// `11 to 17 January`, or `28 Dec to 3 Jan`.
  static String span(DateTime from, DateTime to) {
    if (from.month == to.month) {
      return '${from.day} to ${to.day} ${_months[to.month - 1]}';
    }
    String short(DateTime d) =>
        '${d.day} ${_months[d.month - 1].substring(0, 3)}';
    return '${short(from)} to ${short(to)}';
  }

  TextStyle _nameStyle(PlanWeekDay day) {
    if (day.name == null) {
      return LiftType.text(16, color: AppColors.textLabel, height: 1.15);
    }
    return day.date.weekday == today
        ? LiftType.text(18, weight: LiftType.heavy, height: 1.15)
        : LiftType.text(16, weight: LiftType.semi, height: 1.15);
  }

  String _nameOf(PlanWeekDay day) {
    final name = day.name ?? 'Rest';
    return day.name != null && day.date.weekday == today
        ? name.toUpperCase()
        : name;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(16) / 16;
    final most = days.fold<int>(0, (n, d) => math.max(n, d.lifts));
    final across = math.min(most, _mostAcross);
    // Never narrower than its own heading.
    final squares = math.max(across * (_square + _gap) - _gap, 50 * scale);
    final dayWidth = 62 * scale;
    final setsWidth = 46 * scale;

    // The widest word there is: a name breaks between words, never in one.
    var word = 0.0;
    for (final day in days) {
      final painter = TextPainter(
        text: TextSpan(
          text: _nameOf(day),
          style: DefaultTextStyle.of(context).style.merge(_nameStyle(day)),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      word = math.max(word, painter.minIntrinsicWidth);
      painter.dispose();
    }

    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - bleed * 2 - dayWidth - setsWidth;
        final large = scale > 1.3 || word > room;
        final beside = !large && room - squares - AppSpacing.sm >= word + 1;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(bleed, 0, bleed, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: CapLabel(span(days.first.date, days.last.date)),
                  ),
                  if (beside)
                    SizedBox(width: squares, child: const CapLabel('Lifts')),
                  SizedBox(width: setsWidth, child: const _End('SETS')),
                ],
              ),
            ),
            for (final day in days)
              _row(
                day,
                squares: squares,
                dayWidth: dayWidth,
                setsWidth: setsWidth,
                beside: beside,
                large: large,
              ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: bleed),
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: AppColors.hairline),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(
    PlanWeekDay day, {
    required double squares,
    required double dayWidth,
    required double setsWidth,
    required bool beside,
    required bool large,
  }) {
    final weekday = day.date.weekday;
    final isToday = weekday == today;
    final isRest = day.name == null;

    final date = Text(
      '${kWeekdays[weekday - 1].substring(0, 3)} ${day.date.day}',
      style: LiftType.text(
        14,
        weight: isToday ? LiftType.heavy : LiftType.medium,
        color: isToday ? AppColors.textPrimary : AppColors.textLabel,
      ),
    );
    final name = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(_nameOf(day), style: _nameStyle(day)),
        for (final line in day.under)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              line,
              style: LiftType.text(
                13,
                weight: LiftType.medium,
                color: AppColors.textBody,
                height: 1.25,
              ),
            ),
          ),
      ],
    );
    final marks = Wrap(
      spacing: _gap,
      runSpacing: _gap,
      children: <Widget>[
        for (var i = 0; i < day.lifts; i++)
          _Square(lifted: day.lifted, isToday: isToday, size: _square),
      ],
    );
    final sets = isRest
        ? const SizedBox.shrink()
        : _End(
            '${day.sets}',
            style: LiftType.text(
              16,
              weight: day.lifted || isToday ? LiftType.heavy : LiftType.regular,
              color: day.lifted || isToday
                  ? AppColors.textPrimary
                  : AppColors.textLabel,
            ),
          );

    final Widget body;
    if (large) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: date),
              if (isRest) Flexible(child: name) else sets,
            ],
          ),
          if (!isRest) ...<Widget>[
            const SizedBox(height: 2),
            name,
            const SizedBox(height: 6),
            marks,
          ],
        ],
      );
    } else {
      body = Row(
        children: <Widget>[
          SizedBox(width: dayWidth, child: date),
          Expanded(
            child: beside || isRest
                ? name
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[name, const SizedBox(height: 6), marks],
                  ),
          ),
          if (beside && !isRest) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            SizedBox(width: squares, child: marks),
          ],
          SizedBox(width: setsWidth, child: sets),
        ],
      );
    }

    return Semantics(
      button: true,
      selected: weekday == chosen,
      label: <String>[
        '${kWeekdays[weekday - 1]} ${day.date.day}',
        if (isToday) 'today',
        day.name ?? 'Rest',
        if (!isRest) ...<String>[
          if (day.lifted) 'done',
          countOf(day.lifts, 'lift'),
          countOf(day.sets, 'set'),
        ],
        ...day.under,
      ].join(', '),
      onTap: () => onChoose(weekday),
      excludeSemantics: true,
      child: PressScale(
        key: ValueKey<String>('plan-day-$weekday'),
        onTap: () => onChoose(weekday),
        focusRadius: _radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            // Clear, not absent: the whole row takes the press.
            color: weekday == chosen ? AppColors.surface : Colors.transparent,
            borderRadius: _radius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: bleed),
            child: Container(
              constraints: BoxConstraints(
                minHeight: isToday
                    ? 62
                    : isRest
                    ? 40
                    : 48,
              ),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.hairline)),
              ),
              alignment: AlignmentDirectional.centerStart,
              child: body,
            ),
          ),
        ),
      ),
    );
  }

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(8));
}

/// The last column, at its right edge.
class _End extends StatelessWidget {
  const _End(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.right,
    maxLines: 1,
    style:
        style ??
        LiftType.text(
          13,
          weight: LiftType.bold,
          color: AppColors.textLabel,
          spacing: 0.8,
        ),
  );
}

/// A lift: filled when its day was lifted, ringed today, outlined otherwise.
class _Square extends StatelessWidget {
  const _Square({
    required this.lifted,
    required this.isToday,
    required this.size,
  });

  final bool lifted;
  final bool isToday;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: lifted ? AppColors.textPrimary : null,
      border: lifted
          ? null
          : isToday
          ? Border.all(color: AppColors.textPrimary, width: 2)
          : Border.all(color: AppColors.choiceEdge),
      borderRadius: const BorderRadius.all(Radius.circular(5)),
    ),
  );
}
