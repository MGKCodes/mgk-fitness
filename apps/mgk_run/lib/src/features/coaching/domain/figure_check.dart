/// **Is every figure in what the coach wrote one the app gave it?**
///
/// The coach writes a few words on Run's screens (`screen_words.dart`), and
/// a wrong figure there reads as a fact about somebody's training. The server
/// does not look: this is the only check, and it is on all four surfaces.
///
/// Pure Dart. **Everything it cannot place is refused.** The cost of refusing a
/// good answer is that the runner reads the app's own words instead, and the
/// cost of passing a bad one is a number that was never true.
///
/// What it does: reads the figures out of the text sent and out of the answer
/// the same way, each with the unit it is in, and refuses the answer unless
/// every one of its figures is among those sent. Number words are figures:
/// "three kilometres" is 3 km.
///
/// **When unsure it refuses, so it loses some true answers.** An amount that is
/// how far apart two things are ("8 km short", "44:08 quicker") is a sum the
/// model did, and passes only when the app wrote the same amount with the same
/// word. So does an amount with a rate after it ("8 km daily"), or a distance
/// by its name ("a marathon").
///
/// **What it still cannot catch:**
///  * a figure that was sent, used for the wrong thing: "You ran 34 km" when
///    34 km was the week's target, a true pace put on the wrong split, a
///    difference said without one of the words in [_compares] ("You missed
///    8 km");
///  * "nearly 8 km" and "under 44:08", which pass when 8 km and 44:08 were sent;
///  * a claim with no figure in it: "You finished faster", "your best yet",
///    "your first run this week", "a few runs", "every run", "Tuesday".
library;

/// Whether [answer], in the parts it is shown in, holds no figure that is not
/// in [sent].
///
/// The parts are read one at a time and then together, because a headline that
/// ends "You ran 10" and a sentence that begins "minutes" make a figure neither
/// of them holds.
bool figuresWereSent({
  required Iterable<String> sent,
  required List<String> answer,
}) {
  final given = <Figure>{
    for (final text in sent) ...?figuresIn(text, ours: true),
  };
  bool holds(String text) {
    final figures = figuresIn(text);
    return figures != null &&
        figures.every(
          (f) =>
              f.isSure &&
              (given.contains(f) ||
                  f.unit == _race &&
                      _raceLengths[f.value]!.any(given.contains)),
        );
  }

  return answer.every(holds) && holds(answer.join(' '));
}

/// A number and what it is a number of.
class Figure {
  const Figure(this.value, this.unit);

  /// As it was written, but for the commas in a thousand.
  /// "8.0" is not "8": an answer has to copy, not restate.
  final String value;

  /// "km", "/km", "time", "min", "of 10", "date december", or [unsure].
  final String unit;

  /// The unit of a number nobody can place: "You ran 10."
  static const String unsure = '?';

  bool get isSure => unit != unsure;

  @override
  bool operator ==(Object other) =>
      other is Figure && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  @override
  String toString() => '$value [$unit]';
}

/// Every figure in [text] with its unit, or null when it holds something that
/// might be a figure and cannot be read.
///
/// [ours] is text the app wrote. An amount in it that cannot be read ("twice")
/// is passed over rather than taking every other figure with it: it gives the
/// answer nothing either way.
List<Figure>? figuresIn(String text, {bool ours = false}) {
  final plain = _plain(text, ours: ours);
  if (plain == null) return null;
  final tokens = _tokens(plain, ours: ours);
  if (tokens == null) return null;
  final reader = _Reader(
    tokens,
    ours: ours,
    // The one sentence that gives its unit once for a whole list:
    // `splitsLine` in `training_prose.dart`.
    listedPace: plain.contains('given as pace per kilometre')
        ? '/km'
        : plain.contains('given as pace per mile')
        ? '/mi'
        : null,
  );
  return <Figure>[
    for (var i = 0; i < tokens.length; i++)
      if (reader.raceAt(i) case final String race)
        Figure(race, _race)
      else if (reader.isHalfOfRace(i))
        // Read with the marathon after it.
        ...const <Figure>[]
      else if (tokens[i].isNumber)
        Figure(tokens[i].text, reader.unitOf(i))
      else
        ?reader.oneOf(i),
  ];
}

const String _race = 'race';

