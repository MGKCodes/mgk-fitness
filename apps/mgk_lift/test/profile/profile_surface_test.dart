import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/profile/presentation/profile_surface.dart';
import 'package:mgk_lift/src/features/profile/presentation/you_rows.dart';
import 'package:mgk_lift/src/features/profile/presentation/you_weeks.dart';
import 'package:mgk_lift/src/features/stats/domain/training_stats.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

Session session(
  DateTime day, {
  String name = 'Evening session',
  String exercise = 'Barbell Bench Press',
  List<SessionSet> sets = const <SessionSet>[],
}) => Session(
  id: day.toIso8601String() + exercise + name,
  name: name,
  startedAt: day,
  endedAt: day.add(const Duration(hours: 1)),
  exercises: <SessionExercise>[
    SessionExercise(
      id: 'e$exercise',
      name: exercise,
      orderIndex: 0,
      sets: sets,
    ),
  ],
);

SessionSet done(double kg, int reps) => SessionSet(
  id: 's$kg-$reps',
  setNumber: 1,
  weightKg: kg,
  reps: reps,
  isCompleted: true,
);

Widget wrap(Widget child) => MaterialApp(theme: AppTheme.dark, home: child);

/// A tile with [label] over [figure], and [unit] after it.
Finder tile(String label, String figure, [String? unit]) =>
    find.byWidgetPredicate(
      (w) =>
          w is FigureTile &&
          w.label == label &&
          w.figure == figure &&
          w.unit == unit,
    );

/// The figure the tab leads with, and its unit.
Finder lead(String figure, [String? unit]) => find.byWidgetPredicate(
  (w) => w is HeroFigure && w.figure == figure && w.unit == unit,
);

