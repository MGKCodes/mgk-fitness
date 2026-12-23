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
      File(p.join((await _directory()).path, 'backup_answer_notes'));

  @override
  Future<Map<String, BackupAnswerNote>> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return <String, BackupAnswerNote>{};
      final notes = jsonDecode(await file.readAsString());
      if (notes is! Map<String, dynamic>) return <String, BackupAnswerNote>{};
      return <String, BackupAnswerNote>{
        for (final MapEntry(key: account, value: note) in notes.entries)
          if (note is Map<String, dynamic>)
            account: (
              seen: note['seen'] as String?,
              unsent: note['unsent'] as bool?,
              deleteOwed: note['delete_owed'] == true,
              offUnheard: note['off_unheard'] == true,
              offElsewhere: note['off_elsewhere'] == true,
            ),
      };
    } on Object {
      return <String, BackupAnswerNote>{};
    }
  }

  @override
  Future<void> write(Map<String, BackupAnswerNote> notes) async {
    try {
      await (await _file()).writeAsString(
        jsonEncode(<String, Object?>{
          for (final MapEntry(key: account, value: note) in notes.entries)
            account: <String, Object?>{
              'seen': note.seen,
              'unsent': note.unsent,
              'delete_owed': note.deleteOwed,
              'off_unheard': note.offUnheard,
              'off_elsewhere': note.offElsewhere,
            },
        }),
        flush: true,
      );
    } on Object {
      // The phone's own answer still stands, and the server still refuses.
    }
  }
}
