import 'package:mgk_units/mgk_units.dart';

/// Figures as a screen reader should say them: whole words with their unit,
/// where the screen shows `5:20 /km`.

/// "42 minutes 49 seconds", "2 hours 30 seconds". A part that is nought is
/// left out.
String sayDuration(Duration time) {
  final int total = time.inSeconds.abs();
  final List<String> parts = <String>[
    for (final (int, String) part in <(int, String)>[
      (total ~/ 3600, 'hour'),
      (total % 3600 ~/ 60, 'minute'),
      (total % 60, 'second'),
    ])
      if (part.$1 > 0) '${part.$1} ${part.$2}${part.$1 == 1 ? '' : 's'}',
  ];
  return parts.isEmpty ? '0 seconds' : parts.join(' ');
}

/// "5 minutes 20 seconds a kilometre".
String sayPace(Pace pace, UnitSystem unit) {
  final int seconds = pace.secondsPerDisplayUnit(unit).round();
  return '${sayDuration(Duration(seconds: seconds))} a '
      '${unit.isMetric ? 'kilometre' : 'mile'}';
}

/// "8.02 kilometres", with the decimals the screen shows.
String sayDistance(double meters, UnitSystem unit, {int fractionDigits = 2}) =>
    '${Distance.meters(meters).inDisplayUnit(unit).toStringAsFixed(fractionDigits)} '
    '${unit.isMetric ? 'kilometres' : 'miles'}';

/// "167 metres", "548 feet".
String sayElevation(double metres, UnitSystem unit) =>
    '${Elevation.metres(metres).inDisplayUnit(unit).round()} '
    '${unit.isMetric ? 'metres' : 'feet'}';

String sayHeartRate(int bpm) => '$bpm beats per minute';
