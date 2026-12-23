import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/coach_errors.dart';
import 'package:mgk_run/src/features/coaching/data/coach_service.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_service.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_client.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_keeper.dart';
import 'package:mgk_run/src/features/coaching/data/screen_words_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_conversation.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/week_progress.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The `coach` function, as far as the phone can see it.
class _Functions implements FunctionsClient {
  final List<String> surfaces = <String>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) {
      return super.noSuchMethod(invocation);
    }
    final body = invocation.namedArguments[#body] as Map<String, dynamic>;
    surfaces.add(body['surface'] as String);
    return Future<FunctionResponse>.value(
      FunctionResponse(status: 200, data: <String, dynamic>{'reply': 'Noted.'}),
    );
  }
}

class _Auth implements GoTrueClient {
  @override
  User? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements SupabaseClient {
  _Client(this.functions);

  @override
  final FunctionsClient functions;

  @override
  final GoTrueClient auth = _Auth();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// **A yes to version 1 of the question sends nothing, on any surface.**
///
/// Version 1 said nothing about splits, effort, older runs, or the app sending
/// by itself, and the server still takes it for the older surfaces, because
/// Run 1.x and Lift need it to. So on 2.0.0 the phone's check is the only one
/// that holds a version 1 runner back, and this is the list it is held to.
void main() {
  late _Functions functions;

  setUp(() => functions = _Functions());

  final now = DateTime(2026, 12, 23, 9);
  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2027, 2, 21),
    currentWeeklyMeters: 34000,
    longestRecentMeters: 14000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{3, 5, 6, 7},
  );
  const slot = SkeletonWeek(
    index: 1,
    phase: Phase.base,
    volumeMeters: 30000,
    longRunMeters: 12000,
  );
  final week = buildFallbackWeek(slot, profile);
  const history = <ChatMessage>[ChatMessage.user('My calf hurts')];

  InMemoryAiConsentStore yesTo(int version) =>
      InMemoryAiConsentStore(userId: () => 'sam')
        ..seed('sam', AiConsent(version: version, at: DateTime.utc(2026, 10)));

  /// Every way the app has of calling the function, by the surface it calls.
  Map<String, Future<Object?> Function()> everyCall(AiConsentStore consent) {
    final client = _Client(functions);
    final coach = CoachService(
      client: client,
      consent: consent,
      now: () => now,
    );
    final words = ScreenWordsKeeper(
      client: SupabaseScreenWordsClient(functions: () => functions),
      store: InMemoryScreenWordsStore(),
      consent: consent,
      account: () => 'sam',
      mayAsk: () => true,
      now: () => now,
      // As if the switch had been opened: the yes has to hold by itself.
      isOpen: true,
    );
    Future<Object?> write(ScreenSurface surface) => words.wordsFor(
      ScreenRequest(surface, const <String, String>{}),
      subject: 'today',
      about: surface.wire,
    );
    return <String, Future<Object?> Function()>{
      'intake': () => coach.intake(
        slots: const IntakeSlots(),
        history: const <IntakeMessage>[],
      ),
      'skeleton': () => coach.proposeSkeleton(profile: profile),
      'week': () => coach.proposeWeek(slot: slot, profile: profile),
      'adapt': () => coach.proposeAdaptation(
        week: week,
        slot: slot,
        profile: profile,
        request: 'Easier',
      ),
      'adapt, with what was run': () => coach.proposeRefit(
        week: week,
        slot: slot,
        profile: profile,
        request: 'Easier',
        soFar: const WeekAsRun(days: <DayAsRun>[]),
      ),
      'chat': () =>
          coach.chat(brief: 'Ran 5 km.', history: history, message: 'Hi'),
      'chat, with lookups': () => coach.chatWithLookups(
        brief: 'Ran 5 km.',
        history: history,
        message: 'Hi',
        askedAt: now,
        answer: (_, _) async => const LookupAnswer('', looked: false),
      ),
      'summarise': () => coach.summarise(transcript: history),
      'log_run': () => coach.logRun('5k this morning'),
      'edit_run': () => coach.editRun('that was 6k'),
      'set_goal': () => coach.setGoal('a marathon in April'),
      for (final surface in ScreenSurface.values)
        surface.wire: () => write(surface),
    };
  }

  String surfaceOf(String call) => call.split(',').first;

  test('the list below is every surface Run has', () {
    // The server's own table, so one added there and called from here has to
    // be added to the list.
    final table = File(
      '../../supabase/functions/coach/surfaces.ts',
    ).readAsStringSync().split('export const SURFACES').last;
    final onServer = RegExp(r'^  (\w+): \{$', multiLine: true)
        .allMatches(table)
        .map((m) => m.group(1)!)
        .where((name) => !name.startsWith('lift_'))
        .toSet();

    expect(onServer, contains('chat'));
    expect(everyCall(yesTo(2)).keys.map(surfaceOf).toSet(), onServer);
  });

  test('and the function is called from two files and no others', () {
    final callers = <String>[
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            RegExp(
              r"\.invoke\(\s*'coach'|functions/v1/coach",
            ).hasMatch(file.readAsStringSync()))
          file.uri.pathSegments.last,
    ]..sort();

    expect(callers, <String>['coach_service.dart', 'screen_words_client.dart']);
  });

  for (final (String who, AiConsentStore Function() consent)
      in <(String, AiConsentStore Function())>[
        ('a yes to version 1', () => yesTo(1)),
        ('no answer', InMemoryAiConsentStore.new),
      ]) {
    test('with $who, none of them goes out', () async {
      for (final MapEntry(key: name, value: call) in everyCall(
        consent(),
      ).entries) {
        try {
          expect(await call(), isNull, reason: name);
        } on CoachConsentRequiredException {
          // Refused before anything was built.
        }
        expect(functions.surfaces, isEmpty, reason: name);
      }
    });
  }

  for (final version in <int>[kAiConsentVersion, kAiConsentVersion + 1]) {
    test('with a yes to version $version, each of them does', () async {
      for (final MapEntry(key: name, value: call) in everyCall(
        yesTo(version),
      ).entries) {
        functions.surfaces.clear();
        try {
          await call();
        } catch (_) {
          // The answer is not what is being tested, and is not a real one.
        }
        expect(functions.surfaces, contains(surfaceOf(name)), reason: name);
      }
    });
  }

  group('next week, which the app asks for by itself', () {
    Future<(PlanStore, bool)> lookAhead(AiConsentStore consent) async {
      final store = InMemoryPlanStore();
      // Built on the phone, before there was a coach to ask.
      final plan = await PlanRepository(
        store: store,
        now: () => DateTime(2026, 11, 30),
      ).create(profile);
      final wrote = await PlanRepository(
        store: store,
        now: () => now,
        generator: PlanService(
          client: CoachService(
            client: _Client(functions),
            consent: consent,
            now: () => now,
          ),
          now: () => now,
        ),
      ).lookAhead(plan);
      return (store, wrote);
    }

    test(
      'is not asked for on a yes to version 1, and the plan stays',
      () async {
        final (store, wrote) = await lookAhead(yesTo(1));

        expect(wrote, isFalse);
        expect(functions.surfaces, isEmpty);
        // Still theirs, and the week is built on the phone when it is reached.
        final plan = (await store.loadActivePlan())!;
        final repository = PlanRepository(store: store, now: () => now);
        final next = plan.skeleton.weeks[plan.weekIndexOn(now)];
        expect((await repository.weekFor(plan, next)).sessions, isNotEmpty);
      },
    );

    test('and is on a yes to version 2', () async {
      await lookAhead(yesTo(2));
      expect(functions.surfaces, contains('week'));
    });
  });
}