/// A row that says [label] to a screen reader.
Finder row(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

Finder button(String label) =>
    find.byWidgetPredicate((w) => w is SlabButton && w.label == label);

Future<void> showYear(WidgetTester tester) async {
  await tester.tap(find.text('Show the year'));
  await tester.pumpAndSettle();
}

void main() {
  // The tab is a tall scroller. A phone-shaped width and a viewport tall enough for
  // the whole surface tests what a lifter scrolls through rather than its first
  // screen.
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(400, 3000)
      ..devicePixelRatio = 1;
  });

  tearDown(() => binding.platformDispatcher.views.first.reset());

  group('laid out', () {
    testWidgets('titled You, with the way to settings', (
      WidgetTester tester,
    ) async {
      var settings = 0;
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            onOpenSettings: () => settings++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YOU'), findsOneWidget);
      expect(find.textContaining('Profile'), findsNothing);
      // Top right, level with the title.
      final gear = tester.getCenter(find.byTooltip('Settings'));
      expect(gear.dx, greaterThan(340));
      expect(gear.dy, closeTo(tester.getCenter(find.text('YOU')).dy, 1));
      await tester.tap(find.byTooltip('Settings'));
      expect(settings, 1);
      // A tab's root, with nothing behind it.
      expect(find.byType(BackButton), findsNothing);
      // The eyebrow-and-headline it had until Run's became the standard.
      expect(find.text('Your training'), findsNothing);
    });

    testWidgets('the weight, the weeks, the figures, photos, records, the '
        'table, then the log', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            onOpenPhotos: () {},
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tops = <double>[
        for (final text in <String>[
          'YOU',
          'Lifted in all.',
          'LAST 4 WEEKS, 1 SESSION',
          'STREAK',
          'PROGRESS PHOTOS',
          'RECORDS',
          'MOST TRAINED',
          '1 SESSION',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, orderedEquals(<double>[...tops]..sort()));
    });
  });

  group('an empty log', () {
    // The layout renders either way, with words where the figures will be, and
    // one sentence saying what builds there.

    testWidgets('leads with nothing yet and says what builds there', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(ProfileSurface(now: DateTime(2026, 8, 24))));
      await tester.pumpAndSettle();

      expect(lead('NOTHING YET'), findsOneWidget);
      expect(
        find.textContaining('Log your first session and your totals'),
        findsOneWidget,
      );
      // No button urging a session: that is Today's.
      expect(find.byType(SlabButton), findsNothing);
      expect(find.text('See all'), findsNothing);
    });

    testWidgets('shows every heading it will fill', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(ProfileSurface(now: DateTime(2026, 8, 24))));
      await tester.pumpAndSettle();

      for (final label in <String>[
        'LAST 4 WEEKS',
        'SESSIONS',
        'TIME',
        'STREAK',
        'RECORDS',
        'Heaviest lift',
        'Biggest session',
        'MOST TRAINED',
        'YOUR SESSIONS',
      ]) {
        expect(find.text(label), findsWidgets, reason: '$label is missing');
      }
      expect(find.byType(YouFourWeeks), findsOneWidget);
      await showYear(tester);
      expect(find.text('THE YEAR'), findsOneWidget);
      expect(find.text('Every session you log shows up here.'), findsOneWidget);
    });

    testWidgets('says none in words, not zeroes and not dashes', (
      WidgetTester tester,
    ) async {
      // A lifter who has not trained has not scored zero; they have not
      // started.
      await tester.pumpWidget(wrap(ProfileSurface(now: DateTime(2026, 8, 24))));
      await tester.pumpAndSettle();

      for (final label in <String>['Sessions', 'Time', 'Streak']) {
        expect(tile(label, 'None'), findsOneWidget);
      }
      expect(find.text('None yet'), findsNWidgets(2));
      expect(find.textContaining(RegExp(r'\b0\b')), findsNothing);
      await showYear(tester);
      expect(find.textContaining(RegExp(r'\b0\b')), findsNothing);
      expect(find.textContaining(RegExp('[—–]')), findsNothing);
    });

    testWidgets('holds the log open with two rows there is nothing to tap', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(ProfileSurface(now: DateTime(2026, 8, 24))));
      await tester.pumpAndSettle();

      expect(find.text('Date, time, sets, load'), findsNWidgets(2));
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });

  group('the figures', () {
    testWidgets('are folds over the log', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
              session(
                DateTime(2026, 8, 5),
                exercise: 'Barbell Back Squat',
                sets: <SessionSet>[done(120, 5)],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tile('Sessions', '2'), findsOneWidget);
      expect(tile('Time', '2', 'h'), findsOneWidget);
      // 100x5 + 120x5 = 1100 kg, shown as tonnes past four figures.
      expect(lead('1.1', 'TONNES'), findsOneWidget);
    });

    testWidgets('the streak is counted in weeks', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tile('Streak', '1', 'wk'), findsOneWidget);
    });

    testWidgets('a lapsed streak is none, not a zero', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 20),
            log: <Session>[
              session(DateTime(2026, 6, 1), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tile('Streak', 'None'), findsOneWidget);
    });
  });

  testWidgets('records are the heaviest set and the biggest session', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        ProfileSurface(
          now: DateTime(2026, 8, 6),
          log: <Session>[
            session(
              DateTime(2026, 8, 3),
              sets: <SessionSet>[done(100, 5), done(80, 10)],
            ),
            session(
              DateTime(2026, 8, 5),
              exercise: 'Barbell Back Squat',
              sets: <SessionSet>[done(120, 5)],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(row('Heaviest lift, 120 kg'), findsOneWidget);
    // 100x5 + 80x10, more than the squat session's 600.
    expect(row('Biggest session, 1,300 kg'), findsOneWidget);
  });

  group('most trained', () {
    testWidgets('ranks by sessions, not by sets', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
              session(DateTime(2026, 8, 4), sets: <SessionSet>[done(100, 5)]),
              session(
                DateTime(2026, 8, 5),
                exercise: 'Barbell Back Squat',
                sets: <SessionSet>[done(120, 5), done(120, 5), done(120, 5)],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bench = tester.getTopLeft(find.text('Barbell Bench Press')).dy;
      final squat = tester.getTopLeft(find.text('Barbell Back Squat')).dy;
      expect(bench, lessThan(squat));
    });

    testWidgets('the count is labelled, not left as a bare number', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Once over the count in all, once over the table's column.
      expect(find.text('SESSIONS'), findsNWidgets(2));
    });

    testWidgets('the label goes where it would fall under the heading', (
      WidgetTester tester,
    ) async {
      final semantics = tester.ensureSemantics();
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final (text, shown) in const <(double, bool)>[
        (1, true),
        (3, false),
      ]) {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: SizedBox(
                width: 345,
                child: const YouMostTrained(
                  rows: <ExerciseCount>[
                    ExerciseCount(name: 'Barbell Row', sessions: 1),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('SESSIONS'), shown ? findsOneWidget : findsNothing);
        // Said by the row either way.
        expect(find.bySemanticsLabel(RegExp(r', 1 session$')), findsOneWidget);
      }
      semantics.dispose();
    });

    testWidgets('a row opens its movement', (WidgetTester tester) async {
      String? opened;
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(120, 6)]),
            ],
            onOpenMovement: (name) => opened = name,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Barbell Bench Press'));
      await tester.pumpAndSettle();

      expect(opened, 'Barbell Bench Press');
    });

    testWidgets('with nowhere to open, the rows stay text', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: <Session>[
              session(DateTime(2026, 8, 3), sets: <SessionSet>[done(120, 6)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.ancestor(
          of: find.text('Barbell Bench Press'),
          matching: find.byType(PressScale),
        ),
        findsNothing,
      );
    });
  });

  group('units', () {
    // This tab reporting kilograms while the session screen reports pounds is
    // the "two screens, two answers" fault the warm-up bug was.

    testWidgets('volume follows the chosen unit', (WidgetTester tester) async {
      final log = <Session>[
        session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
      ];

      await tester.pumpWidget(
        wrap(ProfileSurface(now: DateTime(2026, 8, 6), log: log)),
      );
      await tester.pumpAndSettle();
      expect(lead('500', 'KG'), findsOneWidget);
      expect(find.text('500 kg'), findsWidgets);

      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            log: log,
            massUnit: MassUnit.pounds,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(lead('1,102', 'LB'), findsOneWidget);
      expect(row('Biggest session, 1,102 lb'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\bkg\b')), findsNothing);
    });

    testWidgets('pounds are never reported in tonnes', (
      WidgetTester tester,
    ) async {
      // A short ton is 2,000 lb and nobody means that, so the lifetime figure
      // takes thousands separators rather than a unit no lifter uses.
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            massUnit: MassUnit.pounds,
            log: <Session>[
              for (var i = 0; i < 12; i++)
                session(
                  DateTime(2026, 8, 3),
                  exercise: 'Movement $i',
                  sets: <SessionSet>[done(100, 10)],
                ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(lead('26,455', 'LB'), findsOneWidget);
      expect(find.text('TONNES'), findsNothing);
      await showYear(tester);
      expect(find.text('1 day trained, 26,455 lb.'), findsOneWidget);
    });
  });

  group('the last four weeks', () {
    /// Thursday 20 August: the window opens on Monday 27 July.
    final now = DateTime(2026, 8, 20, 9);

    Future<void> pump(
      WidgetTester tester,
      List<Session> log, {
      StandingPlan? plan,
    }) async {
      await tester.pumpWidget(
        wrap(ProfileSurface(now: now, log: log, plan: plan)),
      );
      await tester.pumpAndSettle();
    }

    Iterable<BoxDecoration> drawn(WidgetTester tester, String label) => tester
        .widgetList<Container>(
          find.descendant(of: row(label), matching: find.byType(Container)),
        )
        .map((c) => c.decoration)
        .whereType<BoxDecoration>();

    testWidgets('fills a day that was lifted and rings today', (
      WidgetTester tester,
    ) async {
      await pump(tester, <Session>[
        session(DateTime(2026, 8, 17), sets: <SessionSet>[done(100, 5)]),
        session(DateTime(2026, 7, 27), sets: <SessionSet>[done(100, 5)]),
        // The day before the window opens.
        session(DateTime(2026, 7, 26), sets: <SessionSet>[done(100, 5)]),
      ]);

      expect(find.text('LAST 4 WEEKS, 2 SESSIONS'), findsOneWidget);
      for (final day in <String>['Monday 17 August', 'Monday 27 July']) {
        expect(
          drawn(tester, '$day, lifted').single.color,
          AppColors.textPrimary,
        );
      }
      expect(
        drawn(tester, 'Tuesday 18 August, rest day').single.color,
        AppColors.surface,
      );
      final today = drawn(tester, 'Thursday 20 August, today, not lifted yet');
      expect(today.where((d) => d.border != null), hasLength(1));
      expect(today.map((d) => d.color).nonNulls, isEmpty);
      expect(row('Friday 21 August, still to come'), findsOneWidget);
    });

    testWidgets('today keeps its ring once it is lifted', (
      WidgetTester tester,
    ) async {
      await pump(tester, <Session>[
        session(DateTime(2026, 8, 20, 7), sets: <SessionSet>[done(100, 5)]),
      ]);

      expect(find.text('LAST 4 WEEKS, 1 SESSION'), findsOneWidget);
      final today = drawn(tester, 'Thursday 20 August, today, lifted');
      expect(today.where((d) => d.border != null), hasLength(1));
      expect(today.map((d) => d.color), contains(AppColors.textPrimary));
    });

    group('with a plan', () {
      /// Tuesday, Thursday and Saturday: one gone, today, and one to come.
      const plan = StandingPlan(
        id: 'plan',
        name: 'Push / Pull / Legs',
        dayOrder: <String>['Push', 'Pull', 'Legs'],
        weekdays: <int>[DateTime.tuesday, DateTime.thursday, DateTime.saturday],
        slots: <String, List<MovementSlot>>{},
      );
      final edge = Border.all(color: AppColors.choiceEdge);

      testWidgets('a day to come that it trains on is outlined', (
        tester,
      ) async {
        await pump(tester, const <Session>[], plan: plan);
        final saturday = drawn(tester, 'Saturday 22 August, planned').single;
        expect(saturday.border, edge);
        expect(saturday.color, isNull);
        // The days either side are not in it.
        for (final day in <String>['Friday 21', 'Sunday 23']) {
          final other = drawn(tester, '$day August, still to come').single;
          expect(other.border, isNull);
          expect(other.color, isNotNull);
        }
      });

      testWidgets('today is outlined inside its ring', (tester) async {
        await pump(tester, const <Session>[], plan: plan);
        final today = drawn(tester, 'Thursday 20 August, today, planned');
        expect(today.map((d) => d.border), <BoxBorder>[
          Border.all(color: AppColors.textPrimary, width: 2),
          edge,
        ]);
      });

      testWidgets('a day gone by is never said to have been planned', (
        tester,
      ) async {
        await pump(tester, <Session>[
          session(DateTime(2026, 8, 11), sets: <SessionSet>[done(100, 5)]),
        ], plan: plan);
        // This Tuesday, and last Thursday and Saturday, were the plan's.
        for (final day in <String>[
          'Tuesday 18',
          'Thursday 13',
          'Saturday 15',
        ]) {
          final gone = drawn(tester, '$day August, rest day').single;
          expect(gone.border, isNull, reason: day);
          expect(gone.color, AppColors.surface, reason: day);
        }
        expect(row('Tuesday 11 August, lifted'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                (w.properties.label?.endsWith('planned') ?? false),
          ),
          findsNWidgets(2),
        );
      });

      testWidgets('lifted wins over planned', (tester) async {
        final log = <Session>[
          session(DateTime(2026, 8, 20, 7), sets: <SessionSet>[done(100, 5)]),
        ];
        await pump(tester, log);
        final without = drawn(
          tester,
          'Thursday 20 August, today, lifted',
        ).toList();
        await pump(tester, log, plan: plan);
        expect(
          drawn(tester, 'Thursday 20 August, today, lifted').toList(),
          without,
        );
      });

      testWidgets('and with none, nothing is outlined but today', (
        tester,
      ) async {
        await pump(tester, const <Session>[]);
        expect(row('Saturday 22 August, still to come'), findsOneWidget);
        expect(
          row('Thursday 20 August, today, not lifted yet'),
          findsOneWidget,
        );
        expect(
          tester
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(YouFourWeeks),
                  matching: find.byType(Container),
                ),
              )
              .map((c) => c.decoration)
              .whereType<BoxDecoration>()
              .where((d) => d.border != null),
          hasLength(1),
        );
      });
    });

    testWidgets('two sessions in a day are said as two', (
      WidgetTester tester,
    ) async {
      await pump(tester, <Session>[
        session(DateTime(2026, 8, 18, 18), sets: <SessionSet>[done(100, 5)]),
        session(DateTime(2026, 8, 18, 7), sets: <SessionSet>[done(100, 5)]),
      ]);

      expect(find.text('LAST 4 WEEKS, 2 SESSIONS'), findsOneWidget);
      expect(row('Tuesday 18 August, 2 sessions'), findsOneWidget);
    });

    testWidgets('says so when none of the log is in them', (
      WidgetTester tester,
    ) async {
      await pump(tester, <Session>[
        session(DateTime(2026, 5, 4), sets: <SessionSet>[done(100, 5)]),
      ]);

      expect(find.text('LAST 4 WEEKS, NO SESSIONS'), findsOneWidget);
    });

    testWidgets('a session still open is not counted', (
      WidgetTester tester,
    ) async {
      await pump(tester, <Session>[
        Session(id: 'open', name: 'Push', startedAt: now),
      ]);

      expect(find.text('LAST 4 WEEKS'), findsOneWidget);
      expect(lead('NOTHING YET'), findsOneWidget);
    });
  });

  group('the year', () {
    testWidgets('is a press away, counting days trained and their load', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            log: <Session>[
              session(DateTime(2026, 8, 17), sets: <SessionSet>[done(100, 5)]),
              session(DateTime(2026, 8, 19), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(YouYear), findsNothing);
      await showYear(tester);
      expect(find.byType(YouYear), findsOneWidget);
      expect(find.byType(YouFourWeeks), findsNothing);
      // Tonnes past four figures, as the total in all is.
      expect(find.text('2 days trained, 1.0 t.'), findsOneWidget);
      expect(find.text('Trained'), findsOneWidget);
      expect(find.text('Rest'), findsOneWidget);

      await tester.tap(find.text('Show 4 weeks'));
      await tester.pumpAndSettle();
      expect(find.byType(YouFourWeeks), findsOneWidget);
    });

    testWidgets('says day, not days, for one', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            log: <Session>[
              session(DateTime(2026, 8, 17), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await showYear(tester);

      expect(find.text('1 day trained, 500 kg.'), findsOneWidget);
    });

    testWidgets('opens on the present, and a day says what it held', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            log: <Session>[
              session(DateTime(2026, 8, 17), sets: <SessionSet>[done(100, 5)]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await showYear(tester);

      // On screen without scrolling, so the year is at its right end.
      await tester.tap(row('Monday 17 August, 500 kg').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Mon 17 Aug 2026, 500 kg'), findsOneWidget);

      await tester.tap(row('Tuesday 18 August, rest day').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Tue 18 Aug 2026, rest day'), findsOneWidget);

      // Pressed again, the key comes back.
      await tester.tap(row('Tuesday 18 August, rest day').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Trained'), findsOneWidget);
    });
  });

  group('the log', () {
    testWidgets('shows the recent sessions and hands over to all of them', (
      WidgetTester tester,
    ) async {
      var history = 0;
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            onOpenHistory: () => history++,
            log: <Session>[
              for (var i = 0; i < 7; i++)
                session(
                  DateTime(2026, 8, 20 - i),
                  name: 'Session $i',
                  sets: <SessionSet>[done(100, 5)],
                ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('7 SESSIONS'), findsOneWidget);
      expect(find.text('Session 0'), findsOneWidget);
      expect(find.text('Session 4'), findsOneWidget);
      expect(find.text('Session 5'), findsNothing);

      await tester.tap(find.text('See all'));
      expect(history, 1);
    });

    testWidgets('a session opens from its row', (WidgetTester tester) async {
      Session? opened;
      final only = session(
        DateTime(2026, 8, 20),
        name: 'Push',
        sets: <SessionSet>[done(100, 5)],
      );
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 24),
            log: <Session>[only],
            onOpenSession: (s) => opened = s,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 SESSION'), findsOneWidget);
      expect(row('Push, Thu 20 Aug, 1h 00m, 1 set, 500 kg'), findsOneWidget);
      await tester.tap(find.text('Push'));
      expect(opened, same(only));
    });
  });

  testWidgets('a lifter with no weight logged leads with their sessions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        ProfileSurface(
          now: DateTime(2026, 8, 6),
          log: <Session>[
            session(
              DateTime(2026, 8, 3),
              exercise: 'Pull Up',
              sets: <SessionSet>[done(0, 8)],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(lead('1', 'SESSION'), findsOneWidget);
    expect(find.textContaining('0 kg'), findsNothing);
    await showYear(tester);
    expect(find.text('1 day trained.'), findsOneWidget);
  });

  group('progress photos', () {
    testWidgets('open from their button', (WidgetTester tester) async {
      var photos = 0;
      await tester.pumpWidget(
        wrap(
          ProfileSurface(
            now: DateTime(2026, 8, 6),
            onOpenPhotos: () => photos++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(button('Progress photos'));
      expect(photos, 1);
    });

    testWidgets('are not offered where there is nowhere to go', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(ProfileSurface(now: DateTime(2026, 8, 6))));
      await tester.pumpAndSettle();

      expect(button('Progress photos'), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
    });
  });

  testWidgets('figures are said in words', (WidgetTester tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      wrap(
        ProfileSurface(
          now: DateTime(2026, 8, 6),
          onOpenMovement: (_) {},
          log: <Session>[
            for (final day in <int>[3, 5])
              session(
                DateTime(2026, 8, day),
                sets: <SessionSet>[done(100, 10)],
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final said in <String>[
      'You',
      '2.0 tonnes',
      'Last 4 weeks, 2 sessions',
      'Monday 3 August, lifted',
      'Sessions, 2',
      'Time, 2 hours',
      'Streak, 1 week',
      'Heaviest lift, 100 kg',
      'Barbell Bench Press, 2 sessions',
      'Evening session, Wed 5 Aug, 1h 00m, 1 set, 1,000 kg',
    ]) {
      expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
    }
    semantics.dispose();
  });

  group('fits', () {
    for (final (name, size, scale) in <(String, Size, double)>[
      ('a small phone', const Size(320, 568), 1),
      ('large text', const Size(400, 852), 2),
      ('large text on a small phone', const Size(320, 568), 2),
    ]) {
      for (final empty in <bool>[false, true]) {
        testWidgets('$name, ${empty ? 'empty' : 'full'}', (
          WidgetTester tester,
        ) async {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          var photos = 0;
          await tester.pumpWidget(
            wrap(
              ProfileSurface(
                now: DateTime(2026, 8, 24),
                massUnit: MassUnit.pounds,
                onOpenSettings: () {},
                onOpenPhotos: () => photos++,
                onOpenHistory: () {},
                onOpenMovement: (_) {},
                onOpenSession: (_) {},
                log: <Session>[
                  if (!empty)
                    for (var i = 0; i < 60; i++)
                      session(
                        DateTime(2026, 8, 24 - i),
                        name: 'Upper body, heavy and then some $i',
                        exercise: 'Single Arm Cable Tricep Pushdown ${i % 6}',
                        sets: <SessionSet>[
                          for (var n = 0; n < 9; n++) done(142.5, 12),
                        ],
                      ),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.ensureVisible(find.text('Show the year'));
          await tester.pumpAndSettle();
          await showYear(tester);
          expect(tester.takeException(), isNull);

          await tester.ensureVisible(button('Progress photos'));
          await tester.pumpAndSettle();
          await tester.tap(button('Progress photos'));
          expect(photos, 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('claims nothing about Run, which it does not read', (
    WidgetTester tester,
  ) async {
    // It once said "Runs you log in Run appear here too." Nothing in Lift
    // reads Run's data.
    await tester.pumpWidget(
      wrap(
        ProfileSurface(
          now: DateTime(2026, 8, 6),
          log: <Session>[
            session(DateTime(2026, 8, 3), sets: <SessionSet>[done(100, 5)]),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Run'), findsNothing);
  });
}
