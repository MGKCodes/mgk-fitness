import 'package:flutter/widgets.dart';
import 'package:mgk_units/mgk_units.dart';

import '../domain/exercise.dart';
import '../domain/session.dart';

/// How Today says a day, a time, a length and a weight. Shared by the parts
/// of the screen so one fact is written one way.

const List<String> kWeekdays = <String>[
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', //
  'Friday', 'Saturday', 'Sunday',
];

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `Thu 14 Jan`.
String shortDate(DateTime at) =>
    '${kWeekdays[at.weekday - 1].substring(0, 3)} ${dayAndMonth(at)}';

/// `14 Jan`.
String dayAndMonth(DateTime at) => '${at.day} ${_months[at.month - 1]}';

/// `18:30`, or `6:30pm` on a phone set to the twelve-hour clock. [between]
/// goes before the am or pm, for a column too narrow to hold both.
String clockOf(BuildContext context, DateTime at, {String between = ''}) {
  final minutes = at.minute.toString().padLeft(2, '0');
  if (MediaQuery.alwaysUse24HourFormatOf(context)) {
    return '${at.hour.toString().padLeft(2, '0')}:$minutes';
  }
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  return '$hour:$minutes$between${at.hour < 12 ? 'am' : 'pm'}';
}

/// `48m`, or `1h 02m`.
String spanOf(Duration d) {
  final minutes = d.inMinutes < 1 ? 1 : d.inMinutes;
  if (minutes < 60) return '${minutes}m';
  return '${minutes ~/ 60}h ${(minutes % 60).toString().padLeft(2, '0')}m';
}

/// How long a finished session ran.
Duration lengthOf(Session s) =>
    (s.endedAt ?? s.startedAt).difference(s.startedAt).abs();

/// `1 set`, `4 sets`.
String countOf(int n, String one) => '$n ${n == 1 ? one : '${one}s'}';

/// A gap a person would say out loud.
String agoOf(DateTime at, DateTime now) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 7) return '$days days ago';
  if (days < 14) return 'last week';
  return '${days ~/ 7} weeks ago';
}

/// `62.5`, as [Mass.label] writes it with the unit left off.
String weightOf(double shown) => shown == shown.roundToDouble()
    ? shown.round().toString()
    : shown.toStringAsFixed(1);

/// `Chest, barbell`: what a lift works and how it is loaded. Null is one the
/// lifter typed in, which the catalogue says nothing about.
String aboutLift(Exercise? known) => known == null
    ? 'Your own lift'
    : known.muscleGroup == known.equipment
    ? known.muscleGroup
    : '${known.muscleGroup}, ${known.equipment.toLowerCase()}';
