import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/voice/data/clip_run_speaker.dart';
import 'package:mgk_run/src/features/voice/data/clip_voice.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_run/src/features/voice/domain/run_speaker.dart';
import 'package:mgk_units/mgk_units.dart';

/// Assets answered from memory, or from the folder the app ships.
class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);

  /// The real clips, read from disk as the app reads them from its bundle.
  _Bundle.shipped() : files = null;

  final Map<String, List<int>>? files;
  final List<String> read = <String>[];

  @override
  Future<ByteData> load(String key) async {
    read.add(key);
    final List<int>? bytes = files == null
        ? (File(key).existsSync() ? File(key).readAsBytesSync() : null)
        : files![key];
    if (bytes == null) throw StateError('No asset $key');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

class _Player implements LinePlayer {
  final List<Uint8List> played = <Uint8List>[];
  int stops = 0;
  Object? fails;
  Completer<void>? holding;

  @override
  Future<void> play(Uint8List audio) async {
    if (fails != null) throw fails!;
    played.add(audio);
    await holding?.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    holding?.complete();
  }
}

class _Phone implements RunSpeaker {
  final List<String> said = <String>[];
  int stops = 0;

  @override
  Future<void> speak(String line) async => said.add(line);

  @override
  Future<void> stop() async => stops++;
}

void main() {
  // Two files of made-up clips: each clip a run of one byte, so a line's bytes
  // show which clips it was made of and in what order.
  _Bundle made() => _Bundle(<String, List<int>>{
    'v/index.json': utf8.encode(
      jsonEncode(<String, Object>{
        'voice': 'test',
        'packs': <String>['000.mp3', '001.mp3'],
        'pause': <int>[0, 0, 2],
        'clips': <String, List<int>>{
          'jog.': <int>[0, 2, 3],
          'very easy.': <int>[1, 0, 2],
          'hold five oh four': <int>[1, 2, 4],
          'to five fourteen.': <int>[0, 5, 1],
          'cut short.': <int>[1, 5, 9],
        },
      }),
    ),
    'v/000.mp3': <int>[0, 0, 1, 1, 1, 2],
    'v/001.mp3': <int>[3, 3, 4, 4, 4, 4],
  });

  group('a line made of clips', () {
    test(
      'is their bytes end to end, with the pause between sentences',
      () async {
        final ClipVoice voice = ClipVoice(bundle: made(), folder: 'v');
        expect(await voice.audioFor('Jog. Very easy.'), <int>[
          1, 1, 1, // jog.
          0, 0, // the pause
          3, 3, // very easy.
        ]);
        expect(
          await voice.audioFor('Hold five oh four to five fourteen.'),
          <int>[
            4, 4, 4, 4, // hold five oh four
            2, // to five fourteen.
          ],
        );
      },
    );

    test('is not made at all if any of it was not recorded', () async {
      final ClipVoice voice = ClipVoice(bundle: made(), folder: 'v');
      expect(await voice.audioFor('Jog. Ninety seconds. Very easy.'), isNull);
      expect(await voice.audioFor('Parkrun.'), isNull);
    });

    test('is not made from a clip its file does not hold', () async {
      final ClipVoice voice = ClipVoice(bundle: made(), folder: 'v');
      expect(await voice.audioFor('Cut short.'), isNull);
    });

    test('reads the list once, and a file only when a line needs it', () async {
      final _Bundle bundle = made();
      final ClipVoice voice = ClipVoice(bundle: bundle, folder: 'v');
      await voice.audioFor('Jog.');
      await voice.audioFor('Jog.');
      expect(bundle.read, <String>['v/index.json', 'v/000.mp3']);
    });

    test('is never made where the clips cannot be read', () async {
      final ClipVoice none = ClipVoice(
        bundle: _Bundle(<String, List<int>>{}),
        folder: 'v',
      );
      expect(await none.audioFor('Jog.'), isNull);
      final ClipVoice broken = ClipVoice(
        bundle: _Bundle(<String, List<int>>{
          'v/index.json': utf8.encode('{"packs": 3}'),
        }),
        folder: 'v',
      );
      expect(await broken.audioFor('Jog.'), isNull);
    });
  });

  group('who says a line', () {
    late _Player player;
    late _Phone phone;
    Uint8List? audio;
    late ClipRunSpeaker speaker;

    setUp(() {
      player = _Player();
      phone = _Phone();
      audio = Uint8List.fromList(<int>[7, 7]);
      speaker = ClipRunSpeaker(
        audioFor: (String line) async => audio,
        player: player,
        fallback: phone,
      );
    });

    test('the recorded voice, where the line can be made', () async {
      await speaker.speak('Jog.');
      expect(player.played, hasLength(1));
      expect(phone.said, isEmpty);
    });

    test('the phone, for a line with no clips', () async {
      audio = null;
      await speaker.speak('Parkrun.');
      expect(player.played, isEmpty);
      expect(phone.said, <String>['Parkrun.']);
    });

    test('the phone, where the clips cannot be made into a line', () async {
      speaker = ClipRunSpeaker(
        audioFor: (String line) => throw StateError('no assets'),
        player: player,
        fallback: phone,
      );
      await speaker.speak('Jog.');
      expect(phone.said, <String>['Jog.']);
    });

    test('the phone, where the line cannot be played', () async {
      player.fails = StateError('no player');
      await speaker.speak('Jog.');
      expect(phone.said, <String>['Jog.']);
    });

    test(
      'nobody twice: a line cut off is not said again by the phone',
      () async {
        player.holding = Completer<void>();
        final Future<void> line = speaker.speak('Jog.');
        await pumpEventQueue();
        await speaker.stop();
        await line;
        expect(player.stops, 1);
        expect(phone.stops, 1);
        expect(phone.said, isEmpty);
      },
    );

    test('a line stopped while it was being made is not begun', () async {
      final Completer<Uint8List?> making = Completer<Uint8List?>();
      speaker = ClipRunSpeaker(
        audioFor: (String line) => making.future,
        player: player,
        fallback: phone,
      );
      final Future<void> line = speaker.speak('Jog.');
      await speaker.stop();
      making.complete(audio);
      await line;
      expect(player.played, isEmpty);
      expect(phone.said, isEmpty);
    });
  });

  test('one file knows the plugins that play a line', () {
    final Iterable<String> who = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) {
          final String code = f.readAsStringSync();
          return code.contains('package:just_audio') ||
              code.contains('package:audio_session');
        })
        .map((f) => f.uri.pathSegments.last);
    expect(who, <String>['plugin_line_player.dart']);
  });

  group('the clips that ship', () {
    final bool shipped = File('assets/voice/fable/index.json').existsSync();

    // To hear what a run will sound like, run this file with `CUE_LINES_OUT`
    // set to a folder: each line below is written there as the app makes it.
    test('some lines are written out when asked for', () async {
      final String? out = Platform.environment['CUE_LINES_OUT'];
      if (out == null) return;
      final ClipVoice voice = ClipVoice(bundle: _Bundle.shipped());
      PaceBand band(int fast, int slow) => PaceBand(
        fast: Pace.secondsPerKilometer(fast.toDouble()),
        slow: Pace.secondsPerKilometer(slow.toDouble()),
      );
      final RunStep rep = (
        step: SingleStep.distance(
          role: StepRole.work,
          meters: 1000,
          effort: SessionKind.threshold,
          pace: band(304, 314),
        ),
        rep: 3,
        of: 4,
      );
      const RunStep jog = (
        step: SingleStep.time(
          role: StepRole.recovery,
          duration: Duration(seconds: 90),
          estimatedMeters: 250,
          effort: SessionKind.recovery,
        ),
        rep: 3,
        of: 4,
      );
      final Map<String, String> lines = <String, String>{
        'on': CueWords.on,
        'session': CueWords.session(
          'Long run',
          UnitSystem.metric,
          meters: 18500,
          band: band(350, 380),
          capped: true,
        ),
        'rep': CueWords.step(rep, UnitSystem.metric, capped: false),
        'rep-miles': CueWords.step(rep, UnitSystem.imperial, capped: false),
        'nearly': CueWords.nearlyThere(UnitSystem.metric),
        'jog': CueWords.step(jog, UnitSystem.metric, capped: false),
        'ten-seconds': CueWords.tenSeconds,
        'back-to': CueWords.backTo(rep),
        'ease-off': CueWords.easeOff,
        'pick-up': CueWords.pickUp,
        'split': CueWords.split(
          3,
          const Duration(seconds: 320),
          UnitSystem.metric,
        ),
        'split-race':
            '${CueWords.split(10, const Duration(seconds: 302), UnitSystem.metric)} '
            '${CueWords.projected(const Duration(hours: 1, minutes: 46, seconds: 12))}',
        'paused': CueWords.paused,
        'resumed': CueWords.resumed,
        'done': CueWords.done,
      };
      final StringBuffer said = StringBuffer();
      for (final MapEntry<String, String> line in lines.entries) {
        final Uint8List? audio = await voice.audioFor(line.value);
        expect(audio, isNotNull, reason: line.value);
        File('$out/${line.key}.mp3').writeAsBytesSync(audio!);
        said.writeln('${line.key}\t${line.value}');
      }
      File('$out/lines.tsv').writeAsStringSync(said.toString());
    }, skip: !shipped);

    test('make every kind of line the app says, as bare MP3 frames', () async {
      final ClipVoice voice = ClipVoice(bundle: _Bundle.shipped());
      const RunStep rep = (
        step: SingleStep.distance(
          role: StepRole.work,
          meters: 1000,
          effort: SessionKind.threshold,
          pace: PaceBand(
            fast: Pace.secondsPerKilometer(304),
            slow: Pace.secondsPerKilometer(314),
          ),
        ),
        rep: 3,
        of: 4,
      );
      for (final String line in <String>[
        CueWords.on,
        CueWords.done,
        CueWords.tenSeconds,
        CueWords.nearlyThere(UnitSystem.metric),
        CueWords.step(rep, UnitSystem.metric, capped: false),
        CueWords.step(rep, UnitSystem.imperial, capped: false),
        CueWords.backTo(rep),
        CueWords.split(3, const Duration(seconds: 320), UnitSystem.metric),
        CueWords.projected(const Duration(minutes: 24, seconds: 10)),
        CueWords.projected(const Duration(hours: 1, minutes: 46)),
        CueWords.session(
          'Long run',
          UnitSystem.metric,
          meters: 18500,
          capped: true,
          band: const PaceBand(
            fast: Pace.secondsPerKilometer(350),
            slow: Pace.secondsPerKilometer(380),
          ),
        ),
      ]) {
        final Uint8List? audio = await voice.audioFor(line);
        expect(audio, isNotNull, reason: line);
        // MPEG-2 Layer III at 24 kHz and 32 kbps: every frame is 96 bytes and
        // begins with the same four, so a joined line is whole frames.
        expect(audio!.length % 96, 0, reason: line);
        for (int at = 0; at < audio.length; at += 96) {
          expect(audio.sublist(at, at + 2), <int>[0xFF, 0xF3], reason: line);
        }
      }
    }, skip: !shipped);
  });
}