/// What each named race is as a length, in the ways the app writes one.
const Map<String, List<Figure>> _raceLengths = <String, List<Figure>>{
  'marathon': <Figure>[
    Figure('42.195', 'km'),
    Figure('42.2', 'km'),
    Figure('42', 'km'),
    Figure('26.2', 'mi'),
    Figure('26', 'mi'),
  ],
  'half marathon': <Figure>[
    Figure('21.0975', 'km'),
    Figure('21.1', 'km'),
    Figure('21', 'km'),
    Figure('13.1', 'mi'),
    Figure('13', 'mi'),
  ],
};

/// One way of writing each thing, or null for a character that could hide a
/// figure: "½", "①", "5️⃣", an Arabic digit, a zero-width space.
///
/// **Nor any letter but a to z**, once the accents English borrows are off: an
/// "\u0456" that is not an i makes a "five" nobody can read as one.
String? _plain(String text, {required bool ours}) {
  final plain = text
      .toLowerCase()
      .replaceAllMapped(
        RegExp('[\u00e0-\u00fc]'),
        (m) => _accents[m[0]] ?? m[0]!,
      )
      .replaceAll(RegExp('[\u00a0\u2007\u2009\u202f]'), ' ')
      .replaceAll(RegExp('[\u2018\u2019]'), "'")
      .replaceAll(RegExp('[\u2010\u2011\u2012\u2013\u2014]'), '-')
      // "5 × 1 km" and "5x1km".
      .replaceAll('\u00d7', ' x ')
      .replaceAllMapped(RegExp(r'(\d)\s*x\s*(?=\d)'), (m) => '${m[1]} x ');
  final hidden = RegExp(
    r'[^\P{N}0-9]|[^\P{L}a-z]|[\p{M}\p{Cf}\u2212]',
    unicode: true,
  );
  if (hidden.hasMatch(plain)) return null;
  // Sums, amounts of money and marks that are not writing.
  if (!ours && RegExp(r'[+=<>\u00b1\u2248~^*_#|\\{}\u00b0]').hasMatch(plain)) {
    return null;
  }
  // "5 :31" and "44 08": one figure broken in two, or two run together.
  if (RegExp(r'\d\s+[.,:]?\d|\d\s*:\s+\d|\d\s+:').hasMatch(plain)) return null;
  return plain;
}

const Map<String, String> _accents = <String, String>{
  '\u00e0': 'a', '\u00e1': 'a', '\u00e2': 'a', '\u00e4': 'a', //
  '\u00e7': 'c', '\u00e8': 'e', '\u00e9': 'e', '\u00ea': 'e', '\u00eb': 'e',
  '\u00ee': 'i', '\u00ef': 'i', '\u00f1': 'n', '\u00f3': 'o', '\u00f4': 'o',
  '\u00f6': 'o', '\u00fa': 'u', '\u00fb': 'u', '\u00fc': 'u',
};

class _Token {
  const _Token(this.text, this.start, this.end, {this.isNumber = false});

  final String text;
  final int start;
  final int end;
  final bool isNumber;

  bool get isWord => !isNumber && _letters.hasMatch(text);

  static final RegExp _letters = RegExp('^[a-z]');
}

/// [text] cut up, with number words made numbers. Null when a word is an
/// amount that cannot be written as one.
List<_Token>? _tokens(String text, {required bool ours}) {
  final raw = <_Token>[
    for (final m in RegExp(
      r"\d+(?:[.,:]\d+)*|[a-z]+(?:'[a-z]+)*|[^\s]",
    ).allMatches(text))
      _Token(
        RegExp(r'^\d').hasMatch(m[0]!) ? _digits(m[0]!) : m[0]!,
        m.start,
        m.end,
        isNumber: RegExp(r'^\d').hasMatch(m[0]!),
      ),
  ];

  final out = <_Token>[];
  for (var i = 0; i < raw.length; i++) {
    final token = raw[i];
    final word = token.text;
    if (!token.isWord) {
      out.add(token);
      continue;
    }
    final (int, int)? spelled = _spelled(raw, i);
    if (spelled != null) {
      final (value, last) = spelled;
      if (value == 1 && last == i && _standsForAThing(raw, i)) {
        out.add(token);
        continue;
      }
      out.add(_Token('$value', token.start, raw[last].end, isNumber: true));
      i = last;
      continue;
    }
    if (!ours &&
        (_unwritable.contains(word) ||
            word.endsWith('fold') ||
            // "A few more" is how far apart two things are.
            (word == 'few' &&
                i + 1 < raw.length &&
                _compares.contains(raw[i + 1].text)) ||
            (word == 'once' && !_isWhen(raw, i)))) {
      return null;
    }
    if (_parts.contains(word)) {
      // "90 seconds", "one second".
      final after = word.startsWith('second') && i > 0 && _isAmount(raw, i - 1);
      // "By seconds", and "a few seconds": no figure in either.
      if (!after && word != 'seconds') {
        out.add(_Token(word, token.start, token.end, isNumber: true));
        continue;
      }
    }
    out.add(token);
  }
  return out;
}

