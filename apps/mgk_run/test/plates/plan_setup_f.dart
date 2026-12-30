/// **Setting a plan up, in the look of 2.0.0** (package S8): the question it
/// opens on, the conversation that shows each answer as it is understood, the
/// summary, the sheet behind each of its lines, and the plan arriving.
///
/// Takes the place of `arrival.dart`'s `plan-shape`, `plan-intake`,
/// `plan-confirm`, `plan-reveal`, `plan-near-race-confirm` and
/// `plan-near-race`, which are still drawn for the board. Main states are drawn
/// on the narrowest and widest phone, with large text, and on its side too.
///
/// **None of these is a store picture**, and none has a price in it.
///
/// Regenerate with:
///
///     flutter test test/plates/plan_setup_f.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_errors.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_conversation.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_build_step.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/shape_question.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/onboarding_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_answers.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_reveal_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_summary_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/shape_question_screen.dart';
import 'package:mgk_units/mgk_units.dart';

import '../coaching/support/plan_setup.dart' show ScriptedCoach;
import 'arrival_f.dart' show kSideways, notchAtBothSides, raiseKeyboard;
import 'fixture.dart';
import 'plate.dart';

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('', kPhone, 1),
  ('-320', kSmallPhone, 1),
  ('-320-large', kSmallPhone, 1.5),
  ('-large', kPhone, 1.5),
  ('-430', kMaxPhone, 1),
  ('-sideways', kSideways, 1),
];

final DateTime _now = DateTime(2026, 10, 20, 9);
final DateTime _race = DateTime(2027, 1, 24);

/// What is said and what is heard, a turn at a time.
typedef _Turn = ({String says, IntakeSlots heard, String reply});

const String _greeting =
    "Hi Sam. Let's get you ready for it. Which race is it, and when?";

final List<_Turn> _raceTalk = <_Turn>[
  (
    says: 'The half marathon on 24 January',
    heard: IntakeSlots(goalDistanceMeters: 21097.5, eventDate: _race),
    reply:
        'A January half is a good one to build for. How far do you run in a '
        'typical week at the moment?',
  ),
  (
    says: 'About 32k, give or take',
    heard: const IntakeSlots(currentWeeklyMeters: 32000),
    reply: "And what's the longest run you've done in the last few weeks?",
  ),
  (
    says: '14k a couple of Sundays ago',
    heard: const IntakeSlots(longestRecentMeters: 14000),
    reply:
        'That is a solid start. How many days a week do you want to run, and '
        'which ones suit you?',
  ),
  (
    says:
        'Four. Tuesday, Thursday, Saturday and Sunday. My left calf gets '
        'tight on hills',
    heard: const IntakeSlots(
      daysPerWeek: 4,
      availableWeekdays: <int>{2, 4, 6, 7},
      injuryNotes: 'Left calf gets tight on hills',
    ),
    reply:
        'Noted, we will go easy on the hills. Last one: a recent race or a hard '
        'run you timed. How far, and how long did it take?',
  ),
  (
    says: '5k in 23:40',
    heard: const IntakeSlots(
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: Duration(minutes: 23, seconds: 40),
    ),
    reply:
        "That's everything I need. Have a look over the details on the next "
        'screen and change anything I got wrong.',
  ),
];

IntakeSlots get _halfInJanuary => _raceTalk.fold(
  const IntakeSlots(shape: PlanShape.block),
  (slots, turn) => slots.merge(turn.heard),
);

const IntakeSlots _routine = IntakeSlots(
  shape: PlanShape.rhythm,
  commitments: <PlanCommitment>[
    PlanCommitment(
      weekday: 6,
      label: 'parkrun',
      distanceMeters: 5000,
      timed: true,
    ),
    PlanCommitment(weekday: 2, label: 'Run club'),
  ],
  currentWeeklyMeters: 20000,
  longestRecentMeters: 8000,
  daysPerWeek: 3,
  availableWeekdays: <int>{2, 4, 6},
);

