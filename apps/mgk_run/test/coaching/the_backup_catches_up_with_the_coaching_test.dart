import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_mirror.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_repository.dart';
import 'package:mgk_run/src/features/coaching/data/consented_backups.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/supabase_plan_backup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/history/data/supabase_restore.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';
import '../support/row_server.dart';

/// One phone: a database, and the coaching half of the app over it.
class _Phone {
  _Phone(this.client, this.now, {String made = 'plan-1000'}) {
    plans = PlanRepository(
      store: DriftPlanStore(db),
      backup: ConsentedPlanBackup(
        inner: SupabasePlanBackup(client: client),
        consent: consent,
      ),
      now: () => now,
      newId: () => made,
    );
    memory = CoachMemoryRepository(
      store: DriftCoachMemoryStore(db),
      mirror: ConsentedMemoryMirror(
        inner: SupabaseCoachMemoryMirror(client: client),
        consent: consent,
      ),
      now: () => now,
    );
  }

  final SupabaseClient client;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final InMemoryBackupConsent consent = InMemoryBackupConsent(
    BackupConsent.granted,
  );
  DateTime now;
  late final PlanRepository plans;
  late final CoachMemoryRepository memory;

  /// What the next launch does.
  Future<void> catchUp() async {
    plans.catchUp();
    await memory.catchUp();
    await plans.pushesSettled;
  }

  Future<void> restore() async {
    await SupabaseRestore(
      db: db,
      consent: consent,
      client: client,
    ).restoreAll();
  }

  /// Everything a runner would see of the plan and the coach's memory.
  Future<Object> seen() async {
    final plan = (await plans.load())!;
    final conversations = await memory.conversations();
    return <Object?>[
      plan.id,
      plan.startDate,
      plan.profile.injuryNotes,
      <Object>[
        for (final w in plan.skeleton.weeks)
          (w.index, w.phase, w.volumeMeters.round(), w.isDeload),
      ],
      <Object>[
        for (final s in await db.sessionsForPlan(plan.id))
          (
            s.weekNumber,
            s.weekday,
            s.kind,
            s.targetDistanceM.round(),
            s.status,
          ),
      ],
      (await memory.summary())?.text,
      <Object>[for (final c in conversations) (c.id, c.kind)],
      <Object>[
        for (final c in conversations)
          for (final t in await memory.transcript(c.id))
            (t.conversationId, t.seq, t.role, t.text, t.at),
      ],
    ].toString();
  }
}