/// "1,200" is 1200. Any other comma stays, and so matches only itself.
String _digits(String text) =>
    RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(text)
    ? text.replaceAll(',', '')
    : text;

bool _isAmount(List<_Token> raw, int i) =>
    raw[i].isNumber ||
    _small.containsKey(raw[i].text) ||
    _tens.containsKey(raw[i].text) ||
    (raw[i].text == '-' && i > 0 && _isAmount(raw, i - 1));

const Map<String, int> _small = <String, int>{
  'zero': 0, 'nil': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, //
  'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
  'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15,
  'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
};

const Map<String, int> _tens = <String, int>{
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, //
  'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
};

/// The number spelled out from [i], and the token it ends on. "Twenty-five" is
/// 25; past a hundred is not read, and "hundred" is refused as a word.
(int, int)? _spelled(List<_Token> raw, int i) {
  final word = raw[i].text;
  final small = _small[word];
  if (small != null) return (small, i);
  final tens = _tens[word];
  if (tens == null) return null;
  var next = i + 1;
  if (next < raw.length && raw[next].text == '-') next++;
  final ones = next < raw.length ? _small[raw[next].text] : null;
  return ones != null && ones > 0 && ones < 10
      ? (tens + ones, next)
      : (tens, i);
}

/// Amounts with no one figure to look for.
const Set<String> _unwritable = <String>{
  'hundred', 'hundreds', 'thousand', 'thousands', 'million', 'millions', //
  'tens', 'dozen', 'dozens', 'couple', 'pair', 'twice', 'thrice',
  'double', 'doubled', 'doubles', 'doubling', 'triple', 'tripled',
  'treble', 'trebled', 'quadruple', 'quadrupled', 'halve', 'halved',
  'halving', 'halfway', 'fortnight', 'fortnights', 'decade', 'century',
  'billion', 'billions', 'trillion', 'trillions', 'triples', 'tripling',
  'trebles', 'trebling', 'quadruples', 'quadrupling', 'several', 'both',
  'single', 'sole', 'duo', 'trio', 'quartet', 'umpteen', 'umpteenth',
  'fortieth', 'fiftieth', 'sixtieth', 'seventieth', 'eightieth', 'ninetieth',
  'hundredth', 'hundredths', 'thousandth', 'thousandths', 'millionth',
  'billionth',
  // "The low fives". Not "ones": "the easy ones" are only runs.
  'twos', 'threes', 'fours', 'fives', 'sixes', 'sevens', 'eights', 'nines',
  'twenties', 'thirties', 'forties', 'fifties', 'sixties', 'seventies',
  'eighties', 'nineties', 'teens',
  // Distances by names the app never gives one.
  'ultra', 'ultras', 'ultramarathon', 'ultramarathons', 'parkrun', 'parkruns',
};

/// After an amount, or before it, these make it so much in every one of
/// something.
const Set<String> _often = <String>{
  'hourly', 'daily', 'nightly', 'weekly', 'fortnightly', 'monthly', //
  'yearly', 'annually',
};

/// After an amount, these make it how far apart two things are.
const Set<String> _compares = <String>{
  'quicker', 'slower', 'faster', 'more', 'less', 'fewer', 'further', //
  'farther', 'longer', 'shorter', 'over', 'under', 'ahead', 'behind', 'short',
  'up', 'down', 'above', 'below', 'extra', 'additional', 'better', 'worse',
  'greater', 'higher', 'lower', 'bigger', 'smaller', 'beyond', 'shy', 'clear',
  'adrift', 'earlier', 'later', 'sooner', 'off', 'apart', 'too', 'plus',
  'quick', 'slow', 'fast',
};

/// And before one.
const Set<String> _differs = <String>{
  'by', 'another', 'extra', 'additional', 'further', 'minus', 'plus', //
  'up', 'down',
};

