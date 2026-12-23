/// Runs that have ended, one for each state the finished screens have. Shared
/// by the plates (`finished_f.dart`) and by the tests of the same screens, so
/// what is measured is what is looked at.
library;

import 'package:mgk_run/src/features/coaching/domain/plan_history.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/data/run_recovery.dart';
import 'package:mgk_run/src/features/recording/domain/best_effort.dart';
import 'package:mgk_run/src/features/recording/domain/route_metrics.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

import 'fixture.dart' show plateRoute;

/// A route with its fixes [apart] seconds from one another. Further than a real
/// recorder leaves them and the line is broken, as it is where one stopped.
List<RunPoint> _trace(int seed, int samples, double apart) {
  final List<RunPoint> shape = plateRoute(seed, samples: samples);
  return <RunPoint>[
    for (var i = 0; i < shape.length; i++)
      RunPoint(
        latitude: shape[i].latitude,
        longitude: shape[i].longitude,
        accuracyMeters: 6,
        timestamp: _sunday.add(Duration(seconds: (i * apart).round())),
      ),
  ];
}

/// [run] with a trace that is as long as the run and was run at the pace of its
/// splits, a fix about every 20 m. The other runs here have a route to draw and
/// not to measure.
RunSummary asRecorded(RunSummary run, int seed) {
  final List<RunPoint> shape = plateRoute(
    seed,
    samples: run.distanceMeters ~/ 20,
  );
  double hop(int i) => haversineMeters(
    shape[i - 1].latitude,
    shape[i - 1].longitude,
    shape[i].latitude,
    shape[i].longitude,
  );
  double drawn = 0;
  for (var i = 1; i < shape.length; i++) {
    drawn += hop(i);
  }
  final double scale = run.distanceMeters / drawn;

  double secondsAt(double metres) {
    double seconds = 0;
    double left = metres;
    for (final RunSplit split in run.splits) {
      if (left <= split.distanceMeters) {
        return seconds + split.duration.inSeconds * left / split.distanceMeters;
      }
      seconds += split.duration.inSeconds;
      left -= split.distanceMeters;
    }
    // Past the last of them, at an even 5:20.
    return seconds + left * 0.32;
  }

  final RunPoint first = shape.first;
  double metres = 0;
  return RunSummary(
    id: run.id,
    startedAt: run.startedAt,
    duration: run.duration,
    distanceMeters: run.distanceMeters,
    avgPaceSecondsPerKm: run.avgPaceSecondsPerKm,
    elevationGainMeters: run.elevationGainMeters,
    elevationMaxMeters: run.elevationMaxMeters,
    steps: run.steps,
    type: run.type,
    heart: run.heart,
    race: run.race,
    bestEfforts: run.bestEfforts,
    splits: run.splits,
    points: <RunPoint>[
      for (var i = 0; i < shape.length; i++)
        RunPoint(
          latitude:
              first.latitude + (shape[i].latitude - first.latitude) * scale,
          longitude:
              first.longitude + (shape[i].longitude - first.longitude) * scale,
          accuracyMeters: 6,
          timestamp: run.startedAt.add(
            Duration(
              milliseconds:
                  (secondsAt(metres += i == 0 ? 0 : hop(i) * scale) * 1000)
                      .round(),
            ),
          ),
        ),
    ],
  );
}

final DateTime _sunday = DateTime(2026, 12, 20, 8, 12);

const List<int> _splitSeconds = <int>[327, 322, 325, 331, 318, 316, 319, 309];
const List<int> _splitBpm = <int>[138, 146, 149, 153, 155, 156, 158, 163];

/// What is measured beside a run on a phone with a sensor.
final RunHeart measured = RunHeart(
  averageBpm: 152,
  maximumBpm: 171,
  activeKilocalories: 612,
  splitBpm: <int, int>{
    for (var i = 0; i < _splitBpm.length; i++) i + 1: _splitBpm[i],
  },
);

/// 8.02 km in 42:49, with everything a recorded run can have unless told
/// otherwise.
RunSummary easyRun({
  RunHeart? heart,
  bool route = true,
  double meters = 8020,
  String type = 'outdoor',
  String? notes,
  bool splits = true,
  bool phoneFigures = true,
  bool efforts = false,
}) {
  final Duration time = Duration(seconds: (meters / 1000 * 320.4).round());
  final List<RunPoint> points = _trace(3, 240, 10.7);
  return RunSummary(
    id: 'finished',
    startedAt: _sunday,
    duration: time,
    distanceMeters: meters,
    avgPaceSecondsPerKm: time.inSeconds / (meters / 1000),
    type: type,
    notes: notes,
    heart: heart,
    elevationGainMeters: phoneFigures ? 64 : null,
    elevationMaxMeters: phoneFigures ? 111 : null,
    steps: phoneFigures ? 7220 : null,
    points: route ? points : const <RunPoint>[],
    splits: <RunSplit>[
      if (splits) ...<RunSplit>[
        for (var i = 0; i < _splitSeconds.length; i++)
          if ((i + 1) * 1000 <= meters)
            RunSplit(
              index: i + 1,
              distanceMeters: 1000,
              duration: Duration(seconds: _splitSeconds[i]),
            ),
      ],
    ],
    bestEfforts: <BestEffort>[
      if (efforts)
        const BestEffort(
          distanceMeters: 5000,
          duration: Duration(minutes: 25, seconds: 44),
        ),
      if (efforts && meters > 10000)
        const BestEffort(
          distanceMeters: 10000,
          duration: Duration(minutes: 52, seconds: 12),
        ),
    ],
  );
}

