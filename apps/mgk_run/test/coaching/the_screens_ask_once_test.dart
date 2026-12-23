import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_client.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_keeper.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _today = ScreenRequest(ScreenSurface.todayLine, <String, String>{
  'session': 'Easy run, 8 km.',
});
const _review = ScreenRequest(ScreenSurface.runReview, <String, String>{
  'facts': 'They ran 8 km in 44:08.',
});
const _line = ScreenAnswered(<String, Object?>{'line': 'Keep the 8 km easy.'});
const _made = ScreenAnswered(<String, Object?>{'line': 'Keep the 9 km easy.'});
const _reviewed = ScreenAnswered(<String, Object?>{
  'headline': 'A steady one.',
  'detail': 'You ran 8 km. That is what easy looks like.',
});

/// Gives [replies] in order, and then the last again.
class _Client implements ScreenWordsClient {
  _Client(this.replies);

  List<ScreenReply> replies;
  final List<ScreenRequest> asked = <ScreenRequest>[];
  int _open = 0;
  int mostAtOnce = 0;
  Completer<void>? hold;

  @override
  Future<ScreenReply> ask(ScreenRequest request) async {
    asked.add(request);
    _open++;
    if (_open > mostAtOnce) mostAtOnce = _open;
    await (hold?.future ?? Future<void>.delayed(Duration.zero));
    _open--;
    final reply = replies.first;
    if (replies.length > 1) replies = replies.sublist(1);
    return reply;
  }
}

class _FullDisk extends InMemoryScreenWordsStore {
  @override
  Future<void> write(KeptWords row) => throw StateError('disk');
}

