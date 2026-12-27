import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../../sync/presentation/backup_scheduler.dart';
import '../domain/session.dart';
import 'today_words.dart';

/// A finished session as a row of the log: its name, and under it the date,
/// time, sets and load. You's recent sessions and the whole history are the
/// same rows.
class SessionRow extends StatelessWidget {
  const SessionRow({
    super.key,
    required this.session,
    required this.unit,
    this.onTap,
    this.backup,
  });

  final Session session;
  final MassUnit unit;

  /// Opens the session. Null leaves the row as text.
  final VoidCallback? onTap;

  /// For the mark on a session not backed up yet. Null shows no mark.
  final ValueListenable<BackupStatus>? backup;

  /// `Thu 14 Jan`, `58m`, `15 sets`, `4830 kg`.
  List<String> get _parts => <String>[
    shortDate(session.startedAt),
    if (session.endedAt != null) spanOf(lengthOf(session)),
    countOf(session.completedSets, 'set'),
    if (session.volumeKg > 0) Mass.kilograms(session.volumeKg).label(unit),
  ];

  @override
  Widget build(BuildContext context) {
    final backup = this.backup;
    if (backup == null) return _row(waiting: false);
    return ValueListenableBuilder<BackupStatus>(
      valueListenable: backup,
      builder: (context, status, _) =>
          _row(waiting: isWaitingForBackup(status, session.id)),
    );
  }

  Widget _row({required bool waiting}) => LiftRow(
    name: session.name,
    // Drawn so a line breaks between the parts and never inside one.
    under: _parts.map((part) => part.replaceAll(' ', '\u00A0')).join(', '),
    said: <String>[
      session.name,
      ..._parts,
      if (waiting) 'not backed up yet',
    ].join(', '),
    mark: waiting ? const NotBackedUpMark() : null,
    onTap: onTap,
  );
}

/// Whether [id] is on this phone and not on the server. Only for somebody
/// signed in, for whom it is news: signed out, every row would say it.
bool isWaitingForBackup(BackupStatus status, String id) =>
    status.state != BackupState.signedOut && !status.isBackedUp(id);

/// The quiet mark on a row that is not backed up yet.
class NotBackedUpMark extends StatelessWidget {
  const NotBackedUpMark({super.key});

  @override
  Widget build(BuildContext context) => const Tooltip(
    message: 'Not backed up yet',
    child: Icon(Icons.cloud_off_outlined, size: 18, color: AppColors.textLabel),
  );
}