/// Runs before this one, longer and slower, so that it is ordinary beside them.
final List<RunSummary> earlier = <RunSummary>[
  for (var i = 1; i <= 6; i++)
    RunSummary(
      id: 'before-$i',
      startedAt: _sunday.subtract(Duration(days: i * 3)),
      duration: Duration(minutes: i == 6 ? 64 : 48),
      distanceMeters: i == 6 ? 12000 : 9000,
      avgPaceSecondsPerKm: 320,
      bestEfforts: const <BestEffort>[
        BestEffort(
          distanceMeters: 5000,
          duration: Duration(minutes: 26, seconds: 10),
        ),
        BestEffort(
          distanceMeters: 10000,
          duration: Duration(minutes: 53, seconds: 30),
        ),
      ],
    ),
];

/// The session the plan had on the day.
const PlannedSession eightEasy = PlannedSession(
  weekday: DateTime.sunday,
  kind: SessionKind.easy,
  distanceMeters: 8000,
);

final RunSummary recovered = easyRun(notes: kRecoveredRunNote, heart: null);

final RunSummary manual = easyRun(
  type: 'manual',
  route: false,
  splits: false,
  phoneFigures: false,
);

// --- The half marathon ------------------------------------------------------

const double half = 21097.5;

const List<int> _halfSplits = <int>[
  323, 307, 309, 302, 292, 306, 339, 320, 326, 311, //
  347, 325, 356, 346, 338, 356, 346, 349, 353, 355, 371,
];

/// A half marathon as the phone had it: 21.69 km in 2:00:47.
RunSummary halfMarathon({RunRace? race, bool heart = true}) => RunSummary(
  id: 'half',
  startedAt: DateTime(2026, 10, 11, 9, 31),
  duration: const Duration(hours: 2, seconds: 47),
  distanceMeters: 21685.8,
  avgPaceSecondsPerKm: 334,
  steps: 16575,
  points: _trace(5, 480, 15),
  heart: heart
      ? RunHeart(
          averageBpm: 164,
          maximumBpm: 183,
          activeKilocalories: 1642,
          splitBpm: <int, int>{
            for (var i = 0; i < _halfSplits.length; i++) i + 1: 150 + i,
          },
        )
      : null,
  bestEfforts: const <BestEffort>[
    BestEffort(
      distanceMeters: 5000,
      duration: Duration(minutes: 25, seconds: 16),
    ),
    BestEffort(
      distanceMeters: 10000,
      duration: Duration(minutes: 52, seconds: 4),
    ),
    BestEffort(
      distanceMeters: half,
      duration: Duration(hours: 1, minutes: 57, seconds: 40),
    ),
  ],
  splits: <RunSplit>[
    for (var i = 0; i < _halfSplits.length; i++)
      RunSplit(
        index: i + 1,
        distanceMeters: 1000,
        duration: Duration(seconds: _halfSplits[i]),
      ),
    const RunSplit(
      index: 22,
      distanceMeters: 685.8,
      duration: Duration(seconds: 260),
    ),
  ],
  race: race,
);

const RunRace unofficial = RunRace(distanceMeters: half);

const RunRace official = RunRace(
  distanceMeters: half,
  officialTime: Duration(hours: 2, seconds: 30),
  name: 'Royal Parks Half',
);

final LabelledPlan halfPlan = LabelledPlan(
  record: PlanRecord(
    id: 'half-plan',
    startDate: DateTime(2026, 7, 20),
    weeks: 12,
    isActive: true,
    goalDistanceMeters: half,
    eventDate: DateTime(2026, 10, 11),
  ),
  label: 'Half marathon plan',
);

/// The runs of the twelve weeks before it.
final List<RunSummary> halfBlock = <RunSummary>[
  for (var week = 0; week < 12; week++)
    for (final (int day, double km) in <(int, double)>[
      (1, 6 + week * 0.3),
      (3, 7 + week * 0.4),
      (6, week == 11 ? 0 : 10 + week * 0.8),
    ])
      if (km > 0)
        RunSummary(
          startedAt: DateTime(2026, 7, 20 + week * 7 + day),
          duration: Duration(seconds: (km * 330).round()),
          distanceMeters: km * 1000,
        ),
];

/// A 5K race: 5.04 km by the phone, slowing at the end.
final RunSummary fiveK = asRecorded(
  RunSummary(
    id: 'five',
    startedAt: _sunday,
    duration: const Duration(minutes: 23, seconds: 42),
    distanceMeters: 5040,
    avgPaceSecondsPerKm: 282,
    splits: <RunSplit>[
      for (final (int i, int seconds) in <int>[272, 275, 281, 292, 291].indexed)
        RunSplit(
          index: i + 1,
          distanceMeters: 1000,
          duration: Duration(seconds: seconds),
        ),
      const RunSplit(
        index: 6,
        distanceMeters: 40,
        duration: Duration(seconds: 11),
      ),
    ],
    race: const RunRace(distanceMeters: 5000),
  ),
  5,
);
