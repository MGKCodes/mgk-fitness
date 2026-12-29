/// **The Coach tab, in every state it has** (package S5 of 2.0.0).
///
/// The real tab in the real shell, with only its answers faked: who the
/// runner is, what they have bought, and what the coach says back. Read beside
/// `f-5-coach` from `direction_f.dart`, the picture this was built from.
///
/// The proposed change is worked out from the seeded week, so its day and its
/// figures move with the weekday these are drawn on.
///
/// Regenerate with:
///
///     flutter test test/plates/coach_tab.dart
library;

import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_plan_client.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_errors.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_store.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_off.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/chat_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

import 'fixture.dart';
import 'longest_words.dart';
import 'plate.dart';

/// Answers with whatever it is handed.
class _Says implements CoachChatClient {
  const _Says(this.answer);

  final Future<ChatTurn> Function(String message) answer;

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) => answer(message);
}

/// Looks [round] up, and then answers, or with no [reply] is still at it.
class _LooksUp extends _Says implements CoachLookupChatClient {
  _LooksUp(this.round, {this.reply})
    : super((_) async => throw UnimplementedError());

  final List<CoachLookup> round;
  final String? reply;

  @override
  Future<ChatTurn> chatWithLookups({
    required String brief,
    required List<ChatMessage> history,
    required String message,
    required DateTime askedAt,
    required LookupAnswerer answer,
    void Function(List<CoachLookup> round)? onLookUp,
  }) {
    onLookUp?.call(round);
    final said = reply;
    return said == null
        ? Completer<ChatTurn>().future
        : Future<ChatTurn>.value(ChatTurn(reply: said, lookedUp: round));
  }
}

/// Takes four kilometres off the longest run still to come this week.
class _EasesTheLongRun extends FakePlanClient {
  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async {
    final ahead = week.sessions
        .where((s) => s.kind.isRun && s.weekday >= DateTime.now().weekday)
        .toList();
    if (ahead.isEmpty) return null;
    final longest = ahead.reduce(
      (a, b) => a.distanceMeters >= b.distanceMeters ? a : b,
    );
    return TrainingWeek(
      skeletonIndex: week.skeletonIndex,
      sessions: <PlannedSession>[
        for (final s in week.sessions)
          identical(s, longest)
              ? PlannedSession(
                  weekday: s.weekday,
                  kind: s.kind,
                  distanceMeters: s.distanceMeters - 4000,
                )
              : s,
      ],
    );
  }
}

const String _question = 'My calf is still a bit sore. Should I do Sunday?';

const String _answer =
    'Yes, but shorter. Your easy pace has held steady all week, so I would '
    'cut the long run rather than skip it. '
    'If it hurts more than a little in the first ten minutes, turn round.';

const String _long =
    'Three things stand out, and the first matters most.\n\n'
    'Your easy runs have settled. A month ago the last kilometre was always '
    'the quickest, which usually means the first ones were too fast for the '
    'day. Now they are even from start to finish.\n\n'
    'Your long run is growing at a sensible rate. It went up by two '
    'kilometres, held for a week, and went up again. That pause is doing more '
    'for you than another two kilometres would have.\n\n'
    'What I would change is Thursday. You have run it the day after your '
    'hardest session three weeks in a row, and each time it was slower than '
    'you meant it to be. Move it to Friday, or make it a rest day and lose '
    'nothing.\n\n'
    'Do that for two weeks and then ask me again. If the easy runs still feel '
    'easy by then, there is room to add a little to the middle of the week '
    'without touching the long run at all.';

