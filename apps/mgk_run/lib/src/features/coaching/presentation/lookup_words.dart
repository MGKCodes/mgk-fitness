import '../domain/coach_lookup.dart';
import '../domain/stored_plan.dart' show daysBetweenDates;
import '../domain/training_prose.dart' show dateWords, listed, spanWords;

// What the coach looked up, in the runner's words. Made from the arguments the
// app checked, so nothing a model wrote is on this line.

/// "Looking at your run on Monday 21 December", or null for nothing.
String? lookingUpLine(List<CoachLookup> lookups, {required DateTime today}) =>
    lookups.isEmpty ? null : 'Looking at ${listed(_phrases(lookups, today))}';

/// "Looked at: your run on Monday 21 December, your runs from 14 to 20
/// December", or null for nothing. [today] is the day it was said, which only
/// decides whether a date needs its year.
String? lookedAtLine(List<CoachLookup> lookups, {required DateTime today}) =>
    lookups.isEmpty
    ? null
    : 'Looked at: ${_phrases(lookups, today).join(', ')}';

List<String> _phrases(List<CoachLookup> lookups, DateTime today) => <String>[
  for (final lookup in lookups)
    switch (lookup) {
      DayLookup(:final date) => 'your run on ${dateWords(date, today)}',
      RunsBetween(:final from, :final to)
          when daysBetweenDates(from, to) == 0 =>
        'your runs on ${dateWords(from, today)}',
      RunsBetween(:final from, :final to) =>
        'your runs from ${spanWords(from, to, today)}',
      WeekLookup(:final week) => 'week $week of your plan',
      RecordsLookup() => 'your best times',
    },
];
