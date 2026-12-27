import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../stats/domain/training_stats.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/session_row.dart';
import '../../tracking/presentation/today_words.dart';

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
    LiftRow row(String name, double kg) => LiftRow(
      name: name,
      end: kg == 0 ? 'None yet' : Mass.kilograms(kg).label(unit),
      quiet: kg == 0,
    );
    return LiftRows(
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
    return LayoutBuilder(
      builder: (context, box) => _rows(
        // The count needs a unit. A bare "3" beside a lift could be sessions,
        // sets or kilos. Where the two labels do not share a line they read as
        // one phrase, so it goes, and a row still says it to a screen reader.
        unit: _fits(context, box.maxWidth) ? const CapLabel(_unit) : null,
      ),
    );
  }

  static const String _label = 'Most trained';
  static const String _unit = 'Sessions';

  /// Whether both labels stand on one line of [width].
  static bool _fits(BuildContext context, double width) {
    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(
          text: text.toUpperCase(),
          style: DefaultTextStyle.of(context).style.merge(LiftType.cap()),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return widthOf(_label) + AppSpacing.md + widthOf(_unit) <= width;
  }

  Widget _rows({required Widget? unit}) {
    final open = onOpen;
    return LiftRows(
      label: _label,
      end: unit,
      rows: <Widget>[
        if (rows.isEmpty)
          const LiftRow(name: 'The lifts you do most go here.', quiet: true),
        for (final row in rows)
          LiftRow(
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
    return LiftRows(
      label: count == 0 ? 'Your sessions' : countOf(count, 'session'),
      endPressed: count > shown && all != null,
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
          const LiftRow(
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
              child: LiftRow(name: 'Session name', under: _shape, quiet: true),
            ),
          ),
        ],
        for (final session in sessions.take(shown))
          SessionRow(
            session: session,
            unit: unit,
            onTap: open == null ? null : () => open(session),
          ),
      ],
    );
  }

  static const String _shape = 'Date, time, sets, load';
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
