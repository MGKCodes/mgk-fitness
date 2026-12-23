import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_repository.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_service.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup_answers.dart';
import 'package:mgk_run/src/features/coaching/presentation/chat_controller.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A whole turn, from the runner's question to the answer, against a server
/// that behaves as `supabase/functions/coach/README.md` says ("Lookups").
///
/// The real `ChatController` and the real `CoachService`. Only the function at
/// the far end is a stand-in, and every body it was sent is kept.
typedef Reply = FutureOr<Object?> Function();

class _Server implements FunctionsClient {
  _Server(this.replies);

  final List<Reply> replies;
  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) {
      return super.noSuchMethod(invocation);
    }
    // Through JSON, so what is compared is what goes down the wire.
    bodies.add(
      jsonDecode(jsonEncode(invocation.namedArguments[#body]))
          as Map<String, dynamic>,
    );
    final reply = replies[bodies.length - 1];
    return Future<FunctionResponse>(
      () async => FunctionResponse(status: 200, data: await reply()),
    );
  }
}

class _Auth implements GoTrueClient {
  String? userId = 'sam';

  @override
  User? get currentUser => switch (userId) {
    final String id => User(
      id: id,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
    null => null,
  };

  int refreshes = 0;
  bool works = true;

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    refreshes++;
    if (!works) throw const AuthException('expired');
    return AuthResponse();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements SupabaseClient {
  _Client(this.functions, this.auth);

  @override
  final FunctionsClient functions;

  @override
  final GoTrueClient auth;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> lookup(String name, [Map<String, dynamic>? arguments]) =>
    <String, dynamic>{
      'name': name,
      'arguments': arguments ?? <String, dynamic>{},
    };

final Map<String, dynamic> monday = lookup('get_run', <String, dynamic>{
  'date': '2026-12-21',
});
final Map<String, dynamic> weekBefore = lookup('list_runs', <String, dynamic>{
  'from': '2026-12-14',
  'to': '2026-12-20',
});
final Map<String, dynamic> records = lookup('get_records');

Reply asks(List<Object?> round) =>
    () => <String, dynamic>{'reply': null, 'intent': null, 'look_up': round};

Reply says(String reply, [List<Object?> used = const <Object?>[]]) =>
    () => <String, dynamic>{'reply': reply, 'intent': null, 'looked_up': used};

Reply fails(int status, [Object? error, Map<String, dynamic>? more]) =>
    () => throw FunctionException(
      status: status,
      details: error == null
          ? '<html>Bad gateway</html>'
          : <String, dynamic>{'error': error, ...?more},
    );

const String problem = 'The coach hit a problem. Please try again.';
const String question = 'how did Monday compare with the week before?';

void main() {
  final evening = DateTime(2026, 12, 23, 23, 59, 50);
  late DateTime clock;
  late InMemoryAiConsentStore consent;
  late _Auth auth;
  late List<(CoachLookup, DateTime)> answered;

  setUp(() {
    clock = evening;
    consent = InMemoryAiConsentStore.granted();
    auth = _Auth();
    answered = <(CoachLookup, DateTime)>[];
  });

  (ChatController, _Server) coach(
    List<Reply> replies, {
    LookupAnswerer? answer,
    CoachMemoryRepository? memory,
  }) {
    final server = _Server(replies);
    final controller = ChatController(
      client: CoachService(
        client: _Client(server, auth),
        consent: consent,
        now: () => clock,
      ),
      brief: (_) async => 'the brief',
      now: () => clock,
      memory: memory,
      lookUp:
          answer ??
          (lookup, today) async {
            answered.add((lookup, today));
            return LookupAnswer('About ${lookup.name}.');
          },
    );
    addTearDown(controller.dispose);
    return (controller, server);
  }

  Map<String, dynamic> with_(Map<String, dynamic> asked) => <String, dynamic>{
    ...asked,
    'text': 'About ${asked['name']}.',
  };

  final first = <String, dynamic>{
    'surface': 'chat',
    'brief': 'the brief',
    'history': <Object?>[],
    'message': question,
    'can_look_up': <String>['get_run', 'list_runs', 'get_week', 'get_records'],
    'local_date': '2026-12-23',
    'utc_offset_minutes': evening.timeZoneOffset.inMinutes,
  };

  group('a turn', () {
    test('with nothing to look up is one call', () async {
      final (chat, server) = coach(<Reply>[says('Steady.')]);
      await chat.send(question);

      expect(server.bodies, <Object?>[first]);
      expect(chat.entries.last.text, 'Steady.');
      expect(chat.entries.last.lookedUp, isEmpty);
      expect(answered, isEmpty);
    });

    test('with one round sends the same body and what was found', () async {
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[monday, weekBefore]),
        says('Quicker.', <Object?>[monday, weekBefore]),
      ]);
      await chat.send(question);

      expect(server.bodies, <Object?>[
        first,
        <String, dynamic>{
          ...first,
          'looked_up': <Object?>[
            <Object?>[with_(monday), with_(weekBefore)],
          ],
        },
      ]);
      expect(chat.messages.map((m) => m.text), <String>[question, 'Quicker.']);
      expect(chat.entries.last.lookedUp, <CoachLookup>[
        DayLookup(DateTime(2026, 12, 21)),
        RunsBetween(DateTime(2026, 12, 14), DateTime(2026, 12, 20)),
      ]);
    });

    test('with two sends every round so far, oldest first', () async {
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[weekBefore]),
        asks(<Object?>[monday]),
        says('Quicker.', <Object?>[weekBefore, monday]),
      ]);
      await chat.send(question);

      expect(server.bodies, hasLength(3));
      expect(server.bodies.last, <String, dynamic>{
        ...first,
        'looked_up': <Object?>[
          <Object?>[with_(weekBefore)],
          <Object?>[with_(monday)],
        ],
      });
      expect(chat.error, isNull);
    });

    test('is about one day, past midnight', () async {
      final (chat, server) = coach(
        <Reply>[
          asks(<Object?>[monday]),
          says('Quicker.', <Object?>[monday]),
        ],
        answer: (lookup, today) async {
          answered.add((lookup, today));
          clock = DateTime(2026, 12, 24, 0, 0, 5);
          return const LookupAnswer('Found.');
        },
      );
      await chat.send(question);

      expect(server.bodies.map((b) => b['local_date']), <String>[
        '2026-12-23',
        '2026-12-23',
      ]);
      expect(answered.single.$2, evening);
    });

    test('leaves only the question and the reply behind it', () async {
      final memory = CoachMemoryRepository(store: InMemoryCoachMemoryStore());
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[monday]),
        says('Quicker.', <Object?>[monday]),
        says('Yes.'),
      ], memory: memory);
      await chat.send(question);
      await chat.send('Good?');

      expect(server.bodies.last['history'], <Object?>[
        <String, dynamic>{'role': 'user', 'text': question},
        <String, dynamic>{'role': 'coach', 'text': 'Quicker.'},
      ]);
      expect(server.bodies.last, isNot(contains('looked_up')));
      final stored = await memory.transcript(chat.conversationId!);
      expect(stored.map((t) => t.text), <String>[
        question,
        'Quicker.',
        'Good?',
        'Yes.',
      ]);
    });

    test('goes on when an answer could not be read', () async {
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[monday]),
        says('I cannot see it.', <Object?>[monday]),
      ], answer: (_, _) async => throw StateError('unreadable'));
      await chat.send(question);

      final sent = server.bodies.last['looked_up'] as List<Object?>;
      expect(jsonEncode(sent), contains(lookupUnreadable));
      expect(chat.entries.last.text, 'I cannot see it.');
      expect(chat.entries.last.lookedUp, isEmpty, reason: 'it saw nothing');
    });

    test('with nothing there to look at does not say it looked', () async {
      final (chat, _) = coach(
        <Reply>[
          asks(<Object?>[monday, records]),
          says('Quicker.', <Object?>[monday, records]),
        ],
        answer: (lookup, _) async =>
            LookupAnswer('x', looked: lookup is RecordsLookup),
      );
      await chat.send(question);
      expect(chat.entries.last.lookedUp, const <CoachLookup>[RecordsLookup()]);
    });

    test('about a day the phone has not reached is answered', () async {
      final friday = lookup('get_run', <String, dynamic>{'date': '2026-12-25'});
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[friday]),
        says('Nothing there.', <Object?>[friday]),
      ]);
      await chat.send(question);
      expect(server.bodies, hasLength(2));
      expect(server.bodies.last['looked_up'], <Object?>[
        <Object?>[with_(friday)],
      ]);
      expect(chat.error, isNull);
    });

    test('shows only what it did look at', () async {
      final (chat, _) = coach(<Reply>[
        asks(<Object?>[monday]),
        says('Quicker.', <Object?>[monday, records, 'nonsense']),
      ]);
      await chat.send(question);
      expect(chat.entries.last.lookedUp, <CoachLookup>[
        DayLookup(DateTime(2026, 12, 21)),
      ]);
    });

    test('works with a server that knows nothing of lookups', () async {
      final (chat, _) = coach(<Reply>[
        () => <String, dynamic>{'reply': 'Steady.', 'intent': null},
      ]);
      await chat.send(question);
      expect(chat.entries.last.text, 'Steady.');
    });

    test('without an answerer is the call it always was', () async {
      final server = _Server(<Reply>[says('Steady.')]);
      final chat = ChatController(
        client: CoachService(
          client: _Client(server, auth),
          consent: consent,
          now: () => clock,
        ),
        brief: (_) async => 'the brief',
      );
      addTearDown(chat.dispose);
      await chat.send(question);
      expect(server.bodies.single, isNot(contains('can_look_up')));
    });
  });

  group('what the app will not answer', () {
    final refused = <String, List<Object?>>{
      'a name it does not know': <Object?>[lookup('get_route')],
      'a day that is not one': <Object?>[
        lookup('get_run', <String, dynamic>{'date': '2026-02-31'}),
      ],
      'a range past the bound': <Object?>[
        lookup('list_runs', <String, dynamic>{
          'from': '2026-01-01',
          'to': '2026-12-20',
        }),
      ],
      'a week past the bound': <Object?>[
        lookup('get_week', <String, dynamic>{'week': 106}),
      ],
      'four at once': <Object?>[
        monday,
        weekBefore,
        records,
        lookup('get_week', <String, dynamic>{'week': 1}),
      ],
      'one good and one not': <Object?>[monday, lookup('get_route')],
    };
    for (final MapEntry(key: what, value: round) in refused.entries) {
      test('$what: asked again once, and then given up', () async {
        final (chat, server) = coach(<Reply>[asks(round), asks(round)]);
        await chat.send(question);

        expect(server.bodies, <Object?>[first, first]);
        expect(answered, isEmpty, reason: 'nothing was read');
        expect(chat.error, problem);
        expect(chat.messages.single.text, question);
      });
    }

    test('a third round', () async {
      final third = asks(<Object?>[records]);
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[monday]),
        asks(<Object?>[weekBefore]),
        third,
        third,
      ]);
      await chat.send(question);

      expect(answered, hasLength(2));
      expect(server.bodies, hasLength(4));
      expect(chat.error, problem);
    });

    test('and an answer with nothing in it', () async {
      final (chat, server) = coach(<Reply>[
        () => <String, dynamic>{'reply': null, 'intent': null},
        says('Steady.'),
      ]);
      await chat.send(question);
      expect(server.bodies, hasLength(2));
      expect(chat.entries.last.text, 'Steady.');
    });
  });

  group('a call that fails part way', () {
    // The answers go with the call that fails, so what is resent has them.
    Future<(ChatController, _Server)> after(Reply failure) async {
      final (chat, server) = coach(<Reply>[
        asks(<Object?>[monday]),
        failure,
        says('Quicker.', <Object?>[monday]),
      ]);
      await chat.send(question);
      return (chat, server);
    }

    final ends = <String, (Reply, Object)>{
      '400': (fails(400, 'bad_request'), problem),
      '402': (
        fails(402, 'not_entitled'),
        const CoachNotEntitledException().message,
      ),
      '403': (
        fails(403, 'consent_required'),
        const CoachConsentRequiredException(partWay: true).message,
      ),
      '413': (fails(413, 'request_too_large'), problem),
      '422': (
        fails(422, 'refused'),
        'The coach could not work with that. Try rephrasing.',
      ),
      '429 for the rate': (
        fails(429, 'rate_limited', <String, dynamic>{
          'scope': 'chat',
          'retry_after_seconds': 120,
        }),
        "That's a lot of coaching in a short time. Try again in 2 minutes.",
      ),
      '429 for the spend': (
        fails(429, 'spend_cap_reached', <String, dynamic>{
          'scope': 'daily_spend',
          'retry_after_seconds': 7200,
        }),
        "You've used your coach allowance for now. Try again in 2 hours.",
      ),
      '503 with no coach set up': (
        fails(503, 'coach_not_configured'),
        'The coach is not set up yet.',
      ),
    };
    for (final MapEntry(key: what, value: (reply, said)) in ends.entries) {
      test('$what ends the turn', () async {
        final (chat, server) = await after(reply);
        expect(server.bodies, hasLength(2));
        expect(chat.error, said);
        expect(chat.messages.single.text, question);
        expect(chat.isAnswering, isFalse);
        expect(chat.lookingUp, isEmpty);
      });
    }

    for (final MapEntry(key: what, value: reply) in <String, Reply>{
      '502 coach_upstream': fails(502, 'coach_upstream'),
      '502 coach_empty': fails(502, 'coach_empty'),
      '502 coach_malformed': fails(502, 'coach_malformed'),
      'a 5xx that is not ours': fails(504),
    }.entries) {
      test('$what is asked again, with the same body', () async {
        final (chat, server) = await after(reply);
        expect(server.bodies, hasLength(3));
        expect(server.bodies[2], server.bodies[1]);
        expect(answered, hasLength(1), reason: 'nothing is read twice');
        expect(chat.entries.last.text, 'Quicker.');
      });
    }

    test('only once in the whole turn', () async {
      final (chat, server) = coach(<Reply>[
        fails(502, 'coach_upstream'),
        asks(<Object?>[monday]),
        fails(502, 'coach_upstream'),
      ]);
      await chat.send(question);
      expect(server.bodies, hasLength(3));
      expect(chat.error, problem);
    });

    testWidgets('503 coach_unavailable is asked again after a pause', (
      tester,
    ) async {
      final (chat, server) = coach(<Reply>[
        fails(503, 'coach_unavailable'),
        says('Steady.'),
      ]);
      unawaited(chat.send(question));
      await tester.pump(const Duration(seconds: 1));
      expect(server.bodies, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(server.bodies, hasLength(2));
      expect(chat.entries.last.text, 'Steady.');
    });

    test('401 signs in again first', () async {
      final (chat, server) = await after(fails(401, 'unauthorized'));
      expect(auth.refreshes, 1);
      expect(server.bodies, hasLength(3));
      expect(chat.entries.last.text, 'Quicker.');
    });

    test('and ends the turn when it cannot', () async {
      auth.works = false;
      final (chat, server) = await after(fails(401, 'unauthorized'));
      expect(server.bodies, hasLength(2));
      expect(chat.error, 'Please sign in again to use the coach.');
    });

    test('a question that got no answer is not said twice', () async {
      final (chat, server) = coach(<Reply>[
        says('Steady.'),
        fails(400, 'bad_request'),
        says('Quicker.'),
      ]);
      await chat.send('Hi');
      await chat.send(question);
      await chat.send(question);
      expect(server.bodies.last['history'], <Object?>[
        <String, dynamic>{'role': 'user', 'text': 'Hi'},
        <String, dynamic>{'role': 'coach', 'text': 'Steady.'},
      ]);
    });

    test('no subscription keeps its own type', () async {
      final service = CoachService(
        client: _Client(_Server(<Reply>[fails(402, 'not_entitled')]), auth),
        consent: consent,
        now: () => clock,
      );
      await expectLater(
        service.chatWithLookups(
          brief: '',
          history: const <ChatMessage>[],
          message: question,
          askedAt: clock,
          answer: (_, _) async => const LookupAnswer(''),
        ),
        throwsA(isA<CoachNotEntitledException>()),
      );
    });
  });

  group('permission', () {
    test('withdrawn part way sends nothing more', () async {
      final (chat, server) = coach(
        <Reply>[
          asks(<Object?>[monday]),
        ],
        answer: (_, _) async {
          await consent.withdraw();
          return const LookupAnswer('About a run.');
        },
      );
      await chat.send(question);
      expect(server.bodies, <Object?>[first]);
      expect(
        chat.error,
        'Your coach needs your permission before anything more is sent, so it '
        'has stopped there.',
      );
      expect(chat.messages.single.text, question);
    });

    test('never given sends nothing', () async {
      await consent.withdraw();
      final (chat, server) = coach(<Reply>[]);
      await chat.send(question);
      expect(server.bodies, isEmpty);
      expect(chat.error, const CoachConsentRequiredException().message);
    });
  });

  group('signing out part way', () {
    for (final (String who, String? next) in <(String, String?)>[
      ('and nobody in', null),
      ('and somebody else in, who has agreed', 'alex'),
    ]) {
      test('$who sends nothing more', () async {
        late final ChatController chat;
        final (controller, server) = coach(
          <Reply>[
            asks(<Object?>[monday]),
            says('Quicker.', <Object?>[monday]),
          ],
          answer: (_, _) async {
            auth.userId = next;
            chat.accountChanged();
            return const LookupAnswer('About a run.');
          },
        );
        chat = controller;
        await chat.send(question);
        expect(server.bodies, <Object?>[first]);
        // The question was the last runner's, so it is not left here with a
        // reason beside it for the next one to read.
        expect(chat.entries, isEmpty);
        expect(chat.error, isNull);
        expect(chat.refusal, isNull);
        expect(chat.isBusy, isFalse);
      });
    }

    test('and a refusal then is nobody\'s to settle', () async {
      late final ChatController chat;
      final (controller, _) = coach(<Reply>[
        () {
          chat.accountChanged();
          return fails(402, 'not_entitled')();
        },
      ]);
      chat = controller;
      await chat.send(question);
      expect(chat.refusal, isNull);
    });
  });

  group('a refused question asked again', () {
    test('is said once, on screen and in the transcript', () async {
      final memory = CoachMemoryRepository(store: InMemoryCoachMemoryStore());
      final (chat, server) = coach(<Reply>[
        fails(402, 'not_entitled'),
        says('Quicker.'),
      ], memory: memory);
      await chat.send(question);
      chat.settleRefusal();
      await chat.send(question);

      expect(chat.messages.map((m) => m.text), <String>[question, 'Quicker.']);
      expect(server.bodies.last['history'], isEmpty);
      final stored = await memory.transcript(chat.conversationId!);
      expect(stored.map((t) => t.text), <String>[question, 'Quicker.']);
    });

    test('and changed is another question', () async {
      final (chat, _) = coach(<Reply>[
        fails(402, 'not_entitled'),
        says('Quicker.'),
      ]);
      await chat.send(question);
      await chat.send('$question Honestly.');
      expect(chat.messages, hasLength(3));
    });
  });

  group('the time it may take', () {
    const slow = 'Your coach is taking longer than it should. Try again.';

    testWidgets('is 120 seconds for the turn, and then nothing more goes', (
      tester,
    ) async {
      final second = Completer<Object?>();
      final (chat, server) = coach(<Reply>[
        () async {
          await Future<void>.delayed(const Duration(seconds: 70));
          return asks(<Object?>[monday])();
        },
        () => second.future,
      ]);
      unawaited(chat.send(question));
      await tester.pump(const Duration(seconds: 71));
      expect(server.bodies, hasLength(2));
      await tester.pump(const Duration(seconds: 48));
      expect(chat.isBusy, isTrue);
      await tester.pump(const Duration(seconds: 2));
      expect(chat.isBusy, isFalse);
      expect(chat.error, slow);
      expect(chat.messages.single.text, question);

      // The call it gave up on comes back asking for more.
      second.complete(asks(<Object?>[records])());
      await tester.pump(const Duration(minutes: 3));
      expect(server.bodies, hasLength(2));
      expect(answered, hasLength(1));
      expect(chat.lookingUp, isEmpty);
    });

    testWidgets('is 90 for one call, which is then asked again', (
      tester,
    ) async {
      final (chat, server) = coach(<Reply>[
        () => Completer<Object?>().future,
        says('Steady.'),
      ]);
      unawaited(chat.send(question));
      await tester.pump(const Duration(seconds: 89));
      expect(server.bodies, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(server.bodies, hasLength(2));
      expect(chat.entries.last.text, 'Steady.');
      await tester.pump(const Duration(minutes: 2));
    });

    test('counts from the question, not from the first call', () async {
      final server = _Server(<Reply>[]);
      final service = CoachService(
        client: _Client(server, auth),
        consent: consent,
        now: () => clock,
      );
      await expectLater(
        service.chatWithLookups(
          brief: '',
          history: const <ChatMessage>[],
          message: question,
          askedAt: clock.subtract(const Duration(minutes: 3)),
          answer: (_, _) async => const LookupAnswer(''),
        ),
        throwsA(isA<CoachException>()),
      );
      expect(server.bodies, isEmpty);
    });
  });

  group('on screen', () {
    Future<void> show(WidgetTester tester, ChatController chat) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: CoachConversation(controller: chat),
        ),
      );
    }

    testWidgets('it says what it is looking at, then what it looked at', (
      tester,
    ) async {
      final second = Completer<Object?>();
      final (chat, _) = coach(<Reply>[
        asks(<Object?>[monday]),
        () => second.future,
      ]);
      await show(tester, chat);
      unawaited(chat.send(question));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 10));
      const looking = 'Looking up your running on Monday 21 December';
      expect(find.text(looking), findsOneWidget);
      expect(find.text('Thinking…'), findsNothing);

      // Another question waits, and this one is not lost.
      expect(chat.canSend, isFalse);
      await chat.send('And Tuesday?');
      await chat.ask('And Wednesday?');
      expect(chat.messages.single.text, question);

      second.complete(says('Quicker.', <Object?>[monday])());
      await tester.pumpAndSettle();
      expect(find.text(looking), findsNothing);
      expect(
        find.text('Looked at: your running on Monday 21 December'),
        findsOneWidget,
      );
      await tester.pump(const Duration(minutes: 3));
    });

    testWidgets('an answer from the brief alone has no line', (tester) async {
      final (chat, _) = coach(<Reply>[says('Steady.')]);
      await show(tester, chat);
      unawaited(chat.send(question));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Steady.'), findsOneWidget);
      expect(find.textContaining('Looked at'), findsNothing);
      await tester.pump(const Duration(minutes: 3));
    });
  });

  test('coming back to the app does not end a turn still in flight', () async {
    final reply = Completer<Object?>();
    final (chat, _) = coach(<Reply>[() => reply.future]);
    final sent = chat.send(question);
    await pumpEventQueue();
    clock = evening.add(const Duration(minutes: 31));
    expect(await chat.endStaleConversation(), isFalse);

    reply.complete(says('Steady.')());
    await sent;
    expect(chat.messages.map((m) => m.text), <String>[question, 'Steady.']);
  });
}