/// **The plan and the coach's memory are caught up like the runs are.**
///
/// The runs were compared with the server at launch and these were not, so an
/// upload that failed was lost until the same thing was next saved, and turning
/// backup off and on again left a lost phone with its runs and nothing else.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late RowServer server;
  late SupabaseClient client;
  late _Phone phone;
  // A Tuesday in the second week of the plan made below.
  final tuesday = DateTime(2026, 12, 15, 9);

  _Phone newPhone({SupabaseClient? on, String made = 'plan-2000'}) {
    final phone = _Phone(on ?? client, tuesday, made: made);
    addTearDown(phone.db.close);
    return phone;
  }

  setUp(() async {
    server = await RowServer.start();
    client = await server.client(userId: 'sam');
    phone = _Phone(client, DateTime(2026, 12, 7, 9));
  });
  tearDown(() async {
    await phone.plans.pushesSettled;
    await client.dispose();
    await server.close();
    await phone.db.close();
  });

  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2027, 3, 7),
    currentWeeklyMeters: 30123.4,
    longestRecentMeters: 12000.7,
    daysPerWeek: 4,
    strengthDaysPerWeek: 1,
    availableWeekdays: const <int>{2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: const Duration(minutes: 24),
    injuryNotes: 'left knee',
  );

  /// A plan in its second week, a run done, and a few words with the coach.
  Future<StoredPlan> train() async {
    final plan = await phone.plans.create(profile);
    phone.now = tuesday;
    await phone.plans.markToday(plan, SessionStatus.completed);
    await phone.memory.appendTurn(
      conversationId: 'c1',
      role: CoachRole.user,
      text: 'My calf is sore.',
    );
    await phone.memory.appendTurn(
      conversationId: 'c1',
      role: CoachRole.assistant,
      text: 'Ease off today.',
    );
    await phone.memory.replaceSummary('Runs before work.', turnsCovered: 2);
    await phone.plans.pushesSettled;
    return plan;
  }

  Map<String, Object?> copy() => <String, Object?>{
    for (final table in const <String>[
      'plans',
      'plan_weeks',
      'plan_sessions',
      'runner_profiles',
      'conversations',
      'turns',
      'summaries',
    ])
      table: <String>[
        for (final row in server.rows(table))
          (<String>[
            for (final MapEntry(:key, :value) in row.entries)
              if (!const <String>{
                'updated_at',
                'created_at',
                'started_at',
                'status_at',
              }.contains(key))
                '$key: $value',
          ]..sort()).join(', '),
      ]..sort(),
  };

  /// The server has all of it, a second look sends nothing, and a new phone
  /// gets the lot and has nothing to send back.
  Future<void> whole() async {
    server.calls.clear();
    await phone.catchUp();
    expect(server.writes, isEmpty);
    expect(server.refused, isEmpty);
    // Four for the plan, two for what the coach remembers.
    expect(server.calls, hasLength(6));

    final next = newPhone();
    await next.restore();
    expect(await next.seen(), await phone.seen());
    server.calls.clear();
    await next.catchUp();
    expect(server.writes, isEmpty);
  }

  test('nothing is sent when nothing is missing', () async {
    await train();
    await whole();
  });

  test('backup turned off and on again puts all of it back', () async {
    await train();
    final before = copy();
    expect(before.values, everyElement(isNotEmpty));

    await phone.consent.write(BackupConsent.declined);
    expect(await BackupEraser(client: client).eraseAll(), isTrue);
    expect(server.held, isEmpty);
    await phone.catchUp();
    expect(server.held, isEmpty, reason: 'backup is off');

    await phone.consent.write(BackupConsent.granted);
    await phone.catchUp();
    expect(copy(), before);
    await whole();
  });

  for (final (String table, int nth) in <(String, int)>[
    // The first request on `plans` retires the plan before.
    ('plans', 1),
    ('plans', 2),
    ('plan_weeks', 1),
    ('runner_profiles', 1),
    ('plan_sessions', 1),
    ('plan_sessions', 2),
    ('plan_sessions', 3),
    ('conversations', 1),
    ('turns', 1),
    ('turns', 3),
    ('summaries', 1),
  ]) {
    test('the app closed at request $nth to $table', () async {
      var seen = 0;
      var closed = false;
      // The reads are let through: each is tried again for seconds, and they
      // change nothing.
      server.lost = (call) =>
          call.method != 'GET' &&
          (closed || (closed = call.table == table && ++seen == nth));
      await train();
      expect(closed, isTrue);
      server.lost = null;
      await phone.catchUp();
      await whole();
    });
  }

  for (final table in const <String>[
    'plans',
    'plan_weeks',
    'plan_sessions',
    'runner_profiles',
    'conversations',
    'turns',
    'summaries',
  ]) {
    test('a catch-up cut off at $table is finished by the next', () async {
      await train();
      await BackupEraser(client: client).eraseAll();
      server.lost = (call) => call.method == 'POST' && call.table == table;
      await phone.catchUp();
      server.lost = null;
      await phone.catchUp();
      await whole();
    });
  }

  test('only the week that changed goes up again', () async {
    final plan = await train();
    server.lost = (_) => true;
    final week = (await phone.plans.storedWeek(plan, plan.skeleton.weeks[1]))!;
    final moved = week.runs.first;
    await phone.plans.saveRevisedWeek(
      plan,
      TrainingWeek(
        skeletonIndex: 2,
        sessions: <PlannedSession>[
          PlannedSession(
            weekday: moved.weekday,
            kind: SessionKind.easy,
            distanceMeters: 3210,
          ),
          ...week.sessions.skip(1),
        ],
      ),
    );
    await phone.plans.pushesSettled;
    server
      ..lost = null
      ..calls.clear();
    await phone.catchUp();
    expect(server.writes, <String>['POST plan_sessions']);
    final sent = server.calls.last.body! as List<dynamic>;
    expect(sent, isNotEmpty);
    expect(
      <Object?>{for (final row in sent) (row as Map)['week_number']},
      <int>{2},
    );
    await whole();
  });

  group('what became of a session', () {
    Map<String, dynamic> row() => server
        .rows('plan_sessions')
        .singleWhere((r) => r['id'] == 'plan-1000-w2-d2');

    test('goes up when its upload was lost', () async {
      final plan = await train();
      server.lost = (_) => true;
      await phone.plans.markToday(plan, SessionStatus.skipped);
      await phone.plans.pushesSettled;
      server.lost = null;
      expect(row()['status'], 'completed');
      await phone.catchUp();
      expect(row()['status'], 'skipped');
      await whole();
    });

    test('and so does taking it back', () async {
      final plan = await train();
      server.lost = (_) => true;
      await phone.plans.markToday(plan, SessionStatus.planned);
      await phone.plans.pushesSettled;
      server.lost = null;
      await phone.catchUp();
      expect(row()['status'], 'planned');
      expect(row()['status_at'], isNull);
    });

    test('but not over one made later on another phone', () async {
      await train();
      row().addAll(<String, dynamic>{
        'status': 'skipped',
        'status_at': DateTime.now()
            .add(const Duration(hours: 1))
            .toUtc()
            .toIso8601String(),
      });
      server.calls.clear();
      await phone.catchUp();
      expect(server.writes, isEmpty);
      expect(row()['status'], 'skipped');
    });
  });

  test('a plan made since on another phone is left as it is', () async {
    await train();
    final other = newPhone();
    await other.plans.create(profile);
    await other.plans.pushesSettled;
    server.calls.clear();
    await phone.catchUp();
    expect(server.writes, isEmpty);
    expect(
      <Object?>[for (final p in server.rows('plans')) (p['id'], p['status'])],
      <Object?>[('plan-1000', 'superseded'), ('plan-2000', 'active')],
    );
  });

  test('a plan that replaced one while there was no signal does so', () async {
    await train();
    final other = newPhone();
    await other.restore();
    server.lost = (_) => true;
    await other.plans.create(profile);
    await other.plans.pushesSettled;
    server.lost = null;
    await other.catchUp();
    expect(
      <Object?>[for (final p in server.rows('plans')) (p['id'], p['status'])],
      <Object?>[('plan-1000', 'superseded'), ('plan-2000', 'active')],
    );
  });

  test('a summary written later on another phone is kept', () async {
    await train();
    final other = newPhone()..now = tuesday.add(const Duration(days: 1));
    await other.memory.replaceSummary('Moved to evenings.');
    await phone.catchUp();
    expect(server.rows('summaries').single['summary'], 'Moved to evenings.');
  });

  test('turns past their time are not sent again', () async {
    await train();
    await BackupEraser(client: client).eraseAll();
    phone.now = tuesday.add(const Duration(days: 181));
    await phone.catchUp();
    expect(server.held.keys, isNot(contains('turns')));
    expect(server.held.keys, isNot(contains('conversations')));
  });

  test("Lift's memory is not touched", () async {
    final lift = <String, dynamic>{
      'user_id': 'sam',
      'app': 'lift',
      'summary': 'Benches on Mondays.',
      'updated_at': '2020-01-01T00:00:00Z',
    };
    server.rows('summaries').add(lift);
    await train();
    await phone.catchUp();
    expect(server.rows('summaries'), hasLength(2));
    expect(server.rows('summaries').first, lift);
  });

  group('nothing is asked or sent', () {
    test('without consent', () async {
      await train();
      for (final answer in <BackupConsent>[
        BackupConsent.unknown,
        BackupConsent.declined,
      ]) {
        await phone.consent.write(answer);
        server.calls.clear();
        await phone.catchUp();
        expect(server.calls, isEmpty);
      }
    });

    test('by a phone with no plan and nothing said', () async {
      await phone.catchUp();
      expect(server.calls, isEmpty);
    });
  });

  /// Runs a catch-up from nothing, and [leave] when the nth write arrives.
  Future<void> interrupted(int nth, Future<void> Function() leave) async {
    await train();
    await BackupEraser(client: client).eraseAll();
    Future<void>? left;
    var writes = 0;
    server.onCall = (call) async {
      if (call.method != 'POST' || ++writes != nth) return;
      left = leave();
      // Long enough for the leaving to have begun.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    };
    await phone.catchUp();
    expect(left, isNotNull);
    await left;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    server.onCall = null;
  }

  for (final nth in <int>[1, 2, 4, 6]) {
    test('backup turned off at write $nth leaves nothing behind', () async {
      await interrupted(nth, () async {
        await phone.consent.write(BackupConsent.declined);
        await BackupEraser(client: client).eraseAll();
      });
      expect(server.held, isEmpty);
    });

    test('the account deleted at write $nth leaves nothing behind', () async {
      await interrupted(nth, () async {
        await DeleterThatStopsUploads(
          _Deleted(server),
          client: client,
        ).deleteAccount(scope: DeletionScope.everything);
      });
      expect(server.held, isEmpty);
    });

    test('nothing goes to an account that signs in at write $nth', () async {
      await interrupted(nth, () async {
        phone.plans.accountChanged();
        phone.memory.accountChanged();
        await client.auth.signOut(scope: SignOutScope.local);
        await FakePostgrest.signIn(client, 'alex');
      });
      for (final table in server.held.keys) {
        expect(
          server.rows(table).map((r) => r['user_id']),
          everyElement('sam'),
        );
      }
    });
  }
}

class _Deleted implements AccountDeleter {
  _Deleted(this._server);

  final RowServer _server;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async {
    for (final table in _server.held.keys) {
      _server.rows(table).clear();
    }
    return const AccountDeletionResult(accountDeleted: true);
  }
}
