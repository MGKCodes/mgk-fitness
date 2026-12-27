import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/today_words.dart';

/// Past this, a row's two ends no longer share a line.
bool isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;

/// A heading in capitals over rows between hairlines.
class _Rows extends StatelessWidget {
  const _Rows({required this.label, required this.rows, this.end});

  final String label;

  /// What the heading's own right end says or does.
  final Widget? end;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Wraps rather than shrinks: at a large text size the two do not
        // share a line.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          children: <Widget>[CapLabel(label), ?end],
        ),
        // A heading that is pressed brings its own room under it.
        SizedBox(height: end is _SeeAll ? 0 : AppSpacing.sm),
        ...rows,
        const SizedBox(height: 1, child: ColoredBox(color: AppColors.hairline)),
      ],
    );
  }
}

/// One row: what it is, what is under that, and its figure at the right.
class _YouRow extends StatelessWidget {
  const _YouRow({
    required this.name,
    this.end,
    this.under,
    this.quiet = false,
    this.said,
    this.hint,
    this.onTap,
  });

  final String name;
  final String? end;
  final String? under;

  /// Set back: a row waiting for something to put in it.
  final bool quiet;

  /// What a screen reader says for the row. Without one it says its words.
  final String? said;
  final String? hint;

  /// Null leaves the row as text, with no arrow.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final end = this.end;
    final under = this.under;

    final title = Text(
      name,
      style: LiftType.text(
        16,
        weight: quiet ? LiftType.regular : LiftType.semi,
        color: quiet ? AppColors.textLabel : AppColors.textPrimary,
        height: 1.2,
      ),
    );
    final figure = end == null
        ? null
        : Text(
            end,
            style: LiftType.text(
              17,
              weight: quiet ? LiftType.regular : LiftType.heavy,
              color: quiet ? AppColors.textLabel : AppColors.textPrimary,
              height: 1.2,
            ),
          );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        title,
        if (under != null) ...<Widget>[
          const SizedBox(height: 3),
          Text(
            under,
            style: LiftType.text(14, color: AppColors.textLabel, height: 1.3),
          ),
        ],
      ],
    );

    final body = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: figure == null
                ? words
                // A weight goes under a name it has no room beside. A count
                // is short enough to keep its column.
                : isLargeText(context) && end!.length > 4
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpacing.md,
                    children: <Widget>[words, figure],
                  )
                : Row(
                    children: <Widget>[
                      Expanded(child: words),
                      const SizedBox(width: AppSpacing.md),
                      figure,
                    ],
                  ),
          ),
          if (tap != null) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textLabel,
            ),
          ],
        ],
      ),
    );

    return Semantics(
      container: true,
      button: tap != null,
      label: said ?? <String>[name, ?end, ?under].join(', '),
      hint: hint,
      onTap: tap,
      excludeSemantics: true,
      child: tap == null
          ? body
          : PressScale(
              // A list is scrolled as often as it is pressed.
              haptic: false,
              onTap: tap,
              // Clear, not absent: the whole row takes the press.
              child: ColoredBox(color: Colors.transparent, child: body),
            ),
    );
  }
}

/// Two bests: the heaviest weight on any working set, and the most load moved
/// in one session.
class YouRecords extends StatelessWidget {
  const YouRecords({super.key, required this.sessions, required this.unit});

  /// Finished sessions.
  final List<Session> sessions;
  final MassUnit unit;

  @override
  Widget build(BuildContext context) {
    var heaviest = 0.0;
    var biggest = 0.0;
    for (final session in sessions) {
      biggest = math.max(biggest, session.volumeKg);
      for (final set in session.workingSets) {
        heaviest = math.max(heaviest, set.weightKg);
      }
    }
    _YouRow row(String name, double kg) => _YouRow(
      name: name,
      end: kg == 0 ? 'None yet' : Mass.kilograms(kg).label(unit),
      quiet: kg == 0,
    );
    return _Rows(
      label: 'Records',
      rows: <Widget>[
        row('Heaviest lift', heaviest),
        row('Biggest session', biggest),
      ],
    );
  }
}

/// The lifts trained most, by the number of sessions each is in. A row opens
/// its lift over time.
class YouMostTrained extends StatelessWidget {
  const YouMostTrained({super.key, required this.rows, this.onOpen});

  final List<ExerciseCount> rows;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final open = onOpen;
    return _Rows(
      label: 'Most trained',
      // The count needs a unit. A bare "3" beside a lift could be sessions,
      // sets or kilos.
      end: const CapLabel('Sessions'),
      rows: <Widget>[
        if (rows.isEmpty)
          const _YouRow(name: 'The lifts you do most go here.', quiet: true),
        for (final row in rows)
          _YouRow(
            name: row.name,
            end: '${row.sessions}',
            said: '${row.name}, ${countOf(row.sessions, 'session')}',
            hint: open == null ? null : 'Shows ${row.name} over time',
            onTap: open == null ? null : () => open(row.name),
          ),
      ],
    );
  }
}

/// The recent sessions, newest first, each opening the session it names, and
/// the way to all of them.
class YouLog extends StatelessWidget {
  const YouLog({
    super.key,
    required this.sessions,
    required this.shown,
    required this.unit,
    this.onOpen,
    this.onSeeAll,
  });

  /// Finished sessions, newest first.
  final List<Session> sessions;

  /// How many of them are listed here.
  final int shown;
  final MassUnit unit;
  final ValueChanged<Session>? onOpen;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final count = sessions.length;
    final all = onSeeAll;
    final open = onOpen;
    return _Rows(
      label: count == 0 ? 'Your sessions' : countOf(count, 'session'),
      end: count > shown && all != null
          ? _SeeAll(onPressed: all)
          : count > 0
          ? Text(
              'Newest first',
              style: LiftType.text(14, color: AppColors.textLabel),
            )
          : null,
      rows: <Widget>[
        // The shape a session takes, before there is one: two rows, the
        // second quieter, so it reads as a list that carries on. Said once.
        if (count == 0) ...<Widget>[
          const _YouRow(
            name: 'Session name',
            under: _shape,
            quiet: true,
            said:
                'Sessions you finish are listed here, with their date, time, '
                'sets and load',
          ),
          const ExcludeSemantics(
            child: Opacity(
              opacity: 0.55,
              child: _YouRow(name: 'Session name', under: _shape, quiet: true),
            ),
          ),
        ],
        for (final session in sessions.take(shown))
          _YouRow(
            name: session.name,
            under: _parts(
              session,
            ).map((part) => part.replaceAll(' ', '\u00A0')).join(', '),
            said: <String>[session.name, ..._parts(session)].join(', '),
            onTap: open == null ? null : () => open(session),
          ),
      ],
    );
  }

  static const String _shape = 'Date, time, sets, load';

  /// `Thu 14 Jan`, `58m`, `15 sets`, `4830 kg`. Drawn so a line breaks between
  /// them and never inside one.
  List<String> _parts(Session session) => <String>[
    shortDate(session.startedAt),
    if (session.endedAt != null) spanOf(lengthOf(session)),
    countOf(session.completedSets, 'set'),
    if (session.volumeKg > 0) Mass.kilograms(session.volumeKg).label(unit),
  ];
}

/// The way to every session, set at the page's margin.
class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'See all',
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        child: Container(
          // Clear, not absent: the whole of it takes the press.
          color: Colors.transparent,
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              'See all',
              style: LiftType.text(
                15,
                weight: LiftType.semi,
                color: AppColors.textSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
