import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_lift/src/features/planning/data/supabase_coach_planner.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

/// What a swap puts on the wire about where it was asked from.
///
/// The coach's function reads `from_plan` and nothing else to tell a swap asked
/// from Plan from one asked between sets. A swap in a session has to go out as
/// it always did: the function answers a body without the flag exactly as it
/// answered the builds before Plan had a Swap.

/// Keeps what the function was sent.
class _Functions implements FunctionsClient {
  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #invoke) {
      return super.noSuchMethod(invocation);
    }
    bodies.add(invocation.namedArguments[#body] as Map<String, dynamic>);
    return Future<FunctionResponse>.value(
      FunctionResponse(
        status: 200,
        data: <String, dynamic>{'reply': 'Noted.', 'swap': null},
      ),
    );
  }
}

class _Auth implements GoTrueClient {
  @override
  User? get currentUser => User(
    id: 'lifter',
    appMetadata: const <String, dynamic>{},
    userMetadata: const <String, dynamic>{},
    aud: 'authenticated',
    createdAt: '2026-10-29T08:00:00Z',
  );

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

final Session _day = Session(
  id: 'slot-1',
  name: 'Push',
  startedAt: DateTime(2026, 12, 21, 18),
  exercises: const <SessionExercise>[
    SessionExercise(
      id: 'e1',
      name: 'Cable Fly',
      orderIndex: 0,
      sets: <SessionSet>[
        SessionSet(id: 's1', setNumber: 1),
        SessionSet(id: 's2', setNumber: 2),
      ],
    ),
  ],
);

void main() {
  late _Functions functions;
  late SupabaseCoachPlanner planner;

  setUp(() async {
    functions = _Functions();
    final consent = InMemoryAiConsentStore();
    await consent.grant();
    planner = SupabaseCoachPlanner(_Client(functions), consent: consent);
  });

  Future<Map<String, dynamic>> sent({bool? fromPlan}) async {
    try {
      if (fromPlan == null) {
        await planner.swap(
          message: 'I want to swap out Cable Fly.',
          session: _day,
        );
      } else {
        await planner.swap(
          message: 'I want to swap out Cable Fly.',
          session: _day,
          fromPlan: fromPlan,
        );
      }
    } on Object {
      // The answer here is not a real one. What was sent is the point.
    }
    return functions.bodies.single;
  }

  test('a swap asked from Plan says so', () async {
    final body = await sent(fromPlan: true);
    expect(body['surface'], 'lift_swap');
    expect(body['from_plan'], isTrue);
    // The day goes in the shape a session does: the function reads it as a
    // day because of the flag, not because of anything in here.
    expect(body['session'], <String, Object?>{
      'exercises': <Object?>[
        <String, Object?>{
          'name': 'Cable Fly',
          'sets': <Object?>[
            <String, Object?>{'is_completed': false},
            <String, Object?>{'is_completed': false},
          ],
        },
      ],
    });
  });

  test('a swap in a session sends what it always sent', () async {
    final body = await sent();
    expect(body.keys.toSet(), <String>{'surface', 'message', 'session'});
  });

  test('and so does one told it is not from Plan', () async {
    final body = await sent(fromPlan: false);
    expect(body.containsKey('from_plan'), isFalse);
  });
}
