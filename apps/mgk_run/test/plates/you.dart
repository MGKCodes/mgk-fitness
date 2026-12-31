/// **The You tab, the log on it and the forms behind it, in every state they
/// have** (package S6 of 2.0.0).
///
/// Nothing here reads the day: every date, "3h ago" and "days to go" is counted
/// from one fixed Monday. The shell cannot be told the time, so the tab is
/// drawn on its own with the shell's tabs copied under it. `shell-profile` in
/// `shell.dart` is the same page in the real shell.
///
/// Regenerate with:
///
///     flutter test test/plates/you.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_history.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/training_standing.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/history/domain/run_writer.dart';
import 'package:mgk_run/src/features/history/presentation/run_form_screen.dart';
import 'package:mgk_run/src/features/profile/domain/backup_state.dart';
import 'package:mgk_run/src/features/profile/domain/runner_stats.dart';
import 'package:mgk_run/src/features/profile/presentation/backup_card.dart';
import 'package:mgk_run/src/features/profile/presentation/profile_screen.dart';
import 'package:mgk_run/src/features/recording/domain/best_effort.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'fixture.dart';
import 'plate.dart';

/// A Monday afternoon.
final DateTime _now = DateTime(2026, 8, 24, 15);

RunSummary _run(
  DateTime at,
  double meters,
  int secondsPerKm, {
  int? shape,
  String type = 'outdoor',
}) => RunSummary(
  id: 'run-${at.toIso8601String()}',
  startedAt: at,
  duration: Duration(seconds: (meters / 1000 * secondsPerKm).round()),
  distanceMeters: meters,
  avgPaceSecondsPerKm: secondsPerKm.toDouble(),
  type: type,
  points: shape == null ? const [] : plateRoute(shape),
  bestEfforts: <BestEffort>[
    if (shape != null)
      for (final double d in kRecordDistancesMeters)
        if (meters >= d)
          BestEffort(
            distanceMeters: d,
            duration: Duration(
              seconds: (d / 1000 * (secondsPerKm - 6)).round(),
            ),
          ),
  ],
);

/// Eleven months of running, newest first, with one treadmill run in it.
final List<RunSummary> _year = <RunSummary>[
  for (int d = 1; d < 330; d++)
    if (const <int>{
          2,
          4,
          6,
          7,
        }.contains(_now.subtract(Duration(days: d)).weekday) &&
        (d ~/ 30) % 5 != 3)
      _run(
        DateTime(2026, 8, 24 - d, 7, 30),
        _now.subtract(Duration(days: d)).weekday == 7
            ? 14000.0 + (d % 5) * 1800
            : 5200.0 + (d % 4) * 1150,
        318 + (d % 7) * 5,
        shape: d == 6 ? null : d,
        type: d == 6 ? 'treadmill' : 'outdoor',
      ),
];

RunnerProfile _profile({double? goal = 42195, DateTime? event}) =>
    RunnerProfile(
      goalDistanceMeters: goal,
      eventDate: event,
      currentWeeklyMeters: 40000,
      longestRecentMeters: 18000,
      daysPerWeek: 4,
      availableWeekdays: const <int>{2, 4, 6, 7},
    );

final List<LabelledPlan> _past = labelPlans(<PlanRecord>[
  PlanRecord(
    id: 'a',
    startDate: DateTime(2025, 1, 6),
    weeks: 16,
    isActive: false,
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2025, 4, 27),
    endedAt: DateTime(2025, 3, 5),
  ),
  PlanRecord(
    id: 'b',
    startDate: DateTime(2025, 9, 1),
    weeks: 12,
    isActive: false,
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2025, 11, 23),
    endedAt: DateTime(2025, 11, 24),
    closure: PlanClosure.raced,
    raceTime: const Duration(hours: 1, minutes: 51, seconds: 9),
  ),
]);

ProfileBackupState _backup({
  bool syncing = false,
  int justSent = 0,
  Duration? ago = const Duration(hours: 3),
  bool failing = false,
}) => ProfileBackupState(
  signedIn: true,
  consented: true,
  syncing: syncing,
  justSent: justSent,
  health: BackupHealth(
    lastSucceededAt: ago == null ? null : _now.subtract(ago),
    lastFailedAt: failing ? _now : null,
  ),
);

