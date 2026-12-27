import '../domain/progress_photo.dart';

const List<String> _months = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// `4 January`, for a heading and for a screen reader.
String longDay(DateTime day) => '${day.day} ${_months[day.month - 1]}';

/// `4 Jan`, under a photo in the grid.
String shortDay(DateTime day) =>
    '${day.day} ${_months[day.month - 1].substring(0, 3)}';

/// How much there is of a pose: `12 photos over 14 weeks`.
///
/// Both numbers, because they differ the moment a week is missed and the gap
/// is the interesting part.
String extentOf(PoseSeries series) {
  if (series.photos.isEmpty) return 'Not started';
  final n = series.photos.length;
  final photos = '$n photo${n == 1 ? '' : 's'}';
  final weeks = series.spanWeeks;
  return weeks <= 1 ? photos : '$photos over $weeks weeks';
}