void main() {
  final now = DateTime(2026, 12, 23, 9);
  late String? account;
  late bool mayAsk;
  late InMemoryAiConsentStore consent;
  late InMemoryScreenWordsStore store;
  late DateTime clock;

  setUp(() {
    account = 'alex';
    mayAsk = true;
    clock = now;
    store = InMemoryScreenWordsStore();
    consent = InMemoryAiConsentStore(userId: () => account)
      ..seed('alex', AiConsent(version: 2, at: DateTime.utc(2026, 12, 1)));
  });

  ScreenWordsKeeper keeper(
    _Client client, {
    ScreenWordsStore? keptIn,
    bool isOpen = true,
  }) => ScreenWordsKeeper(
    client: client,
    store: keptIn ?? store,
    consent: consent,
    account: () => account,
    mayAsk: () => mayAsk,
    now: () => clock,
    isOpen: isOpen,
  );

  Future<ScreenWords?> askToday(
    ScreenWordsKeeper keeper, {
    String about = 'easy 8',
  }) => keeper.wordsFor(_today, subject: '2026-12-23', about: about);

  group('nothing is sent', () {
    Future<void> nothing() async {
      final client = _Client(<ScreenReply>[_line]);
      expect(await askToday(keeper(client)), isNull);
      expect(client.asked, isEmpty);
      expect(store.rows, isEmpty);
    }

    test('signed out', () async {
      account = null;
      await nothing();
    });

    test('with no subscription, or the coach off', () async {
      mayAsk = false;
      await nothing();
    });

    test('with no yes', () async {
      consent = InMemoryAiConsentStore(userId: () => account);
      await nothing();
    });

    test('with a yes to version 1', () async {
      consent = InMemoryAiConsentStore(userId: () => account)
        ..seed('alex', AiConsent(version: 1, at: DateTime.utc(2026, 12, 1)));
      expect(await consent.isGranted(), isFalse);
      await nothing();
    });

    test('while the switch is shut, whatever was agreed to', () async {
      expect(kScreenWordsOpen, isFalse, reason: 'the paid test comes first');
      final client = _Client(<ScreenReply>[_line]);
      // As the app builds it, with nothing said about the switch.
      final asShipped = ScreenWordsKeeper(
        client: client,
        store: store,
        consent: consent,
        account: () => account,
        mayAsk: () => mayAsk,
        now: () => clock,
      );
      for (final shut in <ScreenWordsKeeper>[
        asShipped,
        keeper(client, isOpen: false),
      ]) {
        expect(await askToday(shut), isNull);
        expect(await shut.openSince(), isNull);
      }
      expect(client.asked, isEmpty);
      expect(store.rows, isEmpty);
    });

    test(
      'and shut, what was kept is not shown and can still be deleted',
      () async {
        await askToday(keeper(_Client(<ScreenReply>[_line])));
        final shut = keeper(_Client(<ScreenReply>[]), isOpen: false);
        expect(
          await shut.kept(
            ScreenSurface.todayLine,
            subject: '2026-12-23',
            about: 'easy 8',
          ),
          isNull,
        );
        expect(store.rows, isNotEmpty);
        expect(await shut.forgetMine(), isTrue);
        expect(store.rows, isEmpty);
      },
    );

    test('once the yes is taken back', () async {
      await consent.withdraw();
      await nothing();
    });

    test('when it cannot be written down that it was', () async {
      final client = _Client(<ScreenReply>[_line]);
      expect(await askToday(keeper(client, keptIn: _FullDisk())), isNull);
      expect(client.asked, isEmpty);
    });
  });

  test('what comes back is kept, and shown without asking again', () async {
    final client = _Client(<ScreenReply>[_line]);
    expect((await askToday(keeper(client)))!.text, 'Keep the 8 km easy.');

    // The app opened again.
    final later = keeper(client);
    expect((await askToday(later))!.text, 'Keep the 8 km easy.');
    expect(
      (await later.kept(
        ScreenSurface.todayLine,
        subject: '2026-12-23',
        about: 'easy 8',
      ))!.text,
      'Keep the 8 km easy.',
    );
    expect(client.asked, hasLength(1));
  });

  for (final (String what, ScreenReply reply) in <(String, ScreenReply)>[
    ('a refusal, a failure or a timeout', const ScreenNoAnswer()),
    ('an answer with a figure nobody sent', _made),
    ('an answer that is not one', const ScreenAnswered('no')),
  ]) {
    test('$what is the one try', () async {
      final client = _Client(<ScreenReply>[reply, _line]);
      expect(await askToday(keeper(client)), isNull);
      expect(await askToday(keeper(client)), isNull);
      expect(client.asked, hasLength(1));
      expect(store.rows.values.single.tries, 1);
      expect(store.rows.values.single.words, isNull);
    });
  }

  test('one that never left the phone is not a try', () async {
    final client = _Client(<ScreenReply>[
      const ScreenNotSent(),
      const ScreenNotSent(),
      _line,
    ]);
    expect(await askToday(keeper(client)), isNull);
    expect(await askToday(keeper(client)), isNull);
    expect(await askToday(keeper(client)), isNotNull);
    expect(client.asked, hasLength(3));
  });

  test('an app closed while it waited has still asked', () async {
    final client = _Client(<ScreenReply>[_line])..hold = Completer<void>();
    unawaited(askToday(keeper(client)));
    await pumpEventQueue();
    expect(client.asked, hasLength(1));

    final next = _Client(<ScreenReply>[_line]);
    expect(await askToday(keeper(next)), isNull);
    expect(next.asked, isEmpty);
  });

  test(
    'one goes at a time, and the same thing asked twice goes once',
    () async {
      final client = _Client(<ScreenReply>[_line]);
      final asks = keeper(client);
      await Future.wait(<Future<Object?>>[
        askToday(asks),
        askToday(asks),
        asks.wordsFor(_today, subject: '2026-12-24', about: 'easy 8'),
        asks.wordsFor(_today, subject: '2026-12-25', about: 'easy 8'),
      ]);
      expect(client.asked, hasLength(3));
      expect(client.mostAtOnce, 1);
    },
  );

  test('what it was about changing is a reason to ask again, up to the '
      'server’s limit', () async {
    final client = _Client(<ScreenReply>[_line]);
    final asks = keeper(client);
    for (var i = 0; i < 8; i++) {
      await askToday(asks, about: 'easy $i');
    }
    expect(client.asked, hasLength(ScreenWordsKeeper.lineTries));
  });

  test('no screen is asked for more often than the server allows', () async {
    // "The words on Run's screens" in the function's README, over 24 hours.
    const server = <ScreenSurface, int>{
      ScreenSurface.runReview: 8,
      ScreenSurface.todayLine: 4,
      ScreenSurface.planLine: 4,
      ScreenSurface.checkIn: 3,
    };
    for (final surface in ScreenSurface.values) {
      expect(
        ScreenWordsKeeper.triesFor(surface),
        lessThanOrEqualTo(server[surface]!),
      );
      final client = _Client(<ScreenReply>[const ScreenNoAnswer()]);
      final asks = keeper(client);
      for (var i = 0; i < 9; i++) {
        await asks.wordsFor(
          ScreenRequest(surface, const <String, String>{}),
          subject: 'one',
          about: 'as it is $i',
        );
      }
      expect(client.asked, hasLength(ScreenWordsKeeper.triesFor(surface)));
    }
  });

  test('a yes the server has not heard of yet is not the try, and is not '
      'tried again at once', () async {
    final client = _Client(<ScreenReply>[const ScreenNotAgreed(), _line]);
    final asks = keeper(client);
    expect(await askToday(asks), isNull);
    expect(store.rows.values.single.tries, 0);
    expect(await askToday(asks), isNull);
    expect(client.asked, hasLength(1));

    // A run finished in the pause is still owed its review afterwards.
    Future<ScreenWords?> review({required bool justFinished}) => asks.wordsFor(
      _review,
      subject: 'run-1',
      about: '8 km',
      onlyIfOwed: !justFinished,
    );
    expect(await review(justFinished: true), isNull);

    clock = now.add(ScreenWordsKeeper.pause + const Duration(seconds: 1));
    expect(await askToday(asks), isNotNull);
    client.replies = <ScreenReply>[_reviewed];
    expect(await review(justFinished: false), isNotNull);
  });

  group('the yes taken back', () {
    test('while the coach wrote: the answer is not shown or kept', () async {
      final client = _Client(<ScreenReply>[_line])..hold = Completer<void>();
      final asking = askToday(keeper(client));
      await pumpEventQueue();
      await consent.withdraw();
      client.hold!.complete();
      expect(await asking, isNull);
      expect(store.rows, isEmpty);
    });

    test('while a question waited its turn: it is not sent', () async {
      final client = _Client(<ScreenReply>[_line])..hold = Completer<void>();
      final asks = keeper(client);
      final first = askToday(asks);
      final second = asks.wordsFor(_today, subject: 'd2', about: 'x');
      await pumpEventQueue();
      await consent.withdraw();
      client.hold!.complete();
      await Future.wait(<Future<Object?>>[first, second]);
      expect(client.asked, hasLength(1));
    });

    test('deletes what was kept, and nobody else’s', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      await askToday(asks);
      await store.write(
        KeptWords(
          account: 'sam',
          surface: 'today_line',
          subject: 'd',
          about: 'x',
          tries: 1,
          at: now,
        ),
      );
      await consent.withdraw();
      expect(await asks.isAgreed(), isFalse);
      await asks.forgetMine();
      expect(store.rows.keys.map((k) => k.$1), <String>['sam']);
    });

    test('but a subscription that has ended leaves them to read', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      await askToday(asks);
      mayAsk = false;
      expect(await askToday(asks), isNotNull);
    });
  });

  test('a line about the session as it was is not shown', () async {
    final asks = keeper(_Client(<ScreenReply>[_line]));
    await askToday(asks);
    expect(
      await asks.kept(
        ScreenSurface.todayLine,
        subject: '2026-12-23',
        about: 'threshold 10',
      ),
      isNull,
    );
  });

  group('a run', () {
    Future<ScreenWords?> ask(
      ScreenWordsKeeper keeper,
      String about, {
      bool justFinished = false,
    }) => keeper.wordsFor(
      _review,
      subject: 'run-1',
      about: about,
      onlyIfOwed: !justFinished,
    );

    test('out of the log is never asked about', () async {
      final client = _Client(<ScreenReply>[_reviewed]);
      expect(await ask(keeper(client), '8 km'), isNull);
      expect(client.asked, isEmpty);
    });

    test('corrected may be asked about once more, and no more', () async {
      final client = _Client(<ScreenReply>[_reviewed]);
      final asks = keeper(client);
      expect(await ask(asks, '8 km', justFinished: true), isNotNull);
      expect(await ask(asks, '8.2 km'), isNotNull);
      expect(await ask(asks, '8.4 km'), isNull);
      expect(client.asked, hasLength(2));
    });

    test('finished offline is asked about when it is next opened', () async {
      final client = _Client(<ScreenReply>[const ScreenNotSent(), _reviewed]);
      final asks = keeper(client);
      expect(await ask(asks, '8 km', justFinished: true), isNull);
      expect(await ask(asks, '8 km'), isNotNull);
    });

    test('deleted while the coach wrote has nothing put back', () async {
      for (final reply in <ScreenReply>[_reviewed, const ScreenNotSent()]) {
        final client = _Client(<ScreenReply>[reply])..hold = Completer<void>();
        final asking = ask(keeper(client), '8 km', justFinished: true);
        await pumpEventQueue();
        store.rows.clear();
        client.hold!.complete();
        expect(await asking, isNull);
        expect(store.rows, isEmpty);
      }
    });
  });

  group('another account', () {
    test('does not see what was kept', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      await askToday(asks);
      account = 'sam';
      consent.seed('sam', AiConsent(version: 2, at: DateTime.utc(2026, 12)));
      expect(
        await asks.kept(
          ScreenSurface.todayLine,
          subject: '2026-12-23',
          about: 'easy 8',
        ),
        isNull,
      );
    });

    test('signing in while the coach wrote gets none of it', () async {
      final client = _Client(<ScreenReply>[_line])..hold = Completer<void>();
      final asks = keeper(client);
      final asking = askToday(asks);
      await pumpEventQueue();
      account = 'sam';
      await asks.forgetOthers();
      client.hold!.complete();
      expect(await asking, isNull);
      expect(store.rows, isEmpty);
    });

    test('does not send what was waiting its turn for the last one', () async {
      consent.seed('sam', AiConsent(version: 2, at: DateTime.utc(2026, 12)));
      final client = _Client(<ScreenReply>[_line])..hold = Completer<void>();
      final asks = keeper(client);
      final first = askToday(asks);
      final second = asks.wordsFor(_today, subject: 'd2', about: 'alex’s day');
      await pumpEventQueue();
      account = 'sam';
      await asks.forgetOthers();
      client.hold!.complete();
      expect(await first, isNull);
      expect(await second, isNull);
      expect(client.asked, hasLength(1));
      expect(store.rows, isEmpty);
    });

    test('or nobody, and what was kept is deleted', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      await askToday(asks);
      await asks.forgetOthers();
      expect(store.rows, hasLength(1));
      account = null;
      await asks.forgetOthers();
      expect(store.rows, isEmpty);
    });
  });

  group('since when', () {
    test('is the first time everything was in place, and stays', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      expect(await asks.openSince(), now);
      clock = now.add(const Duration(days: 9));
      expect(await asks.openSince(), now);
    });

    test('is the yes, when that came later', () async {
      final asks = keeper(_Client(<ScreenReply>[_line]));
      await asks.openSince();
      final later = DateTime.utc(2026, 12, 30);
      consent.seed('alex', AiConsent(version: 2, at: later));
      expect(await asks.openSince(), later);
    });

    test('is never, while it is shut', () async {
      mayAsk = false;
      final asks = keeper(_Client(<ScreenReply>[_line]));
      expect(await asks.openSince(), isNull);
      expect(store.rows, isEmpty);
    });
  });

  group('the call itself', () {
    Future<(ScreenReply, List<Object?>)> send(
      Future<FunctionResponse> Function() answer, {
      Duration timeout = const Duration(seconds: 30),
    }) async {
      final functions = _Functions(answer);
      final reply = await SupabaseScreenWordsClient(
        functions: () => functions,
        now: () => now,
        timeout: timeout,
      ).ask(_today);
      return (reply, functions.bodies);
    }

    test('sends the fields and the day, and no other key', () async {
      final (reply, bodies) = await send(
        () async => FunctionResponse(
          status: 200,
          data: const <String, Object?>{'line': 'Keep it easy.'},
        ),
      );
      expect(reply, isA<ScreenAnswered>());
      expect(bodies.single, <String, Object?>{
        'surface': 'today_line',
        'session': 'Easy run, 8 km.',
        'local_date': '2026-12-23',
        'utc_offset_minutes': now.timeZoneOffset.inMinutes,
      });
    });

    for (final status in <int>[400, 401, 402, 403, 413, 422, 429, 502, 503]) {
      test('$status is no answer, asked once and said to nobody', () async {
        final (reply, bodies) = await send(
          () =>
              Future<FunctionResponse>.error(FunctionException(status: status)),
        );
        expect(reply, isA<ScreenNoAnswer>());
        expect(bodies, hasLength(1));
      });
    }

    test('403 for want of a yes is told apart', () async {
      final (reply, bodies) = await send(
        () => Future<FunctionResponse>.error(
          const FunctionException(
            status: 403,
            details: <String, Object?>{'error': 'consent_required'},
          ),
        ),
      );
      expect(reply, isA<ScreenNotAgreed>());
      expect(bodies, hasLength(1));
    });

    test('one that takes too long is no answer', () async {
      final (reply, bodies) = await send(
        () => Completer<FunctionResponse>().future,
        timeout: const Duration(milliseconds: 5),
      );
      expect(reply, isA<ScreenNoAnswer>());
      expect(bodies, hasLength(1));
    });

    test('a phone with no signal has not sent it', () async {
      final (reply, _) = await send(
        () => Future<FunctionResponse>.error(
          const SocketException('Failed host lookup: ‘example.com’'),
        ),
      );
      expect(reply, isA<ScreenNotSent>());
    });

    test('a connection lost part way may have been answered', () async {
      final (reply, _) = await send(
        () => Future<FunctionResponse>.error(
          const SocketException('Connection reset by peer'),
        ),
      );
      expect(reply, isA<ScreenNoAnswer>());
    });
  });
}

class _Functions implements FunctionsClient {
  _Functions(this.answer);

  final Future<FunctionResponse> Function() answer;
  final List<Object?> bodies = <Object?>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) return super.noSuchMethod(invocation);
    bodies.add(invocation.namedArguments[#body]);
    return answer();
  }
}