/// Parts of a thing, and places in a row past the first. Each counts as a
/// figure and passes only beside the word it was sent beside: "second half"
/// when "second half" was sent.
const Set<String> _parts = <String>{
  'half', 'halves', 'quarter', 'quarters', 'second', 'seconds', 'third', //
  'thirds', 'fourth', 'fourths', 'fifth', 'fifths', 'sixth', 'sixths',
  'seventh', 'eighth', 'ninth', 'tenth', 'tenths', 'eleventh', 'twelfth',
  'thirteenth', 'fourteenth', 'fifteenth', 'sixteenth', 'seventeenth',
  'eighteenth', 'nineteenth', 'twentieth', 'thirtieth',
};

/// "Once you are warm" is a time and "you ran once" is a count. "Once this" is
/// taken for the count, as in "once this week".
bool _isWhen(List<_Token> raw, int i) =>
    i + 1 < raw.length &&
    const <String>{
      'you', 'your', "you're", "you've", 'the', 'it', "it's", 'they', //
      'again',
    }.contains(raw[i + 1].text);

/// Whether "one" at [i] is a word for a thing and not a count: "this one",
/// "the easy one". Any other is a figure, so "you missed one" is.
bool _standsForAThing(List<_Token> raw, int i) {
  if (_countsOne(raw, i) || i == 0) return false;
  bool points(int at) =>
      at >= 0 &&
      const <String>{
        'the', 'this', 'that', 'a', 'an', 'your', 'each', 'every', 'which', //
        'any', 'no', 'next', 'last', 'another',
      }.contains(raw[at].text);
  return points(i - 1) ||
      points(i - 2) && raw[i - 1].isWord && !_counted(raw[i - 1].text);
}

/// Whether "one" at [i] counts something: "one run", "one easy run", "one or
/// two".
bool _countsOne(List<_Token> raw, int i) {
  if (i + 1 >= raw.length) return false;
  final next = raw[i + 1].text;
  if (next == '-') return i + 2 < raw.length && _counted(raw[i + 2].text);
  if (raw[i + 1].isNumber || _counted(next)) return true;
  if (const <String>{'or', 'and', 'to', 'in', 'out'}.contains(next)) {
    return i + 2 < raw.length &&
        (raw[i + 2].isNumber ||
            raw[i + 2].text == 'of' ||
            _spelled(raw, i + 2) != null ||
            _parts.contains(raw[i + 2].text));
  }
  return raw[i + 1].isWord &&
      !_plainWords.contains(next) &&
      i + 2 < raw.length &&
      _counted(raw[i + 2].text);
}

bool _counted(String word) =>
    _units.containsKey(word) || _things.contains(_single(word));

const Set<String> _things = <String>{
  'run', 'rep', 'session', 'split', 'step', 'time', 'lap', 'race', //
  'rest', 'block', 'more', 'less', 'fewer', 'workout', 'hill', 'stride',
  'interval', 'effort', 'recovery', 'point', 'place', 'percent',
};

String _single(String word) =>
    word.length > 3 && word.endsWith('s') && !word.endsWith('ss')
    ? word.substring(0, word.length - 1)
    : word;

const Map<String, String> _units = <String, String>{
  'km': 'km', 'kms': 'km', 'k': 'km', 'kilometre': 'km', //
  'kilometres': 'km', 'kilometer': 'km', 'kilometers': 'km',
  'mi': 'mi', 'mile': 'mi', 'miles': 'mi',
  'm': 'm', 'metre': 'm', 'metres': 'm', 'meter': 'm', 'meters': 'm',
  'hour': 'h', 'hours': 'h', 'h': 'h', 'hr': 'h', 'hrs': 'h',
  'minute': 'min', 'minutes': 'min', 'min': 'min', 'mins': 'min',
  'second': 's', 'seconds': 's', 'sec': 's', 'secs': 's', 's': 's',
  'day': 'day', 'days': 'day', 'week': 'week', 'weeks': 'week',
  'month': 'month', 'months': 'month', 'year': 'year', 'years': 'year',
};

const Set<String> _months = <String>{
  'january', 'february', 'march', 'april', 'may', 'june', 'july', //
  'august', 'september', 'october', 'november', 'december',
  'jan', 'feb', 'mar', 'apr', 'jun', 'jul', 'aug', 'sep', 'sept', 'oct',
  'nov', 'dec',
};

String _month(String word) => 'date ${word.substring(0, 3)}';

