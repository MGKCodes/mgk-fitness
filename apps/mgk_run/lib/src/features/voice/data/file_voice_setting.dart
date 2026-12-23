import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/voice_setting.dart';

/// The real [VoiceSetting]: a one-word file in the app support directory, as
/// `FileUnitCache` keeps the unit.
///
/// It says how this phone is used and not who uses it, so it is not backed up
/// and erasing a runner's data leaves it.
class FileVoiceSetting implements VoiceSetting {
  FileVoiceSetting({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async =>
      File(p.join((await _directory()).path, 'spoken_cues'));

  @override
  Future<bool> read() async {
    try {
      return (await (await _file()).readAsString()).trim() == 'on';
    } on Object {
      return false;
    }
  }

  @override
  Future<void> write(bool on) async {
    try {
      final File file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(on ? 'on' : 'off');
    } on Object {
      // Costs the runner a press the next time they open the app.
    }
  }
}
