import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/session_steps.dart' show RunStep;
import '../../coaching/domain/training_plan.dart';

/// **Every line Run can say out loud, and nothing else.**
///
/// Short enough to take in while running. Numbers are written as words: a voice
/// given `5:04` may read it as a time of day. A pace is rounded by
/// [Pace.format], so what is heard is what the screen shows.
///
/// Never the heart rate, and never anything about health.
abstract final class CueWords {
  static const String on = 'Spoken cues on.';
  static const String paused = 'Paused.';
  static const String resumed = 'Resumed.';
  static const String done = 'Session done.';
  static const String easeOff = 'Ease off.';
  static const String pickUp = 'Pick it up.';
  static const String tenSeconds = 'Ten seconds.';

  /// `One hundred metres left.` Yards for a runner in miles, which is what the
  /// same stretch is called there: see [nearlyThereMeters].
  static String nearlyThere(UnitSystem unit) =>
      'One hundred ${unit.isMetric ? 'metres' : 'yards'} left.';

  /// How far out [nearlyThere] is said.
  static double nearlyThereMeters(UnitSystem unit) =>
      unit.isMetric ? 100 : 91.44;

  /// `Rep three of four. One kilometre. Hold five oh four to five fourteen.`
  static String step(RunStep now, UnitSystem unit, {required bool capped}) {
    final SingleStep step = now.step;
    return <String?>[
      '${name(now)}.',
      _length(step, unit),
      switch (step.role) {
        StepRole.recovery => 'Very easy.',
        _ when step.pace != null => _ask(step.pace!, unit, capped: capped),
        StepRole.warmUp || StepRole.coolDown => 'Easy.',
        StepRole.work || StepRole.steady => null,
      },
    ].nonNulls.join(' ');
  }

  /// `Back to rep three of four.`
  static String backTo(RunStep now) {
    final String to = switch (now.step.role) {
      StepRole.warmUp => 'the warm up',
      StepRole.coolDown => 'the cool down',
      StepRole.recovery => 'the jog',
      StepRole.work when now.rep != null => name(now).toLowerCase(),
      StepRole.work || StepRole.steady => 'the main block',
    };
    return 'Back to $to.';
  }

  static String name(RunStep now) => switch (now.step.role) {
    StepRole.warmUp => 'Warm up',
    StepRole.coolDown => 'Cool down',
    StepRole.recovery => 'Jog',
    StepRole.work when now.rep != null =>
      'Rep ${number(now.rep!)} of ${number(now.of!)}',
    StepRole.work || StepRole.steady => 'Main block',
  };

  /// A session that is one run: `Easy run. Five kilometres. No faster than five
  /// fifty.` [meters] is null where the plan gave no distance.
  static String session(
    String name,
    UnitSystem unit, {
    double? meters,
    PaceBand? band,
    required bool capped,
  }) => <String>[
    '$name.',
    if (meters != null) '${_opening(distance(meters, unit))}.',
    if (band != null) _ask(band, unit, capped: capped),
  ].join(' ');

  /// `Three kilometres. Five twenty a kilometre.` [taking] is the last one.
  static String split(int whole, Duration taking, UnitSystem unit) {
    final String each = unit.isMetric ? 'kilometre' : 'mile';
    final int seconds = (taking.inMilliseconds / 1000).round();
    return '${_opening(number(whole))} $each${whole == 1 ? '' : 's'}. '
        '${_opening(clock(seconds))} a $each.';
  }

  /// `On for twenty four minutes ten.`, or `On for one hour forty six.`
  static String projected(Duration finish) {
    final int seconds = (finish.inMilliseconds / 1000).round();
    final int hours = seconds ~/ 3600;
    if (hours == 0) {
      final int over = seconds % 60;
      return 'On for ${count(seconds ~/ 60, 'minute')}'
          '${over == 0 ? '' : ' ${afterMinutes(over)}'}.';
    }
    final int minutes = (seconds / 60).round();
    final int over = minutes % 60;
    return 'On for ${count(minutes ~/ 60, 'hour')}'
        '${over == 0 ? '' : ' ${afterMinutes(over)}'}.';
  }

  /// `one kilometre`, `four hundred metres`, `one point two four miles`.
  static String distance(double meters, UnitSystem unit) {
    if (unit.isMetric && meters < 1000) {
      return count(meters.round(), 'metre');
    }
    final String figure = Distance.meters(
      meters,
    ).inDisplayUnit(unit).toStringAsFixed(2);
    final List<String> parts = figure.split('.');
    final String after = parts[1].replaceFirst(RegExp(r'0+$'), '');
    final String word = unit.isMetric ? 'kilometre' : 'mile';
    if (after.isEmpty) return count(int.parse(parts[0]), word);
    return '${number(int.parse(parts[0]))} point '
        '${after.split('').map((d) => number(int.parse(d))).join(' ')} ${word}s';
  }

  /// 0 to 999 in words, with no hyphens.
  static String number(int n) {
    if (n < 0 || n > 999) return '$n';
    if (n < 20) return _small[n];
    if (n < 100) {
      return n % 10 == 0
          ? _tens[n ~/ 10]
          : '${_tens[n ~/ 10]} ${_small[n % 10]}';
    }
    final String hundreds = '${_small[n ~/ 100]} hundred';
    return n % 100 == 0 ? hundreds : '$hundreds and ${number(n % 100)}';
  }

  static String? _length(SingleStep step, UnitSystem unit) {
    if (step.distanceMeters case final double meters) {
      return '${_opening(distance(meters, unit))}.';
    }
    final int seconds = step.duration!.inSeconds;
    final String time = seconds < 120
        ? count(seconds, 'second')
        : seconds % 60 == 0
        ? count(seconds ~/ 60, 'minute')
        : '${count(seconds ~/ 60, 'minute')} ${number(seconds % 60)}';
    return '${_opening(time)}.';
  }

  static String _ask(PaceBand band, UnitSystem unit, {required bool capped}) {
    final String fast = _pace(band.fast, unit);
    if (capped) return 'No faster than $fast.';
    final String slow = _pace(band.slow, unit);
    return fast == slow ? 'Hold $fast.' : 'Hold $fast to $slow.';
  }

  static String _pace(Pace pace, UnitSystem unit) =>
      clock(pace.secondsPerDisplayUnit(unit).round());

  /// `five twenty`, `five oh four`, `five minutes`.
  ///
  /// Public, with [afterMinutes] and [count], so the list of recorded clips
  /// (`cue_clips.dart`) is written with the same words and cannot drift.
  static String clock(int seconds) {
    final int over = seconds % 60;
    return over == 0
        ? count(seconds ~/ 60, 'minute')
        : '${number(seconds ~/ 60)} ${afterMinutes(over)}';
  }

  static String afterMinutes(int n) => n < 10 ? 'oh ${number(n)}' : number(n);

  static String count(int n, String what) =>
      '${number(n)} $what${n == 1 ? '' : 's'}';

  static String _opening(String words) =>
      '${words[0].toUpperCase()}${words.substring(1)}';

  static const List<String> _small = <String>[
    'zero',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
    'eleven',
    'twelve',
    'thirteen',
    'fourteen',
    'fifteen',
    'sixteen',
    'seventeen',
    'eighteen',
    'nineteen',
  ];

  static const List<String> _tens = <String>[
    '',
    '',
    'twenty',
    'thirty',
    'forty',
    'fifty',
    'sixty',
    'seventy',
    'eighty',
    'ninety',
  ];
}