/// What a number can come after and be the name of: "week 4", "rep 3".
const Set<String> _labels = <String>{
  'week', 'rep', 'number', 'numbers', 'split', 'run', 'step', 'lap', //
  'kilometre', 'kilometer', 'km', 'mile', 'day', 'interval', 'stage',
};

/// Words that say nothing of what the number before them is of.
const Set<String> _plainWords = <String>{
  'is', 'was', 'were', 'are', 'be', 'been', 'and', 'but', 'or', 'nor', //
  'so', 'then', 'than', 'in', 'on', 'at', 'to', 'of', 'for', 'from',
  'with', 'by', 'as', 'that', 'this', 'these', 'those', 'it', 'you',
  'your', 'they', 'their', 'the', 'a', 'an', 'if', 'when', 'while',
  'because', 'not', 'still', 'all', 'set', 'which', 'has', 'had', 'have',
  'will', 'can', 'more', 'less', 'after', 'before', 'over', 'under', 'up',
  'against', 'between', 'just', 'only', 'today', 'yesterday', 'tomorrow',
  'too', 'either', 'each', 'per', 'every', 'now', 'out', 'last', 'next',
};

class _Reader {
  const _Reader(this.tokens, {required this.ours, required this.listedPace});

  final List<_Token> tokens;

  /// Text the app wrote, which is read for what it gives and not for what it
  /// might be hiding.
  final bool ours;
  final String? listedPace;

  static const String _unsure = Figure.unsure;

  _Token? _at(int i) => i >= 0 && i < tokens.length ? tokens[i] : null;
  String _text(int i) => _at(i)?.text ?? '';
  bool _glued(int a, int b) =>
      _at(a) != null && _at(b) != null && _at(a)!.end == _at(b)!.start;

  bool _isClock(int i) => _text(i).contains(':');
  bool _isPart(int i) => _parts.contains(_text(i));

  /// The race named at [i], or null: "marathon", or "half marathon" at its
  /// second word.
  String? raceAt(int i) {
    if (_single(_text(i)) != 'marathon') return null;
    return isHalfOfRace(i - 1) || _text(i - 1) == '-' && isHalfOfRace(i - 2)
        ? 'half marathon'
        : 'marathon';
  }

  bool isHalfOfRace(int i) =>
      _text(i) == 'half' &&
      (_single(_text(i + 1)) == 'marathon' ||
          _text(i + 1) == '-' && _single(_text(i + 2)) == 'marathon');

  /// "A mile", "an hour", "another kilometre", "a full minute": one of it. Null
  /// where [i] begins no such thing.
  ///
  /// "A build week" is a kind of week and not an amount, so between "a" and a
  /// day or a week only a few words are looked past.
  Figure? oneOf(int i) {
    if (!const <String>{'a', 'an', 'another'}.contains(_text(i))) return null;
    // "5:31 a kilometre" and "34 km a week": read with the number.
    final before = _at(i - 1);
    if (before != null &&
        (before.isNumber ||
            _units.containsKey(before.text) &&
                (_at(i - 2)?.isNumber ?? false)) &&
        _unitWord(i + 1) != null) {
      return null;
    }
    // "A second half" is read as a place in a row.
    if (_at(i + 1)?.isNumber ?? true) return null;
    var at = i + 1;
    var unit = _unitWord(at);
    if (unit == null && (_at(at)?.isWord ?? false)) {
      at++;
      if (_text(at) == '-') at++;
      unit = _unitWord(at);
      if (unit != null &&
          const <String>{'day', 'week', 'month', 'year'}.contains(unit) &&
          !const <String>{
            'full', 'whole', 'solid', 'good', 'clear', 'spare', 'extra', //
            'further', 'additional', 'entire',
          }.contains(_text(i + 1))) {
        return null;
      }
    }
    if (unit == null) return null;
    // "Another kilometre" is one more than something.
    final isMore = !ours && _text(i) == 'another';
    return Figure('1', isMore ? _unsure : _inContext(i, at, unit));
  }

  /// The unit the word at [i] is, also as "hour's".
  String? _unitWord(int i) {
    final word = _text(i);
    return _units[word.endsWith("'s")
        ? word.substring(0, word.length - 2)
        : word];
  }

