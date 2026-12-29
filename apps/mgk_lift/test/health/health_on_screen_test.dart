import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_health/mgk_health.dart';
import 'package:mgk_lift/main.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/health/domain/health_access.dart';
import 'package:mgk_lift/src/features/health/domain/session_figures.dart';
import 'package:mgk_lift/src/features/health/domain/session_heart.dart';
import 'package:mgk_lift/src/features/health/presentation/health_ask_screen.dart';
import 'package:mgk_lift/src/features/health/presentation/heart_mark.dart';
import 'package:mgk_lift/src/features/onboarding/domain/intro_store.dart';
import 'package:mgk_lift/src/features/onboarding/domain/walkthrough_script.dart';
import 'package:mgk_lift/src/features/settings/domain/unit_preferences.dart';
import 'package:mgk_lift/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../support/fake_health.dart';
import '../tracking/phone_sizes.dart';
import '../tracking/session_driver.dart';

const String _bench = 'Barbell Bench Press';

final DateTime _start = DateTime(2027, 1, 14, 18, 30);

Session _session({int logged = 1, bool over = false}) => Session(
  id: 'open',
  name: 'Push',
  startedAt: _start,
  endedAt: over ? _start.add(const Duration(minutes: 52)) : null,
  exercises: <SessionExercise>[
    for (final (i, lift) in const <String>[
      _bench,
      'Incline Dumbbell Press',
    ].indexed)
      SessionExercise(
        id: 'e$i',
        name: lift,
        orderIndex: i,
        sets: <SessionSet>[
          for (var n = 0; n < 3; n++)
            SessionSet(
              id: 'e$i-$n',
              setNumber: n + 1,
              reps: 8,
              weightKg: 62.5,
              isCompleted: over || i * 3 + n < logged,
            ),
        ],
      ),
  ],
);

const SessionFigures _all = SessionFigures(
  averageBpm: 118,
  maximumBpm: 151,
  activeKilocalories: 312.4,
);