/// One run, which is all it takes for the coach to have something to say.
final List<RunSummary> _firstRun = plateLog().take(1).toList();

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> draw(
    WidgetTester tester,
    String name, {
    Size size = kPhone,
    CoachAccess access = CoachAccess.subscribed,
    FakeAuthRepository? auth,
    AiConsentStore? aiConsent,
    DisclaimerStore? disclaimer,
    Future<ChatTurn> Function(String message)? says,
    List<RunSummary>? runs,
    bool withCoach = true,
    bool canSell = true,
    CoachMemoryStore? memoryStore,
    bool openTab = true,
    double textScale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    final store = DriftPlanStore(db);
    await seedPlan(store);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      plateApp(
        db,
        store,
        runs ?? const <RunSummary>[],
        access: access,
        auth: auth,
        aiConsent: aiConsent,
        disclaimer: disclaimer,
        chatClient: says == null ? null : _Says(says),
        planClient: _EasesTheLongRun(),
        withCoach: withCoach,
        canSell: canSell,
        memoryStore: memoryStore,
      ),
      size: size,
      pixelRatio: 2,
      drive: (tester) async {
        await rest(tester);
        if (openTab) {
          await tester.tap(find.text('Coach'));
          await settle(tester);
        }
        await then?.call(tester);
      },
    );
    // What the shell started and is still waiting on.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> ask(WidgetTester tester, [String text = _question]) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    // No keyboard is drawn here, so none should be implied.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await settle(tester);
  }

  Future<ChatTurn> answers(String _) async => const ChatTurn(reply: _answer);

  // --- The conversation ------------------------------------------------------

  testWidgets('first opened, nothing said', (tester) async {
    await draw(tester, 'coach-tab-first');
  });

  testWidgets('first opened on the smallest phone', (tester) async {
    await draw(tester, 'coach-tab-first-small', size: kSmallPhone);
  });

  testWidgets('opened on something it noticed', (tester) async {
    await draw(tester, 'coach-tab-noticed', runs: _firstRun);
  });

  for (final (String suffix, Size size) in <(String, Size)>[
    ('', kPhone),
    ('-small', kSmallPhone),
    ('-large', kMaxPhone),
  ]) {
    testWidgets('a question and its answer$suffix', (tester) async {
      await draw(
        tester,
        'coach-tab-answer$suffix',
        size: size,
        says: answers,
        then: ask,
      );
    });

    testWidgets('a change to the week, offered$suffix', (tester) async {
      await draw(
        tester,
        'coach-tab-change$suffix',
        size: size,
        says: (message) async => ChatTurn(
          reply: _answer,
          intent: CoachIntent(kind: CoachIntent.adaptWeek, request: message),
        ),
        then: ask,
      );
    });
  }

  testWidgets('a change offered, small phone and text twice the size', (
    tester,
  ) async {
    await draw(
      tester,
      'coach-tab-change-small-text-2x',
      size: kSmallPhone,
      textScale: 2,
      says: (message) async => ChatTurn(
        reply: _answer,
        intent: CoachIntent(kind: CoachIntent.adaptWeek, request: message),
      ),
      then: ask,
    );
  });

  testWidgets('the change made', (tester) async {
    await draw(
      tester,
      'coach-tab-changed',
      says: (message) async => ChatTurn(
        reply: _answer,
        intent: CoachIntent(kind: CoachIntent.adaptWeek, request: message),
      ),
      then: (tester) async {
        await ask(tester);
        await tester.tap(find.text('Change it'));
        await settle(tester);
      },
    );
  });

  testWidgets('thinking', (tester) async {
    await draw(
      tester,
      'coach-tab-thinking',
      says: (_) => Completer<ChatTurn>().future,
      then: ask,
    );
  });

  // --- What it looked up -----------------------------------------------------

  // The conversation on its own, without the tabs under it, so its clock can be
  // held: the dates on these lines are the point of them.
  final oneRun = <CoachLookup>[DayLookup(DateTime(2026, 12, 21))];
  final several = <CoachLookup>[
    ...oneRun,
    RunsBetween(DateTime(2026, 12, 14), DateTime(2026, 12, 20)),
    const WeekLookup(5),
  ];
  final everything = <CoachLookup>[...several, const RecordsLookup()];
  for (final (
        String name,
        List<CoachLookup> round,
        String? reply,
        Size size,
        double textScale,
      )
      in <(String, List<CoachLookup>, String?, Size, double)>[
        ('coach-tab-looking', oneRun, null, kPhone, 1),
        ('coach-tab-looking-small', several, null, kSmallPhone, 1),
        ('coach-tab-looking-text-1-5x', several, null, kPhone, 1.5),
        ('coach-tab-looking-small-text-1-5x', several, null, kSmallPhone, 1.5),
        ('coach-tab-looked', several.take(2).toList(), _answer, kPhone, 1),
        ('coach-tab-looked-small', everything, _answer, kSmallPhone, 1),
        ('coach-tab-looked-text-1-5x', everything, _answer, kPhone, 1.5),
        (
          'coach-tab-looked-small-text-1-5x',
          everything,
          _answer,
          kSmallPhone,
          1.5,
        ),
      ]) {
    testWidgets(name, (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final chat = ChatController(
        client: _LooksUp(round, reply: reply),
        brief: (_) async => '',
        lookUp: (_, _) async => const LookupAnswer(''),
        now: () => DateTime(2026, 12, 23, 9),
      );
      addTearDown(chat.dispose);
      await plate(
        tester,
        name,
        CoachConversation(controller: chat),
        size: size,
        pixelRatio: 2,
        drive: (tester) =>
            ask(tester, 'How did Monday compare with the week before?'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // --- The check-in ----------------------------------------------------------

  const weekly =
      'You kept the week going, and the long run went out calmly. The session '
      'in the middle was cut short, which does not undo anything. Watch how '
      'your legs feel before the next hard day.';
  for (final (
        String name,
        String says,
        bool offers,
        Size size,
        double textScale,
      )
      in <(String, String, bool, Size, double)>[
        ('', weekly, false, kPhone, 1),
        ('-change', weekly, true, kPhone, 1),
        ('-change-small', weekly, true, kSmallPhone, 1),
        ('-longest', longestCheckIn, true, kPhone, 1),
        ('-longest-small', longestCheckIn, true, kSmallPhone, 1),
        ('-longest-small-text-1-5x', longestCheckIn, true, kSmallPhone, 1.5),
        ('-longest-large', longestCheckIn, true, kMaxPhone, 1),
        ('-longest-small-foot', longestCheckIn, true, kSmallPhone, 1.5),
      ]) {
    testWidgets('the check-in$name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final chat = ChatController(
        client: _Says(answers),
        brief: (_) async => '',
        now: () => DateTime(2026, 12, 21, 9),
      );
      addTearDown(chat.dispose);
      await plate(
        tester,
        'coach-tab-check-in$name',
        CoachConversation(
          controller: chat,
          checkIn: says,
          onAdjust: offers ? () {} : null,
        ),
        size: size,
        pixelRatio: 2,
        drive: (tester) async {
          await rest(tester);
          if (name.endsWith('-foot')) {
            await Scrollable.ensureVisible(
              tester.element(find.text('Adjust this week')),
              alignment: 0.7,
            );
            await settle(tester);
          }
        },
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('a long answer, part way down', (tester) async {
    await draw(
      tester,
      'coach-tab-long',
      says: (_) async => const ChatTurn(reply: _long),
      then: (tester) async {
        await ask(tester, 'How has my training been going?');
        await tester.drag(
          find.textContaining('Three things'),
          const Offset(0, 180),
        );
        await settle(tester);
      },
    );
  });

  testWidgets('with the keyboard up', (tester) async {
    await draw(
      tester,
      'coach-tab-keyboard',
      says: answers,
      then: (tester) async {
        await ask(tester);
        await tester.enterText(find.byType(TextField), 'What about Tuesday');
        // The keyboard's own room, left empty: it is the phone's to draw.
        tester.view.viewInsets = FakeViewPadding(
          bottom: 336 * tester.view.devicePixelRatio,
        );
        await settle(tester);
      },
    );
  });

  // --- When it cannot answer -------------------------------------------------

  testWidgets('no connection', (tester) async {
    await draw(
      tester,
      'coach-tab-offline',
      // What `CoachService` throws when a request cannot leave the phone. It
      // has no words of its own for that yet, so the tab cannot either.
      says: (_) async => throw const CoachException(
        'The coach hit a problem. Please try again.',
      ),
      then: ask,
    );
  });

  testWidgets('a refusal in the server\'s words', (tester) async {
    await draw(
      tester,
      'coach-tab-error',
      says: (_) async =>
          throw const CoachException('Please sign in again to use the coach.'),
      then: ask,
    );
  });

  testWidgets('refused for a permission this phone has', (tester) async {
    await draw(
      tester,
      'coach-tab-refused-small',
      size: kSmallPhone,
      says: (_) async => throw const CoachConsentRequiredException(),
      then: (tester) async {
        await ask(tester);
        await tester.tap(find.text(CoachOff.action));
        await settle(tester);
      },
    );
  });

  testWidgets('the allowance used up', (tester) async {
    await draw(
      tester,
      'coach-tab-limit',
      says: (_) async => throw const CoachLimitException(
        scope: 'daily_spend',
        retryAfterSeconds: 7 * 3600,
        spendCapped: true,
      ),
      then: ask,
    );
  });

  testWidgets('no coach in the build', (tester) async {
    await draw(tester, 'coach-tab-unavailable', withCoach: false);
  });

  // --- Before it may ---------------------------------------------------------

  testWidgets('the permission not yet given', (tester) async {
    await draw(
      tester,
      'coach-tab-consent',
      aiConsent: InMemoryAiConsentStore(),
      disclaimer: InMemoryDisclaimerStore(),
    );
  });

  testWidgets('and the step that asks for it', (tester) async {
    await draw(
      tester,
      'coach-tab-consent-asked',
      aiConsent: InMemoryAiConsentStore(),
      disclaimer: InMemoryDisclaimerStore(),
      then: (tester) async {
        await tester.tap(find.text(CoachOff.action));
        await settle(tester);
      },
    );
  });

  testWidgets('the disclaimer not yet read', (tester) async {
    await draw(
      tester,
      'coach-tab-disclaimer',
      disclaimer: InMemoryDisclaimerStore(),
    );
  });

  testWidgets('no subscription', (tester) async {
    await draw(tester, 'coach-tab-door', access: CoachAccess.free);
  });

  testWidgets('no subscription, and no account', (tester) async {
    await draw(
      tester,
      'coach-tab-door-signed-out',
      size: kSmallPhone,
      access: CoachAccess.free,
      auth: FakeAuthRepository(),
    );
  });

  testWidgets('no subscription, and nothing to buy one with', (tester) async {
    await draw(
      tester,
      'coach-tab-door-no-shop',
      access: CoachAccess.free,
      canSell: false,
    );
  });

  // --- Around it -------------------------------------------------------------

  testWidgets('a reply being reported', (tester) async {
    await draw(
      tester,
      'coach-tab-report',
      says: answers,
      then: (tester) async {
        await ask(tester);
        await tester.longPress(find.text(_answer));
        await settle(tester);
        await tester.tap(find.text('Wrong or misleading'));
        await settle(tester);
      },
    );
  });

  testWidgets('earlier conversations', (tester) async {
    await draw(
      tester,
      'coach-tab-history',
      says: answers,
      then: (tester) async {
        await ask(tester);
        await tester.tap(find.byTooltip('Previous conversations'));
        await settle(tester);
      },
    );
  });

  /// Two conversations that ended days ago.
  Future<CoachMemoryStore> remembered() async {
    final store = InMemoryCoachMemoryStore();
    for (final (String id, int days, String said, String back)
        in <(String, int, String, String)>[
          ('older', 9, 'Can I run the day after a long run?', _long),
          ('newer', 3, _question, _answer),
        ]) {
      final at = DateTime.now().subtract(Duration(days: days));
      await store.appendTurn(
        conversationId: id,
        role: CoachRole.user,
        text: said,
        at: at,
      );
      await store.appendTurn(
        conversationId: id,
        role: CoachRole.assistant,
        text: back,
        at: at.add(const Duration(minutes: 1)),
      );
    }
    return store;
  }

  testWidgets('earlier conversations, with some to read', (tester) async {
    await draw(
      tester,
      'coach-tab-history-list',
      memoryStore: await remembered(),
      then: (tester) async {
        await tester.tap(find.byTooltip('Previous conversations'));
        await settle(tester);
      },
    );
  });

  testWidgets('and one of them read back', (tester) async {
    await draw(
      tester,
      'coach-tab-history-read',
      memoryStore: await remembered(),
      then: (tester) async {
        await tester.tap(find.byTooltip('Previous conversations'));
        await settle(tester);
        await tester.tap(find.text(_question));
        await settle(tester);
      },
    );
  });

  testWidgets('something new, seen from Today', (tester) async {
    await draw(tester, 'coach-tab-unread', runs: _firstRun, openTab: false);
  });
}
