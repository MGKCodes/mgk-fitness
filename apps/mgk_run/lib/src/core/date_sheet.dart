import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../features/coaching/presentation/session_labels.dart';

/// Asks for a day, on a sheet with a month of them. Null when it is closed
/// without one.
///
/// In place of the platform's own calendar, which is not in the app's look and
/// on a 320 wide phone cuts its header off in large text. [first] and [last]
/// can both be picked. An [initial] outside them opens on the nearer one, where
/// the platform's throws.
Future<DateTime?> pickDate(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  required DateTime today,
}) => showModalBottomSheet<DateTime>(
  context: context,
  isScrollControlled: true,
  // In large text it can be as tall as the phone, and stops at the clock.
  useSafeArea: true,
  backgroundColor: AppColors.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  constraints: const BoxConstraints(maxWidth: 460),
  builder: (_) => DateSheet(
    title: title,
    initial: initial,
    first: first,
    last: last,
    today: today,
  ),
);

/// The day a week starts on where the phone is set to, from 1 for Monday to 7
/// for Sunday.
///
/// Unicode's list of regions. The app has one language, so what Flutter knows
/// of the locale is always American English, and a week that starts on Sunday.
int firstWeekdayIn(Locale locale) {
  const Set<String> sunday = <String>{
    'AG', 'AS', 'BD', 'BR', 'BS', 'BT', 'BW', 'BZ', 'CA', 'CO', 'DM', 'DO', //
    'ET', 'GT', 'GU', 'HK', 'HN', 'ID', 'IL', 'IN', 'JM', 'JP', 'KE', 'KH',
    'KR', 'LA', 'MH', 'MM', 'MO', 'MT', 'MX', 'MZ', 'NI', 'NP', 'PA', 'PE',
    'PH', 'PK', 'PR', 'PT', 'PY', 'SA', 'SG', 'SV', 'TH', 'TT', 'TW', 'UM',
    'US', 'VE', 'VI', 'WS', 'YE', 'ZA', 'ZW',
  };
  const Set<String> saturday = <String>{
    'AE', 'AF', 'BH', 'DJ', 'DZ', 'EG', 'IQ', 'IR', 'JO', 'KW', 'LY', 'OM', //
    'QA', 'SD', 'SY',
  };
  final String? region = locale.countryCode;
  if (sunday.contains(region)) return DateTime.sunday;
  if (saturday.contains(region)) return DateTime.saturday;
  return region == 'MV' ? DateTime.friday : DateTime.monday;
}

/// What [pickDate] opens.
class DateSheet extends StatefulWidget {
  const DateSheet({
    super.key,
    required this.title,
    required this.initial,
    required this.first,
    required this.last,
    required this.today,
  });

  final String title;
  final DateTime initial;
  final DateTime first;
  final DateTime last;
  final DateTime today;

