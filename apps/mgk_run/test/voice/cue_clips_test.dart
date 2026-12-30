import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/voice/domain/cue_clips.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_units/mgk_units.dart';

/// The cues are spoken from recorded clips, joined. These hold the two halves
/// of that together: every line the app really says can be made from the
/// clips on the list, and a line that cannot is handed back whole.
///
/// To write the list out for `tool/cue_voice/make_clips.py`, run this file
/// with `CUE_CLIPS_OUT` set to where it should go.
void main() {
  final Set<String> recorded = <String>{
    for (final ClipToRecord clip in CueClips.toRecord()) clip.name,
  };
  List<String>? pieces(String line) =>
      CueClips.piecesFor(line, recorded.contains);

  const UnitSystem km = UnitSystem.metric;
  const UnitSystem mi = UnitSystem.imperial;

  PaceBand band(int fast, int slow) => PaceBand(
    fast: Pace.secondsPerKilometer(fast.toDouble()),
    slow: Pace.secondsPerKilometer(slow.toDouble()),
  );

  test('the list is written out when asked for', () {
    final String? out = Platform.environment['CUE_CLIPS_OUT'];
    if (out == null) return;
    File(out).writeAsStringSync(
      jsonEncode(<Object>[
        for (final ClipToRecord clip in CueClips.toRecord()) clip.toJson(),
      ]),
    );
  });

  test('a line is its sentences, with a pause between', () {
    expect(pieces('Jog. Ninety seconds. Very easy.'), <String>[
      'jog.',
      CueClips.pause,
      'ninety seconds.',
      CueClips.pause,
      'very easy.',
    ]);
  });

  test('a sentence with two figures is two clips, cut between them', () {
    expect(
      pieces(
        'Rep three of four. One kilometre. Hold five oh four to five fourteen.',
      ),
      <String>[
        'rep three of four.',
        CueClips.pause,
        'one kilometre.',
        CueClips.pause,
        'hold five oh four',
        'to five fourteen.',
      ],
    );
    expect(pieces('Three kilometres. Five twenty a kilometre.'), <String>[
      'three kilometres.',
      CueClips.pause,
      'five twenty',
      'a kilometre.',
    ]);
    expect(pieces('On for twenty four minutes ten.'), <String>[
      'on for twenty four minutes',
      'ten.',
    ]);
    expect(pieces('On for one hour oh five.'), <String>[
      'on for one hour',
      'oh five.',
    ]);
    expect(pieces('Easy run. No faster than five fifty.'), <String>[
      'easy run.',
      CueClips.pause,
      'no faster than',
      'five fifty.',
    ]);
    expect(pieces('Back to rep three of four.'), <String>[
      'back to',
      'rep three of four.',
    ]);
  });

  test('a distance with a point is read a figure at a time', () {
    expect(pieces('One point two four miles.'), <String>[
      'one point',
      'two',
      'four miles.',
    ]);
    expect(pieces('Twelve point five kilometres.'), <String>[
      'twelve point',
      'five kilometres.',
    ]);
  });

  test('a clip that ends a sentence is not the one that carries on', () {
    // "Five minutes" is a length, a pace asked for and a pace run, and falls
    // at the end of a sentence only in the first two.
    expect(recorded, containsAll(<String>['five minutes.', 'five minutes']));
    expect(pieces('Five minutes.'), <String>['five minutes.']);
    expect(pieces('Five minutes a kilometre.'), <String>[
      'five minutes',
      'a kilometre.',
    ]);
  });

  test('a line with anything in it that was not recorded is handed back', () {
    // The runner's own name for a session.
    expect(pieces('Parkrun. Five kilometres.'), isNull);
    // A pace no plan asks for.
    expect(pieces('Easy run. No faster than twenty five ten.'), isNull);
    // More reps than are counted.
    expect(pieces('Rep three of twenty four.'), isNull);
    // Not sentences at all.
    expect(pieces('Rep three of four'), isNull);
    expect(pieces(''), isNull);
  });

  group('every line the app says can be made from the clips', () {
    void all(Iterable<String> lines) {
      for (final String line in lines) {
        expect(pieces(line), isNotNull, reason: line);
      }
    }

    test('the short ones', () {
      all(<String>[
        CueWords.on,
        CueWords.paused,
        CueWords.resumed,
        CueWords.done,
        CueWords.easeOff,
        CueWords.pickUp,
        CueWords.tenSeconds,
        CueWords.nearlyThere(km),
        CueWords.nearlyThere(mi),
      ]);
    });

    test('a step: every rep, length and pace a plan gives', () {
      RunStep work(SingleStep step, {int? rep, int? of}) =>
          (step: step, rep: rep, of: of);
      final List<String> lines = <String>[];
      for (final UnitSystem unit in <UnitSystem>[km, mi]) {
        for (int of = 1; of <= CueClips.reps; of++) {
          for (int rep = 1; rep <= of; rep++) {
            final RunStep now = work(
              SingleStep.distance(
                role: StepRole.work,
                meters: 400,
                effort: SessionKind.interval,
                pace: band(200 + rep, 210 + of),
              ),
              rep: rep,
              of: of,
            );
            lines
              ..add(CueWords.step(now, unit, capped: false))
              ..add(CueWords.backTo(now));
          }
        }
        // Lengths: the distances and times a session is built from.
        for (final double meters in <double>[
          200, 400, 800, 1000, 1200, 1500, 1600, 2000, 3000, 5000, 8000, //
          10000, 21097.5, 32000,
        ]) {
          for (final StepRole role in StepRole.values) {
            if (role == StepRole.recovery) continue;
            lines.add(
              CueWords.step(
                work(
                  SingleStep.distance(
                    role: role,
                    meters: meters,
                    effort: SessionKind.easy,
                    pace: band(330, 360),
                  ),
                ),
                unit,
                capped: role == StepRole.steady,
              ),
            );
          }
        }
        for (final int seconds in <int>[
          30, 45, 60, 75, 90, 120, 150, 180, 240, 300, 600, 900, 1200, 2700, //
          3600,
        ]) {
          for (final StepRole role in <StepRole>[
            StepRole.warmUp,
            StepRole.recovery,
            StepRole.coolDown,
          ]) {
            final RunStep now = work(
              SingleStep.time(
                role: role,
                duration: Duration(seconds: seconds),
                estimatedMeters: 250,
                effort: SessionKind.recovery,
              ),
            );
            lines
              ..add(CueWords.step(now, unit, capped: false))
              ..add(CueWords.backTo(now));
          }
        }
      }
      all(lines);
    });

    test('a pace asked for, anywhere a plan can put one', () {
      final List<String> lines = <String>[];
      // Three minutes a kilometre to just under ten, a second at a time, and
      // in miles as far as the clips go (a second under sixteen minutes).
      for (int pace = 180; pace < 600; pace++) {
        for (final UnitSystem unit in <UnitSystem>[km, mi]) {
          if (unit == mi && (pace + 17) * 1.609344 > CueClips.askTo) continue;
          lines
            ..add(
              CueWords.session(
                'Easy run',
                unit,
                meters: 8000,
                band: band(pace, pace + 17),
                capped: true,
              ),
            )
            ..add(
              CueWords.session(
                'Threshold run',
                unit,
                meters: 6500,
                band: band(pace, pace + 9),
                capped: false,
              ),
            )
            ..add(
              CueWords.session(
                'Long run',
                unit,
                band: band(pace, pace),
                capped: false,
              ),
            );
        }
      }
      all(lines);
    });

    test('a split and the finish it points at', () {
      final List<String> lines = <String>[];
      for (final UnitSystem unit in <UnitSystem>[km, mi]) {
        for (int whole = 1; whole <= 100; whole++) {
          lines.add(
            CueWords.split(whole, Duration(seconds: 150 + whole * 7), unit),
          );
        }
        for (int pace = CueClips.ranFrom; pace <= CueClips.ranTo; pace++) {
          lines.add(CueWords.split(3, Duration(seconds: pace), unit));
        }
      }
      for (int seconds = 60; seconds < 10 * 3600 - 60; seconds += 37) {
        lines.add(CueWords.projected(Duration(seconds: seconds)));
      }
      all(lines);
    });

    test('what a planned run is called', () {
      all(<String>[
        for (final String name in <String>[
          'Recovery run',
          'Easy run',
          'Long run',
          'Marathon pace run',
          'Threshold run',
          'Intervals',
          'Time trial',
        ])
          CueWords.session(name, km, meters: 5000, capped: false),
      ]);
    });
  });

  test('the clips that ship are the clips on the list', () {
    final File index = File('assets/voice/fable/index.json');
    expect(
      index.existsSync(),
      isTrue,
      reason: 'run tool/cue_voice/make_clips.py',
    );
    final Map<String, Object?> shipped =
        jsonDecode(index.readAsStringSync()) as Map<String, Object?>;
    final Set<String> names = (shipped['clips']! as Map<String, Object?>).keys
        .toSet();
    expect(names.difference(recorded), isEmpty);
    expect(recorded.difference(names), isEmpty);
  }, skip: !File('assets/voice/fable/index.json').existsSync());
}
