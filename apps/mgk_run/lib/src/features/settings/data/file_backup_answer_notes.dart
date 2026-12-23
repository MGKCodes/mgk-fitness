import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/account_backup.dart';

/// The real [BackupAnswerNotes]: a small file beside the backup answer.
///
/// One that cannot be read says nothing is known, and then an off on the
/// account counts.
class FileBackupAnswerNotes implements BackupAnswerNotes {
  FileBackupAnswerNotes({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File(p.join((await _directory()).path, 'backup_answer_note'));

  @override
  Future<BackupAnswerNote> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return kNoBackupAnswerNote;
      final note = jsonDecode(await file.readAsString());
      if (note is! Map<String, dynamic>) return kNoBackupAnswerNote;
      return (
        account: note['account'] as String?,
        seen: note['seen'] as String?,
        unsent: note['unsent'] == true,
        offElsewhere: note['off_elsewhere'] == true,
      );
    } on Object {
      return kNoBackupAnswerNote;
    }
  }

  @override
  Future<void> write(BackupAnswerNote note) async {
    try {
      await (await _file()).writeAsString(
        jsonEncode(<String, Object?>{
          'account': note.account,
          'seen': note.seen,
          'unsent': note.unsent,
          'off_elsewhere': note.offElsewhere,
        }),
        flush: true,
      );
    } on Object {
      // The phone's own answer still stands, and the server still refuses.
    }
  }
}
