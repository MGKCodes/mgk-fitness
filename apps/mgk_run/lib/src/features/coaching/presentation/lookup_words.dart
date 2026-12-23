import '../domain/coach_lookup.dart';
import '../domain/stored_plan.dart' show daysBetweenDates;
import '../domain/training_prose.dart' show dateWords, listed, spanWords;

// What the coach looked up, in the runner's words. Made from the arguments the
// app checked, so nothing a model wrote is on this line.
//
// Each has to be true whatever was found. "Your running on Monday" is right for
// no run, one or two, and "looking up" for a week the plan does not have.

/// "Looking up your running on Monday 21 December", or null for nothing.
String? lookingUpLine(List<CoachLookup> lookups, {required DateTime today}) =>
    lookups.isEmpty ? null : 'Looking up ${listed(_phrases(lookups, today))}';

/// "Looked at: your running on Monday 21 December, your running from 14 to 20
/// December", or null for nothing. [today] is the day it was said, which only
/// decides whether a date needs its year.
String? lookedAtLine(List<CoachLookup> lookups, {required DateTime today}) =>
    lookups.isEmpty
    ? null
    : 'Looked at: ${_phrases(lookups, today).join(', ')}';

List<String> _phrases(List<CoachLookup> lookups, DateTime today) => <String>{
  for (final lookup in lookups)
    switch (lookup) {
      DayLookup(:final date) => 'your running on ${dateWords(date, today)}',
      RunsBetween(:final from, :final to)
          when daysBetweenDates(from, to) == 0 =>
        'your running on ${dateWords(from, today)}',
      RunsBetween(:final from, :final to) =>
        'your running from ${spanWords(from, to, today)}',
      WeekLookup(:final week) => 'week $week of your plan',
      RecordsLookup() => 'your best times',
    },
}.toList();