  /// [unit], unless what stands round the amount from [from] to [to] makes it
  /// another kind of amount.
  String _inContext(int from, int to, String unit) {
    if (unit == _unsure) return unit;
    final before = _text(from - 1);
    if (_often.contains(before)) return _unsure;
    if (!ours &&
        (_differs.contains(before) ||
            const <String>{'per', 'each', 'every'}.contains(before))) {
      return _unsure;
    }

    // "8 km/hr", "8 km-per-hour", "44:08 per lap", "8 km daily". One in a unit
    // that is known was read with the amount, so any left here is not.
    var next = to + 1;
    if (_text(next) == '-' && _glued(to, next)) {
      if (!ours && !_compares.contains(_text(next + 1))) return _unsure;
      next++;
    }
    if (_often.contains(_text(next)) ||
        const <String>{
          '/', 'per', 'a', 'an', 'each', 'every', //
        }.contains(_text(next))) {
      return _unsure;
    }

    // "1 km more", "44:08 or more", "8 km still short".
    var word = next;
    while (const <String>{
      'much', 'even', 'still', 'well', 'far', 'just', 'or', 'so', 'way', //
    }.contains(_text(word))) {
      word++;
    }
    if (_compares.contains(_text(word))) return '$unit ${_text(word)}';

    // "8 km of running every day", in the few words after it.
    if (!ours) {
      for (var i = next; i < next + 5; i++) {
        final at = _at(i);
        if (at == null || at.isNumber || !at.isWord && at.text != '/') break;
        if (_often.contains(at.text) ||
            const <String>{'/', 'per', 'each', 'every'}.contains(at.text)) {
          return _unsure;
        }
      }
    }
    return unit;
  }

  /// Bounded: a range takes its unit from the number it runs to, and that
  /// number is never asked to look further than one more.
  String unitOf(int i, {int depth = 0}) {
    if (_isPart(i)) return _partOf(i);

    // Something stuck to the front: "v2", "-5", "£5", "#3", and ".8", which
    // is not 8.
    final before = _at(i - 1);
    if (before != null && _glued(i - 1, i)) {
      final opens =
          const <String>{'(', '"', "'", '[', '…'}.contains(before.text) ||
          before.text == '/' && (_at(i - 2)?.isNumber ?? false);
      final ranged =
          before.text == '-' && _at(i - 2) != null && _glued(i - 2, i - 1);
      if (!opens && !ranged) return _unsure;
    }

    final own = _ownUnit(i);
    if (own != null) return _inContext(i, own.$2, own.$1);

    final paired = _pair(i);
    if (paired != null) {
      // The stroke in "4/10" is the pair's own, and not "for each".
      final isStroke = _text(i + 1) == '/' && (_at(i + 2)?.isNumber ?? false);
      return _inContext(i, isStroke ? i + 2 : i, paired);
    }

    final label = _label(i);
    if (label != null) return _inContext(i, i, label);

    if (depth < 12) {
      final onward = _rangeEnd(i);
      if (onward != null) return unitOf(onward, depth: depth + 1);
    }

    if (_isClock(i)) {
      return _isGluedToOdd(i)
          ? _unsure
          : _inContext(i, i, listedPace ?? 'time');
    }
    final next = _at(i + 1);
    if (next == null || !next.isWord || _plainWords.contains(next.text)) {
      return _unsure;
    }
    // "2 runs", "5 reps". Only ever equal to the same word sent.
    return _inContext(i, i + 1, 'of ${_single(next.text)}');
  }

  /// "Second half" is the half that is second, and "half marathon" the
  /// marathon that is half.
  String _partOf(int i) {
    final before = _text(i - 1);
    if (_text(i) == 'half' && (before == 'first' || before == 'second')) {
      return 'the $before';
    }
    final next = _at(i + 1);
    if (next == null || !(next.isWord || next.isNumber)) return _unsure;
    if (_plainWords.contains(next.text)) return _unsure;
    return 'before ${_single(next.text)}';
  }

  /// A mark straight after the number that could change what it is: `5'31"`,
  /// `10+`, `5°`.
  bool _isGluedToOdd(int i) {
    final next = _at(i + 1);
    if (next == null || !_glued(i, i + 1) || next.isWord) return false;
    return !const <String>{
      '.', ',', ';', ':', '!', '?', ')', ']', '"', '-', '/', '%', '…', //
    }.contains(next.text);
  }