  @override
  State<DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<DateSheet> {
  late final DateTime _first = DateUtils.dateOnly(widget.first);
  late final DateTime _last = DateUtils.dateOnly(widget.last);

  late DateTime _chosen = _within(DateUtils.dateOnly(widget.initial));

  /// The first of the month on show.
  late DateTime _month = DateTime(_chosen.year, _chosen.month);

  /// Whether the years are on show in place of the days.
  bool _years = false;

  DateTime _within(DateTime day) => day.isBefore(_first)
      ? _first
      : day.isAfter(_last)
      ? _last
      : day;

  bool _hasMonth(DateTime month) =>
      !DateTime(month.year, month.month + 1, 0).isBefore(_first) &&
      !month.isAfter(_last);

  void _turn(int months) => setState(() {
    _month = DateTime(_month.year, _month.month + months);
  });

  void _toYear(int year) => setState(() {
    final DateTime day = _within(DateTime(year, _month.month));
    _month = DateTime(day.year, day.month);
    _years = false;
  });

  /// "Sunday 7 March 2027".
  static String _said(DateTime day) => '${dayAndLongDate(day)} ${day.year}';

  static String _monthName(DateTime month) =>
      '${dayAndLongDate(month).split(' ').last} ${month.year}';

  /// The least a day is, across and down.
  static const double _cell = 44;

  @override
  Widget build(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final bool pinned = screen.height >= 480;
    final Widget choose = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        screenFoot(context),
      ),
      child: PillButton(
        // The weekday is how a date tapped by mistake gets noticed.
        label:
            'Choose ${weekdayName(_chosen.weekday)} ${_chosen.day} '
            '${monthShortName(_chosen.month)} ${_chosen.year}',
        onPressed: () => Navigator.of(context).pop(_chosen),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.md),
          child: SheetHandle(),
        ),
        Flexible(
          child: ScrollEdgeFade(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.screen,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        widget.title,
                        style: AppType.text(
                          22,
                          weight: FontWeight.w600,
                          tracking: -0.3,
                          line: 28,
                        ),
                      ),
                    ),
                  ),
                  _monthBar(),
                  LayoutBuilder(
                    builder: (context, box) {
                      // The days line up with the text where that leaves each
                      // one wide enough for a finger, and reach into the margin
                      // where it does not.
                      final double side = math.min(
                        AppSpacing.screen,
                        math.max(0, (box.maxWidth - 7 * _cell) / 2),
                      );
                      return Padding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        child: _years ? _yearList(side) : _days(),
                      );
                    },
                  ),
                  if (!pinned) choose,
                ],
              ),
            ),
          ),
        ),
        if (pinned) choose,
      ],
    );
  }

  /// The month and the way to the ones beside it. Its name opens the years: a
  /// run from three years ago is thirty-six months back.
  Widget _monthBar() {
    final String name = _monthName(_month);
    void toYears() => setState(() => _years = !_years);
    Widget step(IconData icon, String tooltip, int by) => AppIconButton(
      icon: icon,
      tooltip: tooltip,
      color: AppColors.textPrimary,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      onPressed: !_years && _hasMonth(DateTime(_month.year, _month.month + by))
          ? () => _turn(by)
          : null,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                liveRegion: true,
                label: _years ? '$name. Show the days' : '$name. Pick a year',
                onTap: toYears,
                excludeSemantics: true,
                child: PressScale(
                  onTap: toYears,
                  focusInset: const EdgeInsets.symmetric(horizontal: -6),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    // Hit anywhere on it and not only on its letters.
                    color: Colors.transparent,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              name,
                              style: AppType.text(17, weight: FontWeight.w600),
                            ),
                          ),
                        ),
                        Icon(
                          _years ? Icons.expand_less : Icons.expand_more,
                          size: 20,
                          color: AppColors.textLabel,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          step(Icons.chevron_left, 'Previous month', -1),
          step(Icons.chevron_right, 'Next month', 1),
        ],
      ),
    );
  }

  Widget _yearList(double side) {
    final List<int> years = <int>[
      for (int y = _first.year; y <= _last.year; y++) y,
    ];
    return Container(
      constraints: const BoxConstraints(minHeight: 7 * _cell),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen - side,
        AppSpacing.sm,
        AppSpacing.screen - side,
        0,
      ),
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int from = 0; from < years.length; from += 3)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ChoicePills(
                labels: <String>[
                  for (final int y in years.skip(from).take(3)) '$y',
                ],
                selectedIndex: switch (_month.year - years[from]) {
                  final int at when at >= 0 && at < 3 => at,
                  _ => null,
                },
                onSelected: (int i) => _toYear(years[from + i]),
              ),
            ),
        ],
      ),
    );
  }

  /// The month as weeks. Always room for six of them, so the buttons do not
  /// move under a finger going through the months.
  Widget _days() {
    final int starts = firstWeekdayIn(
      View.of(context).platformDispatcher.locale,
    );
    final int blank = (_month.weekday - starts + 7) % 7;
    final int days = DateTime(_month.year, _month.month + 1, 0).day;
    return FocusTraversalGroup(
      child: Column(
        children: <Widget>[
          // Every day says its own weekday.
          ExcludeSemantics(
            child: SizedBox(
              height: _cell,
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            weekdayName((starts - 1 + i) % 7 + 1),
                            style: AppType.text(13, color: AppColors.textLabel),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          for (int week = 0; week < 6; week++)
            SizedBox(
              height: _cell,
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: switch (week * 7 + i - blank + 1) {
                        final int d when d >= 1 && d <= days => _day(
                          DateTime(_month.year, _month.month, d),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _day(DateTime day) {
    final bool may = !day.isBefore(_first) && !day.isAfter(_last);
    final bool chosen = DateUtils.isSameDay(day, _chosen);
    final bool today = DateUtils.isSameDay(day, widget.today);
    final VoidCallback? pick = may ? () => setState(() => _chosen = day) : null;
    return Semantics(
      button: true,
      enabled: may,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      label: '${_said(day)}${today ? ', today' : ''}',
      onTap: pick,
      excludeSemantics: true,
      child: PressScale(
        enabled: may,
        onTap: pick,
        focusRadius: BorderRadius.circular(_cell / 2),
        child: Container(
          height: _cell,
          // The whole cell takes the press. The disc in it is what is drawn.
          color: Colors.transparent,
          alignment: Alignment.center,
          child: Container(
            width: _cell - 2,
            height: _cell - 2,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: chosen ? AppColors.textPrimary : null,
              border: today && !chosen
                  ? Border.all(color: AppColors.textLabel, width: 1.5)
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                style: AppType.text(
                  16,
                  weight: chosen || today ? FontWeight.w700 : FontWeight.w400,
                  color: chosen
                      ? AppColors.onPrimary
                      : may
                      ? AppColors.textPrimary
                      : AppColors.textTertiary,
                  tabular: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