IntakeSlots _with({DateTime? race, double? weekly}) => _halfInJanuary.merge(
  IntakeSlots(eventDate: race, currentWeeklyMeters: weekly),
);

/// Never answers, so it is still thinking.
class _Hung implements CoachClient {
  @override
  Future<IntakeTurn> intake({
    required IntakeSlots slots,
    required List<IntakeMessage> history,
  }) => Completer<IntakeTurn>().future;
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double textScale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    // A week starts where the phone says it does.
    tester.platformDispatcher.localeTestValue = const Locale('en', 'GB');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      'setup-f-$name',
      screen,
      size: size,
      pixelRatio: 2,
      drive: (tester) async {
        if (size == kSideways) notchAtBothSides(tester);
        await settle(tester);
        await then?.call(tester);
        await settle(tester);
      },
    );
  }

  /// One plate, at 393 or at every size.
  void at(
    String name,
    Widget Function() screen, {
    bool every = false,
    Future<void> Function(WidgetTester tester, Size size)? then,
  }) {
    for (final (String tag, Size size, double text)
        in every ? _sizes : _sizes.take(1)) {
      testWidgets('$name$tag', (tester) async {
        await draw(
          tester,
          '$name$tag',
          screen(),
          size: size,
          textScale: text,
          then: then == null ? null : (tester) => then(tester, size),
        );
      });
    }
  }

  // --- The conversation ------------------------------------------------------

  late ScriptedCoach coach;
  late OnboardingController controller;

  Widget talk(
    List<_Turn> turns, {
    String greeting = _greeting,
    PlanShape shape = PlanShape.block,
    CoachClient? client,
    int turnCap = 12,
    List<String?> asking = const <String?>[],
  }) {
    coach = ScriptedCoach(
      <IntakeSlots>[const IntakeSlots(), for (final t in turns) t.heard],
      replies: <String>[greeting, for (final t in turns) t.reply],
      asking: asking,
    );
    controller = OnboardingController(
      coach: client ?? coach,
      now: () => _now,
      turnCap: turnCap,
      initialSlots: IntakeSlots(shape: shape),
    );
    return OnboardingScreen(
      controller: controller,
      now: () => _now,
      opening: (
        question: shapeQuestion(name: 'Sam'),
        answer: shapeOptions.firstWhere((o) => o.shape == shape).label,
      ),
      onExit: () {},
      onReview: () {},
    );
  }

  Future<void> say(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField).first, words);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
  }

  Future<void> tellAll(WidgetTester tester, List<_Turn> turns) async {
    for (final turn in turns) {
      await say(tester, turn.says);
    }
  }

  at(
    'shape',
    () => ShapeQuestionScreen(name: 'Sam', onChosen: (_) {}, onBack: () {}),
    every: true,
  );
  at('first-question', () => talk(_raceTalk));
  at('thinking', () => talk(_raceTalk, client: _Hung()));
  for (int n = 1; n <= _raceTalk.length; n++) {
    at(
      'heard-$n',
      () => talk(_raceTalk),
      // The third asks the longest question of them.
      every: n == 1 || n == 3,
      then: (tester, _) => tellAll(tester, _raceTalk.take(n).toList()),
    );
  }
  // --- Answers to tap, under the question the coach says it asked ------------

  // The coach reads back what was tapped, as it would the same words typed.
  final List<_Turn> picked = <_Turn>[
    (
      says: 'A half marathon',
      heard: const IntakeSlots(goalDistanceMeters: 21097.5),
      reply: 'A half is a good distance to train for. What day is the race?',
    ),
    (
      says: 'Sunday 24 January 2027',
      heard: IntakeSlots(eventDate: _race),
      reply:
          'Thirteen weeks is plenty. Which days of the week do you want to '
          'run?',
    ),
    (
      says: 'Tuesday, Thursday, Saturday and Sunday',
      heard: const IntakeSlots(
        daysPerWeek: 4,
        availableWeekdays: <int>{2, 4, 6, 7},
      ),
      reply: 'Four days it is. How far do you run in a typical week now?',
    ),
  ];
  const List<String?> asks = <String?>[
    'goal',
    'event_date',
    'days_per_week',
    'weekly_volume',
  ];
  Widget tapped() => talk(
    picked,
    greeting: "Let's get you ready for it. What distance is the race?",
    asking: asks,
  );
  Future<void> tapDays(WidgetTester tester) async {
    for (final String day in <String>['Tue', 'Thu', 'Sat', 'Sun']) {
      await tester.tap(find.text(day));
      await settle(tester);
    }
  }

  at('ready-goal', tapped, every: true);
  at(
    'ready-race',
    tapped,
    then: (tester, _) async {
      await tester.tap(find.text('Half'));
      await settle(tester);
    },
  );
  at(
    'ready-days',
    tapped,
    every: true,
    then: (tester, _) async {
      await tester.tap(find.text('Half'));
      await settle(tester);
      unawaited(
        controller.pick(
          PlanAnswer.race,
          picked[1].says,
          (s) => withAnswer(s, PlanAnswer.race, IntakeSlots(eventDate: _race)),
        ),
      );
      await settle(tester);
      await tapDays(tester);
    },
  );
  at(
    'ready-days-sent',
    tapped,
    then: (tester, _) async {
      await tester.tap(find.text('Half'));
      await settle(tester);
      unawaited(
        controller.pick(
          PlanAnswer.race,
          picked[1].says,
          (s) => withAnswer(s, PlanAnswer.race, IntakeSlots(eventDate: _race)),
        ),
      );
      await settle(tester);
      await tapDays(tester);
      await tester.tap(find.text('Use these 4 days'));
      await settle(tester);
    },
  );

  at(
    'heard-typing',
    () => talk(_raceTalk),
    every: true,
    then: (tester, size) async {
      await tellAll(tester, _raceTalk.take(1).toList());
      await tester.tap(find.byType(TextField), warnIfMissed: false);
      if (size != kSideways) {
        raiseKeyboard(tester, size);
      } else {
        tester.view.viewInsets = FakeViewPadding(
          bottom: 200 * tester.view.devicePixelRatio,
        );
      }
      await settle(tester);
      await say(tester, _raceTalk[1].says);
      // Where there is not the room for both, the page lets the keyboard go.
      final field = tester.widget<EditableText>(find.byType(EditableText));
      if (!field.focusNode.hasFocus) {
        tester.view
          ..resetViewInsets()
          ..padding = FakeViewPadding(
            left: tester.view.viewPadding.left,
            top: tester.view.viewPadding.top,
            right: tester.view.viewPadding.right,
            bottom: tester.view.viewPadding.bottom,
          );
      }
    },
  );
  final List<_Turn> asking = <_Turn>[
    _raceTalk.first,
    (
      says: 'What counts as a typical week?',
      heard: const IntakeSlots(),
      reply:
          'Think of the last month: add up a week that was neither your best '
          'nor your worst. Roughly how far was it?',
    ),
  ];
  at(
    'not-understood',
    () => talk(asking),
    then: (tester, _) => tellAll(tester, asking),
  );
  at(
    'corrected',
    () => talk(_raceTalk),
    then: (tester, _) async {
      await tellAll(tester, _raceTalk.take(2).toList());
      controller.correct(
        PlanAnswer.weekly,
        (s) => withAnswer(
          s,
          PlanAnswer.weekly,
          const IntakeSlots(currentWeeklyMeters: 35000),
        ),
      );
    },
  );
  final List<_Turn> near = <_Turn>[
    (
      says: 'A 10k on 15 November',
      heard: IntakeSlots(
        goalDistanceMeters: 10000,
        eventDate: DateTime(2026, 11, 15),
      ),
      reply: 'How far do you run in a typical week at the moment?',
    ),
  ];
  at(
    'heard-near-race',
    () => talk(near),
    every: true,
    then: (tester, _) => tellAll(tester, near),
  );
  at(
    'heard-race-out',
    () => talk(near),
    then: (tester, _) async {
      await tellAll(tester, near);
      controller.removeRace();
    },
  );
  final List<_Turn> weekly = <_Turn>[
    (
      says: 'parkrun every Saturday and run club on a Tuesday',
      heard: IntakeSlots(commitments: _routine.commitments),
      reply:
          'We will build the week around those. How far do you run in a typical '
          'week?',
    ),
  ];
  at(
    'heard-routine',
    () => talk(
      weekly,
      shape: PlanShape.rhythm,
      greeting: 'Hi Sam. What do you already do every week?',
    ),
    then: (tester, _) => tellAll(tester, weekly),
  );
  at(
    'out-of-questions',
    () => talk(asking, turnCap: 2),
    then: (tester, _) => tellAll(tester, asking),
  );
  for (final (String name, Object error) in <(String, Object)>[
    (
      'no-answer',
      const CoachException('The coach could not be reached. Try again.'),
    ),
    ('not-subscribed', const CoachNotEntitledException()),
    (
      'used-up',
      const CoachLimitException(
        scope: 'day',
        retryAfterSeconds: 36000,
        spendCapped: false,
      ),
    ),
  ]) {
    at(
      name,
      () => talk(_raceTalk),
      then: (tester, _) async {
        await tellAll(tester, _raceTalk.take(1).toList());
        coach.fails = error;
        await say(tester, _raceTalk[1].says);
      },
    );
  }

  // --- The summary, and what each of its lines opens -------------------------

  Widget summary(
    IntakeSlots slots, {
    UnitSystem unit = UnitSystem.metric,
    bool raceOut = false,
  }) {
    controller = OnboardingController(
      coach: ScriptedCoach(const <IntakeSlots>[]),
      now: () => _now,
      initialSlots: slots,
    );
    if (raceOut) controller.removeRace();
    return PlanSummaryScreen(
      controller: controller,
      now: () => _now,
      unit: unit,
      onBack: () {},
      onBuild: (_) {},
    );
  }

  at('summary', () => summary(_halfInJanuary), every: true);
  at(
    'summary-foot',
    () => summary(_halfInJanuary),
    every: true,
    then: (tester, _) =>
        tester.drag(find.byType(Scrollable).first, const Offset(0, -3000)),
  );
  at('summary-miles', () => summary(_halfInJanuary, unit: UnitSystem.imperial));
  at('summary-routine', () => summary(_routine));
  at(
    'summary-distance',
    () => summary(asShape(_halfInJanuary, PlanShape.horizon)),
  );
  at('summary-record', () => summary(const IntakeSlots(shape: PlanShape.log)));
  at(
    'summary-missing',
    () => summary(
      IntakeSlots(
        shape: PlanShape.block,
        goalDistanceMeters: 21097.5,
        eventDate: _race,
        daysPerWeek: 4,
      ),
    ),
    every: true,
  );
  at('summary-wrong', () => summary(_with(weekly: 9000)));
  at(
    'summary-all-wrong',
    () => summary(
      IntakeSlots(
        shape: PlanShape.block,
        goalDistanceMeters: 400,
        eventDate: DateTime(2026, 10, 1),
        currentWeeklyMeters: 2000,
        longestRecentMeters: 90000,
        daysPerWeek: 5,
        availableWeekdays: const <int>{2, 4},
        timeTrialDistanceMeters: 5000,
        timeTrialDuration: const Duration(minutes: 5),
      ),
      unit: UnitSystem.imperial,
    ),
    every: true,
  );
  at(
    'summary-near-race',
    () => summary(_with(race: DateTime(2026, 11, 15))),
    every: true,
  );
  at(
    'summary-race-out',
    () => summary(_with(race: DateTime(2026, 11, 15)), raceOut: true),
  );
  at(
    'summary-far-race',
    () => summary(_with(race: DateTime(2027, 7, 18))),
    every: true,
  );

  void fix(
    String name,
    PlanAnswer answer,
    IntakeSlots slots, {
    bool every = false,
    bool typing = false,
    Future<void> Function(WidgetTester tester)? then,
  }) => at(
    'fix-$name',
    () => summary(slots),
    every: every,
    then: (tester, size) async {
      final line = find.text(answer.label).first;
      await tester.ensureVisible(line);
      await settle(tester);
      await tester.tap(line);
      await settle(tester);
      await then?.call(tester);
      if (typing && size != kSideways) raiseKeyboard(tester, size);
      if (typing && size == kSideways) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: 200 * tester.view.devicePixelRatio,
        );
      }
    },
  );

  fix('kind', PlanAnswer.kind, _halfInJanuary, every: true);
  fix('goal', PlanAnswer.goal, _halfInJanuary, every: true);
  fix('race', PlanAnswer.race, _halfInJanuary, every: true);
  fix(
    'race-years',
    PlanAnswer.race,
    _halfInJanuary,
    then: (tester) => tester.tap(find.text('January 2027')),
  );
  fix('weekly', PlanAnswer.weekly, _halfInJanuary, every: true, typing: true);
  fix(
    'weekly-refused',
    PlanAnswer.weekly,
    _halfInJanuary,
    typing: true,
    then: (tester) => tester.enterText(find.byType(TextField), '2'),
  );
  fix('longest', PlanAnswer.longest, _halfInJanuary, typing: true);
  fix(
    'longest-refused',
    PlanAnswer.longest,
    _halfInJanuary,
    typing: true,
    then: (tester) => tester.enterText(find.byType(TextField), '40'),
  );
  fix('days', PlanAnswer.days, _halfInJanuary, every: true);
  fix(
    'days-refused',
    PlanAnswer.days,
    _halfInJanuary,
    then: (tester) => tester.tap(find.text('5')),
  );
  fix(
    'recent-race',
    PlanAnswer.recentRace,
    _halfInJanuary,
    every: true,
    typing: true,
  );
  fix(
    'injuries',
    PlanAnswer.injuries,
    _halfInJanuary,
    every: true,
    typing: true,
  );
  fix('routine', PlanAnswer.routine, _routine);
  fix(
    'routine-run',
    PlanAnswer.routine,
    _routine,
    every: true,
    then: (tester) => tester.tap(find.text('parkrun, Saturdays, 5 km, timed')),
  );
  fix(
    'routine-new',
    PlanAnswer.routine,
    _routine,
    then: (tester) => tester.tap(find.text('Add another')),
  );

  // --- The plan arriving -----------------------------------------------------

  StoredPlan planOf(IntakeSlots slots) {
    final RunnerProfile profile = profileFrom(slots);
    return StoredPlan(
      id: 'plan',
      profile: profile,
      skeleton: buildSkeleton(profile, now: _now),
      startDate: comingMondayFrom(_now),
    );
  }

  Widget reveal(
    Future<StoredPlan> Function() build, {
    PlanBuildStep? finished,
    bool counted = false,
  }) => PlanRevealScreen(
    build: build,
    progress: counted ? ValueNotifier<PlanBuildStep?>(finished) : null,
    now: () => _now,
    onDone: (_) {},
    onChangeDetails: () {},
  );

  // The wait, with the outline made and the first week under way.
  at(
    'building',
    () => reveal(
      () => Completer<StoredPlan>().future,
      finished: PlanBuildStep.outline,
      counted: true,
    ),
    every: true,
  );
  at('plan', () => reveal(() async => planOf(_halfInJanuary)), every: true);
  at(
    'plan-far',
    () => reveal(() async => planOf(_with(race: DateTime(2027, 7, 18)))),
    every: true,
  );
  at('plan-routine', () => reveal(() async => planOf(_routine)));
  at(
    'build-failed',
    () => reveal(() async => throw const PlanStoreException('no room')),
    every: true,
  );
  at(
    'build-too-close',
    () => reveal(
      () async => throw PlanRejectedException(const <Violation>[
        Violation('race_day_outside_final_week', 'race day falls in week 3'),
      ]),
    ),
  );
  at(
    'build-refused',
    () => reveal(
      () async => throw PlanRejectedException(const <Violation>[
        Violation('volume_ramp', 'week 4 ramps'),
      ]),
    ),
  );
}
