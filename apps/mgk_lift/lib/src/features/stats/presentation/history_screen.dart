import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/presentation/session_row.dart';

/// **Every session**, not the last five (F16): grouped by week, newest first,
/// each one opening the session it names. The rows are You's own, so a session
/// is the same line wherever the log is read.
///
/// You showed five and nothing led past them, so a session from last month
/// could be counted in every total and never be looked at again, let alone
/// fixed. This is the way in to all of them.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    super.key,
    required this.log,
    required this.onOpen,
    this.massUnit = MassUnit.kilograms,
    this.now,
    this.backup,
  });

  /// Finished sessions, newest first.
  final List<Session> log;

  final ValueChanged<Session> onOpen;
  final MassUnit massUnit;

  /// Injected so "this week" is testable.
  final DateTime? now;

  /// For the mark on a session not backed up yet. Null is a build with no
  /// server.
  final ValueListenable<BackupStatus>? backup;

  @override
  Widget build(BuildContext context) {
    final today = now ?? DateTime.now();
    final weeks = <DateTime, List<Session>>{};
    for (final s in log) {
      weeks.putIfAbsent(_weekOf(s.startedAt), () => <Session>[]).add(s);
    }

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        // The log runs on to the foot of the phone and clears it at its end.
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHead('Every session'),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                ),
                children: <Widget>[
                  if (log.isEmpty)
                    Text(
                      'Nothing logged yet.',
                      style: LiftType.text(
                        16,
                        color: AppColors.textBody,
                        height: 1.4,
                      ),
                    ),
                  for (final (w, entry) in weeks.entries.indexed) ...<Widget>[
                    if (w > 0) const SizedBox(height: AppSpacing.xxl),
                    Entrance(
                      index: w,
                      child: LiftRows(
                        label: _weekLabel(entry.key, today),
                        rows: <Widget>[
                          for (final session in entry.value)
                            SessionRow(
                              session: session,
                              unit: massUnit,
                              onTap: () => onOpen(session),
                              backup: backup,
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Monday of [d]'s week, at midnight.
  static DateTime _weekOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  static String _weekLabel(DateTime monday, DateTime today) {
    final thisWeek = _weekOf(today);
    if (monday == thisWeek) return 'This week';
    if (monday == DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7)) {
      return 'Last week';
    }
    final year = monday.year == today.year ? '' : ' ${monday.year}';
    return 'Week of ${monday.day} ${_months[monday.month - 1]}$year';
  }
}

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
