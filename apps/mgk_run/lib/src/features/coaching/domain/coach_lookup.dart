import 'stored_plan.dart' show addDays, daysBetweenDates;

// **What the coach may ask this phone for, and every bound on asking.**
//
// The runs are on the phone, so when the brief does not hold the answer the
// server may reply with a request for data instead of a reply. The wire is the
// "Lookups" section of `supabase/functions/coach/README.md`, and the bounds
// here are the ones in its `lookups.ts`.
//
// The server checks what the model asked before passing it on. It is checked
// again here, because what is answered leaves the phone: the model proposes,
// and the app decides (CLAUDE.md rule 2).

/// Lookup rounds in one turn. `MAX_LOOKUP_ROUNDS` on the server.
const int maxLookupRounds = 2;

/// Lookups in one round. `MAX_LOOKUPS_PER_ROUND` on the server.
const int maxLookupsPerRound = 3;

/// Days in one [RunsBetween], both ends counted. `MAX_RANGE_DAYS`.
const int maxLookupRangeDays = 93;

/// The highest week that may be asked for. `MAX_PLAN_WEEK`.
const int maxLookupWeek = 105;

/// The longest answer the app writes. The server clips one at 4,000
/// (`MAX_LOOKUP_ANSWER_CHARS`) without knowing what it cuts, so it is made to
/// fit here, at the end of a sentence.
const int maxLookupAnswerChars = 3900;

/// No run is older. `EARLIEST_LOOKUP_DATE`.
final DateTime _earliest = DateTime(2000);

/// One question the coach may ask of the training on this phone.
///
/// Sealed, so a fifth cannot be added without an answer and words for it.
sealed class CoachLookup {
  const CoachLookup();

  /// Every lookup this build can answer, as `can_look_up` sends it.
  static const List<String> names = <String>[
    DayLookup.wire,
    RunsBetween.wire,
    WeekLookup.wire,
    RecordsLookup.wire,
  ];

  String get name;

  /// Exactly the arguments the server handed out. It refuses an answer whose
  /// arguments are not the ones it asked with.
  Map<String, Object> get arguments;

  /// As the server writes it, in `look_up` and in the final `looked_up`.
  Map<String, Object> toJson() => <String, Object>{
    'name': name,
    'arguments': arguments,
  };

  /// Reads one lookup the server asked for, or null when it is not one this
  /// app answers: a name it does not know, arguments missing or added, a date
  /// that is not a date, a range or a week past the bound.
  ///
  /// **A day after the phone's own today is answered.** The server has checked
  /// it against the time it knows, so it is this phone's clock that is behind,
  /// and refusing would spend two of the runner's calls on an error.
  static CoachLookup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final args = raw['arguments'];
    if (args is! Map) return null;
    bool only(List<String> keys) =>
        args.length == keys.length && keys.every(args.containsKey);

    switch (raw['name']) {
      case DayLookup.wire when only(const <String>['date']):
        final date = _realDate(args['date']);
        return date == null ? null : DayLookup(date);
      case RunsBetween.wire when only(const <String>['from', 'to']):
        final from = _realDate(args['from']);
        final to = _realDate(args['to']);
        if (from == null || to == null) return null;
        final days = daysBetweenDates(from, to) + 1;
        if (days < 1 || days > maxLookupRangeDays) return null;
        return RunsBetween(from, to);
      case WeekLookup.wire when only(const <String>['week']):
        final week = args['week'];
        if (week is! int || week < 1 || week > maxLookupWeek) return null;
        return WeekLookup(week);
      case RecordsLookup.wire when args.isEmpty:
        return const RecordsLookup();
      default:
        return null;
    }
  }

  @override
  bool operator ==(Object other) => other is CoachLookup && other._key == _key;

  @override
  int get hashCode => _key.hashCode;

  String get _key => '$name ${arguments.values.join(' ')}';

  /// Its name and nothing else: the arguments are days somebody ran on.
  @override
  String toString() => 'CoachLookup($name)';
}

/// What the phone found for a lookup.
class LookupAnswer {
  const LookupAnswer(this.text, {this.looked = true});

  /// What is sent to the coach.
  final String text;

  /// False when there was nothing to look at: the read failed, or the plan has
  /// no such week. The coach is told so in [text], and the runner is not told
  /// that it was looked at.
  final bool looked;
}

/// All the running on one day, and what was set for it.
class DayLookup extends CoachLookup {
  const DayLookup(this.date);

  static const String wire = 'get_run';

  final DateTime date;

  @override
  String get name => wire;

  @override
  Map<String, Object> get arguments => <String, Object>{'date': isoDate(date)};
}

/// The runs between two days, both included.
class RunsBetween extends CoachLookup {
  const RunsBetween(this.from, this.to);

  static const String wire = 'list_runs';

  final DateTime from;
  final DateTime to;

  @override
  String get name => wire;

  @override
  Map<String, Object> get arguments => <String, Object>{
    'from': isoDate(from),
    'to': isoDate(to),
  };
}

/// One week of the current plan, counted from 1, and what was run against it.
class WeekLookup extends CoachLookup {
  const WeekLookup(this.week);

  static const String wire = 'get_week';

  final int week;

  @override
  String get name => wire;

  @override
  Map<String, Object> get arguments => <String, Object>{'week': week};
}

/// Their best efforts.
class RecordsLookup extends CoachLookup {
  const RecordsLookup();

  static const String wire = 'get_records';

  @override
  String get name => wire;

  @override
  Map<String, Object> get arguments => const <String, Object>{};
}

/// The round the server asked for, or null when the app will not answer it.
///
/// **All or nothing**, as the server has it: half a comparison is an answer the
/// coach does not know is half. [answered] is what this turn has had already,
/// a list to a round.
List<CoachLookup>? lookupRoundFrom(
  Object? raw, {
  required List<List<CoachLookup>> answered,
}) {
  if (raw is! List || raw.isEmpty) return null;
  if (raw.length > maxLookupsPerRound || answered.length >= maxLookupRounds) {
    return null;
  }
  final seen = <CoachLookup>{for (final round in answered) ...round};
  final round = <CoachLookup>[];
  for (final entry in raw) {
    final lookup = CoachLookup.fromJson(entry);
    if (lookup == null || !seen.add(lookup)) return null;
    round.add(lookup);
  }
  return round;
}

/// `YYYY-MM-DD`, whatever the hour.
String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// A real date, or null. `DateTime` rolls 31 February into March, so what comes
/// out has to read as what went in.
DateTime? _realDate(Object? raw) {
  if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
    return null;
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null || isoDate(parsed) != raw) return null;
  final date = addDays(parsed, 0);
  return date.isBefore(_earliest) ? null : date;
}
