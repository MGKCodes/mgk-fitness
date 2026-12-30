import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/cue_clips.dart';

/// The recorded voice: the clips that ship with the app, and a line made of
/// them.
///
/// The clips sit in a few hundred files under `assets/voice/fable`, with
/// `index.json` saying which file each is in and where
/// (`tool/cue_voice/make_clips.py` makes all of it). A clip is MP3 frames and
/// nothing else, each frame standing alone, so **a line is its clips' bytes
/// end to end**: no decoding, and one sound for the phone to play.
///
/// Nothing is read until the first line is asked for, and a file is read only
/// when a line needs a clip in it.
class ClipVoice {
  ClipVoice({AssetBundle? bundle, this.folder = 'assets/voice/fable'})
    : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// Where the clips are, among the app's assets.
  final String folder;

  Future<_Index?>? _index;

  /// The last few files read, newest last. A run's lines keep coming back to
  /// the same ones (its reps, its paces).
  final Map<int, Uint8List> _files = <int, Uint8List>{};
  static const int _kept = 8;

  /// [line] as one MP3, or null if any part of it was not recorded (or the
  /// clips cannot be read), in which case none of it is said in this voice.
  Future<Uint8List?> audioFor(String line) async {
    final _Index? index = await (_index ??= _read());
    if (index == null) return null;
    final List<String>? pieces = CueClips.piecesFor(
      line,
      index.clips.containsKey,
    );
    if (pieces == null) return null;

    final BytesBuilder audio = BytesBuilder(copy: false);
    for (final String piece in pieces) {
      final _Place place = piece == CueClips.pause
          ? index.pause
          : index.clips[piece]!;
      final Uint8List file = await _file(index, place.file);
      if (place.from + place.length > file.length) return null;
      audio.add(
        Uint8List.sublistView(file, place.from, place.from + place.length),
      );
    }
    return audio.toBytes();
  }

  Future<_Index?> _read() async {
    try {
      final Object? json = jsonDecode(
        await _bundle.loadString('$folder/index.json', cache: false),
      );
      return _Index.from(json! as Map<String, Object?>);
    } on Object {
      // No clips, so the phone's own voice for as long as the app is open.
      return null;
    }
  }

  Future<Uint8List> _file(_Index index, int number) async {
    final Uint8List? kept = _files.remove(number);
    if (kept != null) return _files[number] = kept;
    final ByteData data = await _bundle.load('$folder/${index.files[number]}');
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (_files.length >= _kept) _files.remove(_files.keys.first);
    return _files[number] = bytes;
  }
}

/// Where a clip is: which file, from which byte, for how many.
typedef _Place = ({int file, int from, int length});

class _Index {
  const _Index(this.files, this.pause, this.clips);

  factory _Index.from(Map<String, Object?> json) {
    _Place place(Object? value) {
      final List<Object?> at = value! as List<Object?>;
      return (file: at[0]! as int, from: at[1]! as int, length: at[2]! as int);
    }

    return _Index(
      (json['packs']! as List<Object?>).cast<String>(),
      place(json['pause']),
      <String, _Place>{
        for (final MapEntry<String, Object?> clip
            in (json['clips']! as Map<String, Object?>).entries)
          clip.key: place(clip.value),
      },
    );
  }

  final List<String> files;
  final _Place pause;
  final Map<String, _Place> clips;
}
