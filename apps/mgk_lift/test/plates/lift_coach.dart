/// The real Coach tab and the coach's own screens (piece L6 of
/// docs/lift-3.0.0.md).
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_coach.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_memory_screen.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';

import '../support/shell_tabs.dart';
import 'plate.dart';

/// The wall clock: a question sent while a plate is drawn is dated by it.
final DateTime _now = DateTime.now();

CoachTurn _turn(
  int i,
  String body, {
  List<String> suggestions = const <String>[],
  CoachAsk? ask,
}) => CoachTurn(
  id: 't$i',
  body: body,
  fromCoach: i.isOdd,
  at: _now,
  suggestions: suggestions,
  ask: ask,
);

const String _sore =
    'My shoulder is sore on shoulder press. What can I do instead?';
const String _swap =
    'Swap it for a landmine press for two weeks. It loads the shoulder at an '
    'easier angle and keeps the pressing in your week. If it hurts at rest, '
    'get it looked at.';

final List<CoachTurn> _several = <CoachTurn>[
  _turn(0, 'How was my bench today?'),
  _turn(
    1,
    'Bench press went up. 62.5 kg for 8, 8 and 7. One more rep on the last '
    'set and it moves to 65.',
  ),
  _turn(2, _sore),
  _turn(3, _swap),
];

final List<CoachConversationSummary> _past = <CoachConversationSummary>[
  for (final (int days, int turns, String opening)
      in const <(int, int, String)>[
        (
          1,
          6,
          'Why has my bench stalled? Six sessions at 85 and no more reps.',
        ),
        (3, 4, 'My left shoulder is sore on pressing. Can we work around it?'),
        (5, 1, 'How many days should I train?'),
        (12, 8, 'I am travelling for two weeks with a hotel gym. What now?'),
      ])
    CoachConversationSummary(
      id: 'lift:$days',
      startedAt: _now.subtract(Duration(days: days, minutes: 10)),
      lastTurnAt: _now.subtract(Duration(days: days)),
      turns: turns,
      opening: opening,
    ),
];

final Session _open = Session(
  id: 'open',
  name: 'Push',
  startedAt: _now.subtract(const Duration(minutes: 20)),
  exercises: const <SessionExercise>[
    SessionExercise(
      id: 'e',
      name: 'Barbell Bench Press',
      orderIndex: 0,
      sets: <SessionSet>[
        SessionSet(
          id: 's1',
          setNumber: 1,
          reps: 8,
          weightKg: 62.5,
          isCompleted: true,
        ),
        SessionSet(id: 's2', setNumber: 2, reps: 8, weightKg: 62.5),
      ],
    ),
  ],
);

/// Never answers.
class _Thinking implements CoachService {
  @override
  Future<String> ask(String message, {required String conversationId}) =>
      Completer<String>().future;
}

LiftShell _shell({
  List<CoachTurn>? turns,
  CoachService? coach,
  AiConsentStore? consent,
  LiftTab tab = LiftTab.coach,
  Session? open,
}) => LiftShell(
  recorder: InMemorySessionRecorder(open),
  history: FakeHistory(sampleLog(_now)),
  coach: coach ?? FakeCoach(),
  transcript: FakeCoachTranscript(
    turns: turns,
    empty: turns == null,
    past: _past,
  ),
  auth: FakeAuth(
    account: const Account(id: 'u', email: 'lifter@example.com'),
  ),
  isEntitled: true,
  aiConsent: consent,
  initialTab: tab,
);

/// Not pumpAndSettle: the coach's orb never stops breathing.
Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Send'));
  await _settled(tester);
}

void main() {
  void draw(
    String name,
    Widget Function() shell, {
    Size size = kPhone,
    double scale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) => testWidgets(name, (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      shell(),
      size: size,
      drive: (tester) async {
        await _settled(tester);
        await then?.call(tester);
        await _settled(tester);
      },
    );
  });

  Future<void> keyboard(WidgetTester tester) async {
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
  }

  Future<void> overSession(WidgetTester tester) async {
    await tester.tap(find.text('RESUME SESSION'));
    await _settled(tester);
    await tester.tap(find.byTooltip('Ask the coach'));
  }

  draw('coach-1-conversation', () => _shell(turns: _several));
  draw('coach-2-empty', _shell);
  draw(
    'coach-3-suggestions',
    () => _shell(
      turns: <CoachTurn>[
        ..._several.take(3),
        _turn(
          3,
          'Two ways round it, and both keep the pressing in your week. Which '
          'do you have?',
          suggestions: const <String>[
            'A landmine or a corner for the bar',
            'Dumbbells and a bench that inclines',
            'Neither of those',
          ],
        ),
      ],
    ),
  );
  draw(
    'coach-4-waiting',
    () => _shell(turns: _several.take(2).toList(), coach: _Thinking()),
    then: (tester) => _send(tester, _sore),
  );
  draw(
    'coach-5-failed',
    () => _shell(
      turns: _several.take(2).toList(),
      coach: FakeCoach(failWith: CoachFailure.unavailable),
    ),
    then: (tester) => _send(tester, _sore),
  );
  draw(
    'coach-6-keyboard',
    () => _shell(turns: _several),
    then: (tester) async {
      await keyboard(tester);
      await tester.enterText(
        find.byType(TextField),
        'I have a landmine. How heavy should I start, and for how many reps?',
      );
    },
  );
  draw(
    'coach-7-sheet',
    () => _shell(turns: _several, tab: LiftTab.today, open: _open),
    then: overSession,
  );
  draw(
    'coach-8-past',
    () => _shell(turns: _several),
    then: (tester) => tester.tap(find.byTooltip('Previous conversations')),
  );
  draw(
    'coach-9-past-one',
    () => _shell(turns: _several),
    then: (tester) async {
      await tester.tap(find.byTooltip('Previous conversations'));
      await _settled(tester);
      await tester.tap(find.textContaining('My left shoulder'));
    },
  );
  draw(
    'coach-10-remembers',
    () => CoachMemoryScreen(
      store: FakeCoachMemory(
        memory: CoachMemory(
          summary:
              'Trains four days a week, usually evenings. Left shoulder '
              'complains on overhead work, so presses go to a neutral grip. '
              'Has tried and given up on early mornings.',
          updatedAt: _now.subtract(const Duration(days: 2)),
        ),
      ),
    ),
  );
  draw(
    'coach-11-consent',
    () => _shell(consent: InMemoryAiConsentStore()),
    then: (tester) => tester.tap(coachDoorButton()),
  );
  draw('coach-12-small', () => _shell(turns: _several), size: kSmallPhone);
  draw('coach-13-small-empty', _shell, size: kSmallPhone);
  draw(
    'coach-14-small-large-text',
    () => _shell(turns: _several),
    size: kSmallPhone,
    scale: 2,
  );
  draw(
    'coach-15-wheel',
    () => _shell(
      turns: <CoachTurn>[
        _turn(
          1,
          'What do you weigh? It sets where the weights start.',
          ask: CoachAsk.weightKg,
        ),
      ],
    ),
  );
  draw(
    'coach-16-consent-small-large-text',
    () => _shell(consent: InMemoryAiConsentStore()),
    size: kSmallPhone,
    scale: 2,
    then: (tester) async {
      await tester.ensureVisible(coachDoorButton());
      await _settled(tester);
      await tester.tap(coachDoorButton());
    },
  );
}
