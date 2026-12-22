import 'dart:convert';

import 'package:mgk_units/mgk_units.dart';

import '../domain/pace_model.dart';
import '../domain/training_plan.dart';
import 'plan_mappers.dart';

/// A session's steps as they are stored: a JSON list in the session row's
/// `structure_json`, the same shape on the phone and in the backup.
///
/// One column rather than a table of steps, because the steps are only ever
/// read and written whole, with their session. A repeat is one entry holding
/// its two halves:
///
/// ```json
/// [
///   {"role": "warm_up", "effort": "easy", "distance_m": 2000.0,
///    "pace_fast_s_per_km": 360.2, "pace_slow_s_per_km": 389.3},
///   {"count": 4, "work": {...},
///    "recovery": {"role": "recovery", "effort": "recovery",
///                 "duration_s": 90.0, "estimated_m": 240.5,
///                 "pace_fast_s_per_km": 391.9, "pace_slow_s_per_km": 439.4}}
/// ]
/// ```
///
/// Never sent to the model and never read from it. The mapping for that is
/// `plan_mappers.dart`, and it has no steps in it.

/// [steps] as JSON, or null when there are none.
List<Map<String, dynamic>>? stepsToJson(List<SessionStep> steps) =>
    steps.isEmpty
    ? null
    : <Map<String, dynamic>>[
        for (final s in steps)
          switch (s) {
            SingleStep() => _singleToJson(s),
            RepeatStep() => <String, dynamic>{
              'count': s.count,
              'work': _singleToJson(s.work),
              'recovery': _singleToJson(s.recovery),
            },
          },
      ];

/// [steps] as the text of the local column, or null when there are none.
String? encodeSteps(List<SessionStep> steps) {
  final json = stepsToJson(steps);
  return json == null ? null : jsonEncode(json);
}

/// The steps in [text]: none for a null column, and **null when there is
/// something there that cannot be read**, which the caller derives again.
///
/// It checks the shape only. Whether the steps make sense for their session is
/// `stepFaults`.
List<SessionStep>? decodeSteps(String? text) {
  if (text == null) return const <SessionStep>[];
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (json is! List) return null;
  final steps = <SessionStep>[];
  for (final entry in json) {
    final step = _stepFrom(entry);
    if (step == null) return null;
    steps.add(step);
  }
  return steps;
}

Map<String, dynamic> _singleToJson(SingleStep s) => <String, dynamic>{
  'role': _roleToWire(s.role),
  'effort': sessionKindToWire(s.effort),
  if (s.distanceMeters != null) 'distance_m': s.distanceMeters,
  if (s.duration != null)
    'duration_s': s.duration!.inMicroseconds / Duration.microsecondsPerSecond,
  if (s.estimatedMeters != null) 'estimated_m': s.estimatedMeters,
  if (s.pace != null) ...<String, dynamic>{
    'pace_fast_s_per_km': s.pace!.fast.secondsPerKilometer,
    'pace_slow_s_per_km': s.pace!.slow.secondsPerKilometer,
  },
};

SessionStep? _stepFrom(Object? json) {
  if (json is! Map) return null;
  if (!json.containsKey('count')) return _singleFrom(json);
  final count = json['count'];
  final work = _singleFrom(json['work']);
  final recovery = _singleFrom(json['recovery']);
  if (count is! int || work == null || recovery == null) return null;
  return RepeatStep(count: count, work: work, recovery: recovery);
}

SingleStep? _singleFrom(Object? json) {
  if (json is! Map) return null;
  final role = _roleFromWire(json['role']);
  final effort = sessionKindFromWire(json['effort']);
  if (role == null || effort == null) return null;

  final fast = json['pace_fast_s_per_km'];
  final slow = json['pace_slow_s_per_km'];
  final PaceBand? pace;
  if (fast == null && slow == null) {
    pace = null;
  } else if (fast is num && slow is num) {
    pace = PaceBand(
      fast: Pace.secondsPerKilometer(fast.toDouble()),
      slow: Pace.secondsPerKilometer(slow.toDouble()),
    );
  } else {
    return null;
  }

  final meters = json['distance_m'];
  final seconds = json['duration_s'];
  final estimated = json['estimated_m'];
  if (meters is num && seconds == null) {
    return SingleStep.distance(
      role: role,
      meters: meters.toDouble(),
      effort: effort,
      pace: pace,
    );
  }
  if (meters == null &&
      seconds is num &&
      (seconds * Duration.microsecondsPerSecond).isFinite &&
      estimated is num) {
    return SingleStep.time(
      role: role,
      duration: Duration(
        microseconds: (seconds * Duration.microsecondsPerSecond).round(),
      ),
      estimatedMeters: estimated.toDouble(),
      effort: effort,
      pace: pace,
    );
  }
  return null;
}

String _roleToWire(StepRole role) => switch (role) {
  StepRole.warmUp => 'warm_up',
  StepRole.coolDown => 'cool_down',
  _ => role.name,
};

StepRole? _roleFromWire(Object? v) => switch (v) {
  'warm_up' => StepRole.warmUp,
  'work' => StepRole.work,
  'recovery' => StepRole.recovery,
  'cool_down' => StepRole.coolDown,
  'steady' => StepRole.steady,
  _ => null,
};