/// The tab over the shell's own foot: its tabs, and the fade above them.
Widget _tab(
  List<RunSummary> runs, {
  RunnerProfile? profile,
  List<LabelledPlan> pastPlans = const <LabelledPlan>[],
  ProfileBackupState? backup,
  bool locked = false,
  bool coach = true,
  UnitSystem unit = UnitSystem.metric,
}) => Scaffold(
  body: Stack(
    children: <Widget>[
      ProfileScreen(
        stats: RunnerStats.from(runs, now: _now),
        runs: runs,
        now: _now,
        unit: unit,
        profile: profile,
        pastPlans: pastPlans,
        backup: backup,
        standing: TrainingStanding.read(runs: runs, now: _now, unit: unit),
        standingLocked: locked,
        onAskCoach: coach ? (_) {} : null,
        onOpenRun: (_) {},
        onAddRun: () {},
        onOpenSettings: () {},
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Builder(
          builder: (context) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  AppColors.ground.withValues(alpha: 0),
                  AppColors.ground,
                  AppColors.ground,
                ],
                stops: <double>[0, 28 / (28 + IconTabBar.heightOf(context)), 1],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 28),
              child: IconTabBar(
                selectedIndex: 3,
                onSelected: (_) {},
                destinations: const <NavPillDestination>[
                  NavPillDestination(
                    icon: Icons.home_outlined,
                    selectedIcon: Icons.home_outlined,
                    label: 'Today',
                  ),
                  NavPillDestination(
                    icon: Icons.calendar_month_outlined,
                    selectedIcon: Icons.calendar_month_outlined,
                    label: 'Plan',
                  ),
                  NavPillDestination(
                    icon: Icons.forum_outlined,
                    selectedIcon: Icons.forum_outlined,
                    label: 'Coach',
                  ),
                  NavPillDestination(
                    icon: Icons.person_outline,
                    selectedIcon: Icons.person_outline,
                    label: 'You',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  ),
);

Widget _full() => _tab(
  _year,
  profile: _profile(event: DateTime(2026, 11, 1)),
  pastPlans: _past,
  backup: _backup(),
);

/// A place to save to that does as it is told.
class _Writer implements RunWriter {
  const _Writer({this.saving = _never, this.deleting = _never});

  final Future<String> Function() saving;
  final Future<String> Function() deleting;

  static Future<String> _never() => Completer<String>().future;

  @override
  Future<String> add(RunDraft draft) => saving();

  @override
  Future<void> edit(String runId, RunDraft draft) => saving();

  @override
  Future<void> delete(String runId) => deleting();

  @override
  Future<RunDraft?> draftOf(String runId) async => null;

  @override
  Future<int> backfill() async => 0;

  @override
  Future<void> markRace(String runId, RunRace? race) async {}
}

final RunDraft _stored = RunDraft(
  startedAt: DateTime(2026, 8, 22, 7, 30),
  duration: const Duration(minutes: 41, seconds: 12),
  distanceMeters: 8050,
  type: kTypeOutdoor,
  rpe: 5,
);

Widget _form({
  RunDraft? initial,
  bool edit = false,
  RunWriter writer = const _Writer(),
  UnitSystem unit = UnitSystem.metric,
}) => RunFormScreen(
  editor: writer,
  runId: edit ? 'run-1' : null,
  initial: initial ?? (edit ? _stored : null),
  unit: unit,
  now: () => _now,
);

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double textScale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      screen,
      size: size,
      pixelRatio: 2,
      drive: (tester) async {
        await settle(tester);
        await then?.call(tester);
        await settle(tester);
      },
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  final Finder page = find
      .descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Brings [text] to just under the title.
  Future<void> bring(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(find.text(text), 200, scrollable: page);
    await settle(tester);
    await tester.drag(
      page,
      Offset(0, 130 - tester.getTopLeft(find.text(text)).dy),
    );
    await settle(tester);
  }

  // --- The tab ---------------------------------------------------------------

  for (final (String suffix, Size size) in <(String, Size)>[
    ('', kPhone),
    ('-small', kSmallPhone),
    ('-max', kMaxPhone),
  ]) {
    testWidgets('the tab, a year in$suffix', (tester) async {
      await draw(tester, 'you$suffix', _full(), size: size);
    });

    testWidgets('its log$suffix', (tester) async {
      await draw(
        tester,
        'you-log$suffix',
        _full(),
        size: size,
        then: (t) => bring(t, 'Add a run'),
      );
    });

    testWidgets('before the first run$suffix', (tester) async {
      await draw(
        tester,
        'you-empty$suffix',
        _tab(const <RunSummary>[], locked: true),
        size: size,
      );
    });
  }

  testWidgets('with large text', (tester) async {
    await draw(
      tester,
      'you-large-text',
      _full(),
      textScale: 2,
      size: kSmallPhone,
    );
  });

  testWidgets('its log with large text', (tester) async {
    await draw(
      tester,
      'you-log-large-text',
      _full(),
      textScale: 2,
      size: kSmallPhone,
      then: (t) => bring(t, 'Add a run'),
    );
  });

  testWidgets('its log, slow runs on the smallest phone', (tester) async {
    await draw(
      tester,
      'you-log-small-slow',
      _tab(<RunSummary>[
        _run(DateTime(2026, 8, 22, 9), 10000, 770, shape: 3),
        _run(DateTime(2026, 8, 19, 9), 5000, 402, shape: 4),
        _run(DateTime(2026, 8, 16, 9), 21097.5, 655, shape: 5),
        _run(DateTime(2026, 8, 12, 9), 5000, 318, shape: 6),
      ]),
      size: kSmallPhone,
      then: (t) => bring(t, 'Add a run'),
    );
  });

  testWidgets('its records', (tester) async {
    await draw(
      tester,
      'you-records',
      _full(),
      then: (t) => bring(t, 'Records'),
    );
  });

  testWidgets('its records and year with large text', (tester) async {
    await draw(
      tester,
      'you-records-large-text',
      _full(),
      textScale: 2,
      size: kSmallPhone,
      then: (t) => bring(t, 'Records'),
    );
  });

  testWidgets('in miles', (tester) async {
    await draw(tester, 'you-miles', _tab(_year, unit: UnitSystem.imperial));
  });

  testWidgets('the coach not bought', (tester) async {
    await draw(tester, 'you-locked', _tab(_year, locked: true));
  });

  testWidgets('no coach in the build', (tester) async {
    await draw(tester, 'you-no-coach', _tab(_year, coach: false));
  });

  testWidgets('a streak that has lapsed', (tester) async {
    await draw(tester, 'you-lapsed', _tab(_year.skip(20).toList()));
  });

  testWidgets('records off a log that was typed in', (tester) async {
    await draw(
      tester,
      'you-by-hand',
      _tab(<RunSummary>[
        _run(DateTime(2026, 8, 22, 9), 10000, 297),
        _run(DateTime(2026, 4, 26, 9), 42195, 324),
        _run(DateTime(2026, 3, 8, 9), 21097.5, 304),
      ]),
      then: (t) => bring(t, 'Records'),
    );
  });

  testWidgets('the year', (tester) async {
    await draw(tester, 'you-year', _full(), then: (t) => bring(t, 'The year'));
  });

  for (final (String name, String day) in const <(String, String)>[
    ('you-year-ran', '20/8: '),
    ('you-year-rest', '19/8: '),
  ]) {
    testWidgets('a day of it tapped: $name', (tester) async {
      await draw(
        tester,
        name,
        _full(),
        then: (tester) async {
          await bring(tester, 'The year');
          await tester.tap(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics && (w.properties.label ?? '').startsWith(day),
            ),
          );
        },
      );
    });
  }

  testWidgets('the year before the first run, and the rest', (tester) async {
    await draw(
      tester,
      'you-empty-foot',
      _tab(const <RunSummary>[], locked: true),
      then: (t) => bring(t, 'The year'),
    );
  });

  testWidgets('what they are training for, and before', (tester) async {
    await draw(
      tester,
      'you-goal',
      _full(),
      then: (t) => bring(t, 'Training for'),
    );
  });

  testWidgets('a rhythm, with no race', (tester) async {
    await draw(
      tester,
      'you-goal-none',
      _tab(_year, profile: _profile(goal: null)),
      then: (t) => bring(t, 'Training for'),
    );
  });

  testWidgets('a race that has been', (tester) async {
    await draw(
      tester,
      'you-goal-past',
      _tab(_year, profile: _profile(event: DateTime(2026, 8, 16))),
      then: (t) => bring(t, 'Training for'),
    );
  });

  testWidgets('the oldest run, clear of the tabs', (tester) async {
    await draw(
      tester,
      'you-log-end',
      _tab(_year.take(12).toList()),
      then: (tester) async {
        for (int i = 0; i < 4; i++) {
          await tester.drag(page, const Offset(0, -2000));
          await settle(tester);
        }
      },
    );
  });

  testWidgets('everything the backup line says', (tester) async {
    await draw(
      tester,
      'you-backup',
      Material(
        color: AppColors.ground,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screen),
          child: Column(
            children: <Widget>[
              for (final ProfileBackupState state in <ProfileBackupState>[
                _backup(),
                _backup(syncing: true),
                _backup(justSent: 3),
                _backup(ago: null),
                _backup(failing: true),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  child: BackupCard(state: state, now: _now),
                ),
            ],
          ),
        ),
      ),
      size: const Size(393, 290),
    );
  });

  // --- Adding a run ----------------------------------------------------------

  final Finder distance = find.byType(TextField).at(0);
  final Finder time = find.byType(TextField).at(1);

  /// A phone's keyboard: its room, left empty, since it is the phone's to draw.
  void keyboard(WidgetTester tester, double height) => tester.view.viewInsets =
      FakeViewPadding(bottom: height * tester.view.devicePixelRatio);

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(distance, '8.05');
    await tester.enterText(time, '41:12');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
  }

  for (final (String suffix, Size size) in <(String, Size)>[
    ('', kPhone),
    ('-small', kSmallPhone),
  ]) {
    testWidgets('adding a run$suffix', (tester) async {
      await draw(tester, 'you-add$suffix', pushed(_form()), size: size);
    });

    testWidgets('with the keyboard up$suffix', (tester) async {
      await draw(
        tester,
        'you-add-keyboard$suffix',
        pushed(_form()),
        size: size,
        then: (tester) async {
          await tester.enterText(distance, '8.05');
          keyboard(tester, size == kPhone ? 336 : 253);
          await settle(tester);
          await tester.showKeyboard(time);
          await tester.enterText(time, '41:12');
        },
      );
    });

    testWidgets('writing a note, keyboard up$suffix', (tester) async {
      await draw(
        tester,
        'you-add-note$suffix',
        pushed(_form()),
        size: size,
        then: (tester) async {
          await fill(tester);
          await tester.drag(find.byType(ListView), const Offset(0, -600));
          await settle(tester);
          await tester.tap(find.byType(TextField).last);
          keyboard(tester, size == kPhone ? 336 : 253);
          await settle(tester);
          await tester.enterText(
            find.byType(TextField).last,
            'Windy on the way out, easy coming home.',
          );
        },
      );
    });
  }

  testWidgets('with large text', (tester) async {
    await draw(
      tester,
      'you-add-large-text',
      pushed(_form()),
      textScale: 2,
      size: kSmallPhone,
    );
  });

  testWidgets('from Home, already on Treadmill', (tester) async {
    await draw(
      tester,
      'you-add-treadmill',
      pushed(
        _form(
          initial: RunDraft(startedAt: _now, type: kTypeTreadmill),
          unit: UnitSystem.imperial,
        ),
      ),
    );
  });

  testWidgets('filled in, ready to add', (tester) async {
    await draw(tester, 'you-add-ready', pushed(_form()), then: fill);
  });

  testWidgets('with something wrong', (tester) async {
    await draw(
      tester,
      'you-add-problems',
      pushed(_form()),
      then: (tester) async {
        await tester.enterText(distance, '0');
        await tester.enterText(time, '99');
        await tester.enterText(time, '');
        await tester.enterText(find.byType(TextField).at(2), '400');
        FocusManager.instance.primaryFocus?.unfocus();
      },
    );
  });

  testWidgets('being saved', (tester) async {
    await draw(
      tester,
      'you-add-saving',
      pushed(_form()),
      then: (tester) async {
        await fill(tester);
        await tester.tap(find.text('Add run'));
      },
    );
  });

  testWidgets('not saved', (tester) async {
    await draw(
      tester,
      'you-add-failed',
      pushed(_form(writer: _Writer(saving: () async => throw StateError('')))),
      then: (tester) async {
        await fill(tester);
        await tester.tap(find.text('Add run'));
        await settle(tester);
        await tester.drag(find.byType(ListView), const Offset(0, -600));
      },
    );
  });

  testWidgets('choosing the day', (tester) async {
    await draw(
      tester,
      'you-when-day',
      pushed(_form()),
      then: (tester) => tester.tap(find.text('24 Aug 2026, 15:00')),
    );
  });

  testWidgets('and the time', (tester) async {
    await draw(
      tester,
      'you-when-time',
      pushed(_form()),
      then: (tester) async {
        await tester.tap(find.text('24 Aug 2026, 15:00'));
        await settle(tester);
        await tester.tap(find.textContaining('Choose '));
      },
    );
  });

  // --- Correcting one, and deleting it ---------------------------------------

  for (final (String suffix, Size size) in <(String, Size)>[
    ('', kPhone),
    ('-small', kSmallPhone),
  ]) {
    testWidgets('correcting a run$suffix', (tester) async {
      await draw(
        tester,
        'you-edit$suffix',
        pushed(_form(edit: true)),
        size: size,
      );
    });

    testWidgets('asked before it is deleted$suffix', (tester) async {
      await draw(
        tester,
        'you-delete$suffix',
        pushed(_form(edit: true)),
        size: size,
        then: (tester) => tester.tap(find.byTooltip('Delete this run')),
      );
    });
  }

  testWidgets('asked with large text', (tester) async {
    await draw(
      tester,
      'you-delete-large-text',
      pushed(_form(edit: true)),
      textScale: 2,
      size: kSmallPhone,
      then: (tester) => tester.tap(find.byTooltip('Delete this run')),
    );
  });

  // Past the size at which the whole question fits, so it says there is more.
  testWidgets('asked with the largest text', (tester) async {
    await draw(
      tester,
      'you-delete-largest-text',
      pushed(_form(edit: true)),
      textScale: 3,
      size: kSmallPhone,
      then: (tester) => tester.tap(find.byTooltip('Delete this run')),
    );
  });

  testWidgets('the foot of it, with a note', (tester) async {
    await draw(
      tester,
      'you-edit-foot',
      pushed(
        _form(
          edit: true,
          initial: _stored.copyWith(
            avgHr: 152,
            notes: 'Windy on the way out, easy coming home. Left calf tight.',
          ),
        ),
      ),
      then: (t) => t.drag(find.byType(ListView), const Offset(0, -600)),
    );
  });

  testWidgets('a stored figure that is wrong', (tester) async {
    await draw(
      tester,
      'you-edit-wrong',
      pushed(_form(edit: true, initial: _stored.copyWith(avgHr: 400))),
    );
  });

  Future<void> delete(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Delete this run'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
  }

  testWidgets('being deleted', (tester) async {
    await draw(tester, 'you-deleting', pushed(_form(edit: true)), then: delete);
  });

  testWidgets('not deleted, with no signal', (tester) async {
    await draw(
      tester,
      'you-delete-failed',
      pushed(
        _form(
          edit: true,
          writer: _Writer(deleting: () async => throw const RunDeleteFailed()),
        ),
      ),
      then: delete,
    );
  });
}