  /// The unit written with the number, and where it ends.
  (String, int)? _ownUnit(int i) {
    if (_isGluedToOdd(i)) return (_unsure, i);
    var j = i + 1;
    // "The 10-minute mark".
    if (_text(j) == '-' && _glued(i, j) && _glued(j, j + 1)) {
      if (_at(j + 1)!.isWord) j++;
    }
    final next = _at(j);
    if (next == null) return null;
    final word = next.text;
    final glued = _glued(i, j);

    if (word == '%' || word == 'percent') return ('%', j);
    if (word == 'per' && _text(j + 1) == 'cent') return ('%', j + 1);
    if (word == 'x') return ('x', j);

    // "21 December", "21st December", "the 21st of December", "December 21".
    var day = j;
    final ordinal =
        glued && const <String>{'st', 'nd', 'rd', 'th'}.contains(word);
    if (ordinal) day++;
    if (_text(day) == 'of' && _months.contains(_text(day + 1))) day++;
    if (_months.contains(_text(day)) && !_isClock(i)) {
      return (_month(_text(day)), day);
    }
    if (_months.contains(_text(i - 1)) && !_isClock(i)) {
      final isYear = _text(i).length == 4;
      if (isYear || ordinal || !_units.containsKey(word)) {
        return (isYear ? 'year' : _month(_text(i - 1)), ordinal ? j : i);
      }
    }
    if (ordinal) return (_unsure, j);

    // "5:31 /km", "5:31 per kilometre", "5:31 a kilometre".
    final straight = _per(j);
    if (straight != null) return (straight, j + 1);

    final unit = _units[word];
    if (unit == null) {
      // "13kg", "6am", "1h05".
      return glued && next.isWord ? (_unsure, j) : null;
    }
    // "1h05".
    if (_at(j + 1)?.isNumber ?? false) {
      if (_glued(j, j + 1)) return (_unsure, j);
    }
    // "Minutes per kilometre", "km/h", "km a week".
    final each = _per(j + 1);
    if (_isClock(i) && unit != 'min' && unit != 'h') return (_unsure, j);
    if (each != null) {
      return (_isClock(i) ? each : '$unit$each', j + 2);
    }
    return (_isClock(i) ? 'time' : unit, j);
  }

  /// "/km" for "/km", "per km", "a kilometre", "each mile" at [j].
  String? _per(int j) {
    const by = <String>{'/', 'per', 'a', 'an', 'each', 'every'};
    if (!by.contains(_text(j))) return null;
    final unit = _units[_text(j + 1)];
    return unit == null ? null : '/$unit';
  }

  /// "4 out of 10", "4/10", "rep 3 of 4". Each half carries the other, so
  /// neither passes without it.
  String? _pair(int i) {
    int? skipOf(int j) {
      if (_text(j) == '/') return j + 1;
      if (_text(j) == 'out' && _text(j + 1) == 'of') return j + 2;
      return _text(j) == 'of' ? j + 1 : null;
    }

    final to = skipOf(i + 1);
    if (to != null && (_at(to)?.isNumber ?? false)) {
      return _label(i) ?? 'of ${_text(to)}';
    }
    final from = _text(i - 1) == '/'
        ? i - 2
        : _text(i - 1) == 'of'
        ? (_text(i - 2) == 'out' ? i - 3 : i - 2)
        : null;
    if (from != null && (_at(from)?.isNumber ?? false)) {
      return 'after ${_label(from) ?? _text(from)}';
    }
    return null;
  }

  /// "Week 4". Not "this week 4 runs", where the week is a different one.
  String? _label(int i) {
    final word = _text(i - 1);
    if (!_labels.contains(word) || _isClock(i)) return null;
    final before = _text(i - 2);
    if (const <String>{
      'this', 'that', 'the', 'a', 'last', 'next', 'your', 'each', //
      'every', 'per', 'one', 'first',
    }.contains(before)) {
      return _unsure;
    }
    final next = _at(i + 1);
    if (next != null && next.isWord && _counted(next.text)) return _unsure;
    return 'name ${_units[word] ?? _single(word)}';
  }

  /// The number this one runs on to: "5:25 to 5:55 /km", "14 to 20 December".
  /// Not across a comma, which joins a time to a pace as readily as two paces.
  int? _rangeEnd(int i) {
    const joins = <String>{'to', 'and', 'or', '-'};
    if (!joins.contains(_text(i + 1))) return null;
    final end = _at(i + 2);
    if (end == null || !end.isNumber || _isPart(i + 2)) return null;
    return _isClock(i) == _isClock(i + 2) ? i + 2 : null;
  }
}