void main() {
  Future<HeartRecorder> pumpSession(
    WidgetTester tester, {
    LiveHeart heart = const HeartOff(),
    Size size = const Size(393, 852),
    double text = 1,
    SessionFigures figures = SessionFigures.none,
  }) async {
    final session = _session();
    final recorder = HeartRecorder(session, heart: heart, figures: figures);
    await pumpPhone(
      tester,
      ActiveSessionScreen(
        recorder: recorder,
        session: session,
        now: _start.add(const Duration(minutes: 12)),
        onOpenCoach: () {},
      ),
      size: size,
      text: text,
    );
    return recorder;
  }

  group('the heart in a session', () {
    testWidgets('is said in each of its states', (tester) async {
      final semantics = tester.ensureSemantics();
      final recorder = await pumpSession(tester);
      expect(find.text('BPM'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^Heart rate')), findsNothing);

      recorder.show(const HeartWaiting());
      await tester.pump();
      await tester.pump();
      expect(
        find.bySemanticsLabel('Heart rate, no reading yet'),
        findsOneWidget,
      );

      recorder.show(const HeartReading(128));
      await tester.pump();
      await tester.pump();
      expect(find.text('128'), findsOneWidget);
      expect(find.text('BPM'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Heart rate 128 beats per minute'),
        findsOneWidget,
      );

      recorder.show(const HeartLost());
      await tester.pump();
      await tester.pump();
      expect(find.text('128'), findsNothing, reason: 'never a stale number');
      expect(find.bySemanticsLabel('Heart rate, no reading'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('goes old by itself, with no event to say so', (tester) async {
      final recorder = await pumpSession(
        tester,
        heart: const HeartReading(128),
      );
      expect(find.text('128'), findsOneWidget);
      recorder.heart = const HeartLost();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('128'), findsNothing);
    });

    for (final phone in <({String name, Size size, double text})>[
      (name: 'an ordinary phone', size: const Size(393, 852), text: 1),
      ...kTightPhones,
    ]) {
      testWidgets('moves nothing else, in any state, on ${phone.name}', (
        tester,
      ) async {
        final recorder = await pumpSession(
          tester,
          size: phone.size,
          text: phone.text,
        );
        List<Rect> places() => <Rect>[
          tester.getRect(liftName(_bench)),
          tester.getRect(square(_bench, 'set 1')),
          tester.getRect(slab('Log set')),
          for (final field in find.byType(TextField).evaluate())
            tester.getRect(find.byWidget(field.widget)),
        ];
        final off = places();
        for (final heart in const <LiveHeart>[
          HeartWaiting(),
          HeartReading(128),
          HeartLost(),
        ]) {
          recorder.show(heart);
          await tester.pump();
          await tester.pump();
          expect(places(), off, reason: '$heart');
          expect(
            tester.getSize(find.byType(HeartMark)).height,
            lessThanOrEqualTo(22 * phone.text),
          );
        }

        // Resting: it moves to stand by the time, and off is not there.
        await logSet(tester);
        await tester.pumpAndSettle();
        expect(find.byType(HeartMark), findsNothing);
        expect(find.byType(RestHeart), findsOneWidget);
        recorder.show(const HeartReading(128));
        await tester.pump();
        await tester.pump();
        expect(find.text('128'), findsOneWidget);
        final time = tester.getRect(find.byType(HeroFigure).first);
        for (final heart in const <LiveHeart>[HeartWaiting(), HeartLost()]) {
          recorder.show(heart);
          await tester.pump();
          await tester.pump();
          expect(tester.getRect(find.byType(HeroFigure).first), time);
        }
        recorder.show(const HeartOff());
        await tester.pump();
        await tester.pump();
        expect(tester.getSize(find.byType(RestHeart)), Size.zero);
      });
    }
  });

  group('Finish', () {
    testWidgets('waits for the figures, and nothing can be pressed or left '
        'meanwhile', (tester) async {
      final recorder = await pumpSession(tester, figures: _all);
      recorder.holding = Completer<void>();
      await tester.tap(headerButton('Finish'));
      await tester.pumpAndSettle();
      await tester.tap(slab('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Saving'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.tap(slab('Log set'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(sheetLines(tester).first.semanticsLabel, contains('1 of 3'));

      recorder.holding!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SessionSummaryScreen), findsOneWidget);
      expect(find.text('118'), findsOneWidget);
    });

    Future<void> summary(
      WidgetTester tester,
      SessionFigures figures, {
      bool past = false,
      Size size = const Size(393, 852),
      double text = 1,
    }) => pumpPhone(
      tester,
      SessionSummaryScreen(
        session: withFigures(_session(over: true), figures),
        onEdit: past ? () {} : null,
        onDelete: past ? () {} : null,
        onFeel: past ? null : (_) async {},
      ),
      size: size,
      text: text,
    );

    for (final past in <bool>[false, true]) {
      final what = past ? 'a past session' : 'the finished screen';
      testWidgets('$what has a tile for each figure', (tester) async {
        final semantics = tester.ensureSemantics();
        await summary(tester, _all, past: past);
        for (final said in <String>[
          'Average heart rate, 118 beats per minute',
          'Highest heart rate, 151 beats per minute',
          'Calories burned, 312',
        ]) {
          expect(find.bySemanticsLabel(said), findsOneWidget);
        }
        expect(find.textContaining('Health'), findsNothing);
        semantics.dispose();
      });

      testWidgets('$what has no tile for a figure there is not', (
        tester,
      ) async {
        await summary(
          tester,
          const SessionFigures(averageBpm: 118, maximumBpm: 151),
          past: past,
        );
        expect(find.text('AVG HEART'), findsOneWidget);
        expect(find.text('CALORIES'), findsNothing);
        expect(find.text('0'), findsNothing);

        await summary(tester, SessionFigures.none, past: past);
        expect(find.text('AVG HEART'), findsNothing);
        expect(find.text('MAX HEART'), findsNothing);
        expect(find.byType(FigureTile), findsNWidgets(3));
      });
    }

    for (final phone in kTightPhones) {
      testWidgets('the tiles fit ${phone.name}', (tester) async {
        await summary(tester, _all, size: phone.size, text: phone.text);
        await scrollThrough(tester);
      });
    }
  });

  group('the question', () {
    late AppDatabase db;
    late FakeWarmUp ios;
    late InMemoryHealthAnswer store;
    late List<FakeWorkout> made;

    setUp(() {
      db = AppDatabase.memory();
      ios = FakeWarmUp();
      store = InMemoryHealthAnswer();
      made = <FakeWorkout>[];
    });
    tearDown(() => db.close());

    Future<SessionHeart> app(
      WidgetTester tester, {
      bool available = true,
      IntroStore? intro,
    }) async {
      final health = fakeHealth(
        available: available,
        warmUp: ios,
        store: store,
      );
      final heart = SessionHeart(
        workout: () {
          final workout = FakeWorkout();
          made.add(workout);
          return workout;
        },
        allowed: health.asked,
      );
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MgkLiftApp(
          database: db,
          health: health,
          heart: heart,
          introStore: intro,
        ),
      );
      await tester.pumpAndSettle();
      return heart;
    }

    Future<void> start(WidgetTester tester) async {
      await tester.tap(find.text('START A SESSION'));
      await tester.pumpAndSettle();
      await tester.tap(slab('Blank session'));
      await tester.pumpAndSettle();
    }

    testWidgets('comes before the first session, and Continue goes on to iOS '
        'and then into it, measured', (tester) async {
      final heart = await app(tester);
      await start(tester);
      expect(find.byType(HealthAskScreen), findsOneWidget);
      expect(await db.select(db.workouts).get(), isEmpty);
      expect(ios.asked, 0);

      ios.open = Completer<void>();
      await tester.tap(slab('Continue'));
      await tester.pump();
      expect(ios.asked, 1);
      // Its sheet is up over this one, which stays put.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(HealthAskScreen), findsOneWidget);
      ios.open!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(HealthAskScreen), findsNothing);
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(store.answer, HealthAnswer.asked);
      expect(made.single.calls, <String>['start']);
      heart.discard();
      await tester.pumpAndSettle();
    });

    for (final (String how, Future<void> Function(WidgetTester) leave)
        in <(String, Future<void> Function(WidgetTester))>[
          ('Not now', (tester) => tester.tap(slab('Not now'))),
          (
            'the back gesture',
            (tester) async => tester.binding.handlePopRoute(),
          ),
        ]) {
      testWidgets('$how goes into the session with no workout, and it is not '
          'asked again', (tester) async {
        await app(tester);
        await start(tester);
        await leave(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ActiveSessionScreen), findsOneWidget);
        expect(store.answer, HealthAnswer.notNow);
        expect(ios.asked, 0);
        expect(made, isEmpty);

        // Thrown away, and another started.
        await tester.tap(find.text('Discard session'));
        await tester.pumpAndSettle();
        await tester.tap(slab('Discard'));
        await tester.pumpAndSettle();
        await start(tester);
        expect(find.byType(HealthAskScreen), findsNothing);
        expect(find.byType(ActiveSessionScreen), findsOneWidget);
        expect(made, isEmpty);
      });
    }

    testWidgets('is never put where no workout can run, and the session '
        'opens', (tester) async {
      await app(tester, available: false);
      await start(tester);
      expect(find.byType(HealthAskScreen), findsNothing);
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(store.answer, HealthAnswer.unasked, reason: 'iOS may be updated');
    });

    testWidgets('is not put on the way back into an open session', (
      tester,
    ) async {
      await db
          .into(db.workouts)
          .insert(
            WorkoutsCompanion.insert(
              id: 'open',
              name: 'Push',
              startedAt: DateTime.now(),
            ),
          );
      await app(tester);
      await tester.tap(find.text('RESUME SESSION'));
      await tester.pumpAndSettle();
      expect(find.byType(HealthAskScreen), findsNothing);
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(made, isEmpty, reason: 'and no workout is started for it');
    });

    testWidgets('the practice set neither asks nor starts a workout; the '
        'first session after it asks', (tester) async {
      // Already past the question, so a workout would start if anything
      // here could start one.
      store.answer = HealthAnswer.asked;
      await app(tester, intro: InMemoryIntroStore());
      Finder onCard(String text) => find.descendant(
        of: find.byType(WalkthroughOverlay),
        matching: find.text(text),
      );
      await tester.tap(find.text(kWelcomeStart.toUpperCase()));
      await tester.pumpAndSettle();
      while (onCard(WalkthroughStep.logASet.line).evaluate().isEmpty) {
        await tester.tap(onCard(kWalkthroughNext));
        await tester.pumpAndSettle();
      }
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      await logSet(tester);
      await tester.pumpAndSettle();
      expect(find.byType(HealthAskScreen), findsNothing);
      expect(ios.asked, 0);
      expect(made, isEmpty);
      await tester.tap(onCard(kWalkthroughSkip));
      await tester.pumpAndSettle();
      expect(made, isEmpty);
    });

    testWidgets('a new lifter meets it after the walkthrough, on the way into '
        'their first session', (tester) async {
      await app(tester, intro: InMemoryIntroStore());
      await tester.tap(find.text(kWelcomeStart.toUpperCase()));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(WalkthroughOverlay),
          matching: find.text(kWalkthroughSkip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HealthAskScreen), findsNothing);
      await start(tester);
      expect(find.byType(HealthAskScreen), findsOneWidget);
    });

    test('two presses put it once', () async {
      final access = fakeHealth(store: store);
      final up = Completer<bool>();
      final first = access.askFirst(() => up.future);
      expect(
        await access.askFirst(() async => fail('put twice')),
        isFalse,
        reason: 'the second start is dropped',
      );
      up.complete(true);
      expect(await first, isTrue);
      expect(store.answer, HealthAnswer.notNow);
    });

    for (final phone in kTightPhones) {
      testWidgets('fits ${phone.name}', (tester) async {
        await pumpPhone(
          tester,
          HealthAskScreen(access: fakeHealth()),
          size: phone.size,
          text: phone.text,
        );
        await scrollThrough(tester);
        expect(slab('Continue').hitTestable(), findsOneWidget);
        expect(slab('Not now').hitTestable(), findsOneWidget);
      });
    }
  });

  group('Settings', () {
    Future<void> settings(
      WidgetTester tester,
      HealthAccess? health, {
      Size size = const Size(393, 852),
      double text = 1,
    }) => pumpPhone(
      tester,
      SettingsScreen(initial: const UnitPreferences(), health: health),
      size: size,
      text: text,
    );

    testWidgets('has no row on Android or below iOS 26', (tester) async {
      await settings(tester, null);
      expect(find.text('Apple Health'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await settings(tester, fakeHealth(available: false));
      expect(find.text('Apple Health'), findsNothing);
    });

    testWidgets('turns it on later for somebody who said not now', (
      tester,
    ) async {
      final ios = FakeWarmUp();
      final store = InMemoryHealthAnswer(HealthAnswer.notNow);
      await settings(tester, fakeHealth(warmUp: ios, store: store));
      expect(find.text('Off'), findsOneWidget);
      await bringIntoView(tester, find.text('Apple Health'));
      await tester.tap(find.text('Apple Health'));
      await tester.pumpAndSettle();
      await tester.tap(slab('Continue'));
      await tester.pumpAndSettle();
      expect(ios.asked, 1);
      expect(store.answer, HealthAnswer.asked);
      expect(find.byType(SheetPage), findsNothing);
      expect(find.text('Off'), findsNothing);

      // Asked once by iOS, there is nothing more to press, and the row does
      // not claim it is on.
      await tester.tap(find.text('Apple Health'));
      await tester.pumpAndSettle();
      expect(slab('Continue'), findsNothing);
      expect(find.textContaining('Privacy & Security'), findsOneWidget);
      expect(find.text('On'), findsNothing);
    });

    for (final phone in kTightPhones) {
      testWidgets('the sheet fits ${phone.name}', (tester) async {
        await settings(
          tester,
          fakeHealth(),
          size: phone.size,
          text: phone.text,
        );
        await bringIntoView(tester, find.text('Apple Health'));
        await tester.tap(find.text('Apple Health'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(slab('Continue'));
        expect(find.byType(SheetPage), findsOneWidget);
      });
    }
  });
}
