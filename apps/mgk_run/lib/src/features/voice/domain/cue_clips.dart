import 'cue_words.dart';

/// **Which recorded clips make up a spoken line.**
///
/// The phone's own voice sounds like a machine (heard on a phone, 30 December
/// 2026), so the cues are spoken from clips recorded once in a better one and
/// shipped with the app. A line cannot be recorded whole: there are too many
/// reps, distances and paces. It is joined from shorter clips, a sentence at
/// a time, and a sentence with two figures in it from two.
///
/// **A clip is named by the words it says**, in lower case. One that ends a
/// sentence ends with its full stop (`to five fourteen.`); one that is carried
/// on from does not (`hold five oh four`). The two are different recordings,
/// because a voice falls at the end of a sentence and not before.
///
/// Nothing here knows about audio. [piecesFor] answers a list of names, and
/// null where any part of the line has no clip: the whole line is then left to
/// the phone's voice, since two voices in one sentence is worse than either.
abstract final class CueClips {
  /// The pause between two sentences, as a piece of its own.
  static const String pause = '|';

  /// The clips that say [line], in order, or null if any of it has none.
  ///
  /// [has] says whether a clip by that name was recorded.
  static List<String>? piecesFor(String line, bool Function(String name) has) {
    final Iterable<RegExpMatch> sentences = _sentence.allMatches(line);
    final List<String> pieces = <String>[];
    int covered = 0;
    for (final RegExpMatch found in sentences) {
      final String sentence = found.group(0)!.trim().toLowerCase();
      covered += found.group(0)!.length;
      final List<String>? clips = _clipsFor(sentence, has);
      if (clips == null) return null;
      if (pieces.isNotEmpty) pieces.add(pause);
      pieces.addAll(clips);
    }
    // Anything that is not a run of sentences is not ours to say.
    if (pieces.isEmpty || covered != line.length) return null;
    return pieces;
  }

  static final RegExp _sentence = RegExp(r'\s*[^.]+\.');

  /// Where a sentence that is not one clip may be cut, most particular first.
  /// Each is tried in turn, and taken only if every part of it was recorded.
  static final List<RegExp> _cuts = <RegExp>[
    // `hold five oh four` / `to five fourteen.`
    RegExp(r'^(hold .+) (to .+\.)$'),
    // `hold` / `five twenty.`, `no faster than` / `five twenty.`
    RegExp(r'^(hold|no faster than) (.+\.)$'),
    // `five twenty` / `a kilometre.`
    RegExp(r'^(.+) (a (?:kilometre|mile)\.)$'),
    // `back to` / `rep three of four.`
    RegExp(r'^(back to) (rep .+\.)$'),
    // `two minutes` / `thirty.`, `on for one hour` / `forty six.`
    RegExp(r'^(.+ (?:minutes?|hours?)) (.+\.)$'),
  ];

  /// `one point` / `two` / `four miles.`
  static final RegExp _decimal = RegExp(
    r'^(.+ point) ((?:\w+ )*)(\w+ (?:kilometres|miles)\.)$',
  );

  static List<String>? _clipsFor(String sentence, bool Function(String) has) {
    if (has(sentence)) return <String>[sentence];
    for (final RegExp cut in _cuts) {
      final RegExpMatch? parts = cut.firstMatch(sentence);
      if (parts == null) continue;
      final String first = parts.group(1)!;
      final String rest = parts.group(2)!;
      if (has(first) && has(rest)) return <String>[first, rest];
    }
    final RegExpMatch? figure = _decimal.firstMatch(sentence);
    if (figure != null) {
      final List<String> clips = <String>[
        figure.group(1)!,
        ...figure.group(2)!.trim().split(' ').where((d) => d.isNotEmpty),
        figure.group(3)!,
      ];
      if (clips.every(has)) return clips;
    }
    return null;
  }

  // ---- What is recorded ------------------------------------------------------

  /// The fastest and slowest pace a runner can be *asked* for by a clip, in
  /// seconds a kilometre or a mile: three minutes to a second under sixteen.
  /// A plan outside that is spoken by the phone's voice.
  static const int askFrom = 3 * 60;
  static const int askTo = 16 * 60 - 1;

  /// The same for a pace a runner is *told* they ran, which goes wider.
  static const int ranFrom = 2 * 60 + 30;
  static const int ranTo = 21 * 60 - 1;

  /// The most reps a session can have and still be counted aloud by a clip.
  static const int reps = 20;

  /// **Every clip there is to record**, each with the sentence it is cut from.
  ///
  /// `tool/cue_voice/make_clips.py` reads this list (written out by
  /// `test/voice/cue_clips_test.dart`) and makes the audio, so what is recorded
  /// and what [piecesFor] asks for come from one place. A clip is cut from a
  /// sentence with commas where the app will join, so each part has the fall
  /// or the carry of where it will sit.
  static List<ClipToRecord> toRecord() {
    final Map<String, ClipToRecord> all = <String, ClipToRecord>{};
    void whole(String sentence) {
      final String name = sentence.toLowerCase();
      all[name] = ClipToRecord(name, sentence, 0);
    }

    // [said] is the sentence with a comma at each join.
    void parts(String said) {
      final List<String> names = said.toLowerCase().split(', ');
      for (int i = 0; i < names.length; i++) {
        all.putIfAbsent(names[i], () => ClipToRecord(names[i], said, i));
      }
    }

    String n(int i) => CueWords.number(i);
    String cap(String words) =>
        '${words[0].toUpperCase()}${words.substring(1)}';

    for (final String line in <String>[
      CueWords.on,
      CueWords.paused,
      CueWords.resumed,
      CueWords.done,
      CueWords.easeOff,
      CueWords.pickUp,
      CueWords.tenSeconds,
      'One hundred metres left.',
      'One hundred yards left.',
      'Warm up.',
      'Cool down.',
      'Jog.',
      'Main block.',
      'Easy.',
      'Very easy.',
      'Back to the warm up.',
      'Back to the cool down.',
      'Back to the jog.',
      'Back to the main block.',
      // What a planned run is called (`kindLabel`). A runner's own name for
      // one ("parkrun") has no clip.
      'Recovery run.',
      'Easy run.',
      'Long run.',
      'Marathon pace run.',
      'Threshold run.',
      'Intervals.',
      'Time trial.',
    ]) {
      whole(line);
    }

    for (int of = 1; of <= reps; of++) {
      for (int rep = 1; rep <= of; rep++) {
        whole('Rep ${n(rep)} of ${n(of)}.');
      }
    }
    parts('Back to, rep three of four.');

    // How long a step is.
    for (int metres = 50; metres < 1000; metres += 50) {
      whole('${cap(CueWords.count(metres, 'metre'))}.');
    }
    for (int i = 1; i <= 100; i++) {
      whole('${cap(CueWords.count(i, 'kilometre'))}.');
      whole('${cap(CueWords.count(i, 'mile'))}.');
    }
    for (int i = 0; i <= 99; i++) {
      parts('${cap(n(i))} point, five kilometres.');
    }
    for (int d = 0; d <= 9; d++) {
      parts('Three point, ${n(d)}, five miles.');
      parts('Three point, ${n(d)} kilometres.');
      parts('Three point, ${n(d)} miles.');
    }
    for (int s = 1; s < 120; s++) {
      whole('${cap(CueWords.count(s, 'second'))}.');
    }
    for (int m = 2; m <= 120; m++) {
      whole('${cap(CueWords.count(m, 'minute'))}.');
      parts('${cap(CueWords.count(m, 'minute'))}, thirty.');
    }
    // What follows the minutes or the hour: `thirty.`, `oh five.`
    for (int s = 1; s <= 59; s++) {
      parts('Twelve minutes, ${n(s)}.');
      if (s < 10) parts('On for one hour, oh ${n(s)}.');
    }

    // The finish it is heading for.
    for (int m = 1; m <= 59; m++) {
      whole('On for ${CueWords.count(m, 'minute')}.');
      parts('On for ${CueWords.count(m, 'minute')}, thirty.');
    }
    for (int h = 1; h <= 9; h++) {
      whole('On for ${CueWords.count(h, 'hour')}.');
      parts('On for ${CueWords.count(h, 'hour')}, thirty.');
    }

    // A pace asked for.
    parts('Hold, five twenty.');
    parts('No faster than, five twenty.');
    for (int pace = askFrom; pace <= askTo; pace++) {
      final String clock = CueWords.clock(pace);
      parts('Hold $clock, to $clock.');
      parts('No faster than, $clock.');
    }
    // A pace run.
    parts('Five twenty, a kilometre.');
    parts('Five twenty, a mile.');
    for (int pace = ranFrom; pace <= ranTo; pace++) {
      parts('${cap(CueWords.clock(pace))}, a kilometre.');
    }

    return all.values.toList();
  }
}

/// One clip to record: the words it says, and where they are cut from.
class ClipToRecord {
  const ClipToRecord(this.name, this.said, this.part);

  /// What the clip is called, which is what it says.
  final String name;

  /// The sentence the voice is given, with a comma at each place it is cut.
  final String said;

  /// Which part of [said] this clip is, counting the commas from nought.
  final int part;

  Map<String, Object> toJson() => <String, Object>{
    'name': name,
    'said': said,
    'part': part,
  };
}
