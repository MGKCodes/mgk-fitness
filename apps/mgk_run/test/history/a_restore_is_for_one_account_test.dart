import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/history/data/supabase_restore.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';

/// **A restore is many reads, and the account can sign out between any two**
/// (ADR-0035). What it was still fetching must not land on a phone that has
/// since been erased.
void main() {
  late AppDatabase db;
  late FakePostgrest server;
  late SupabaseClient client;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = await FakePostgrest.start();
    client = await server.client(userId: 'sam');
    server.rows.addAll(<String, List<Map<String, Object?>>>{
      'runs': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'run-1',
          'started_at': '2026-12-01T07:00:00Z',
          'duration_s': 1800,
          'distance_m': 5000,
          'source': 'gps',
          'type': 'outdoor',
        },
      ],
      'run_points': <Map<String, Object?>>[
        <String, Object?>{
          'seq': 0,
          'lat': 1.0,
          'lng': 1.0,
          'accuracy_m': 5,
          'recorded_at': '2026-12-01T07:00:00Z',
        },
      ],
      'run_splits': <Map<String, Object?>>[
        <String, Object?>{'seq': 0, 'distance_m': 1000, 'duration_s': 360},
      ],
      'plans': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'plan-1',
          'start_date': '2026-12-07',
          'weeks': 1,
          'current_weekly_m': 20000,
          'longest_recent_m': 8000,
          'days_per_week': 3,
          'available_weekdays': <int>[1, 3, 6],
          'status': 'active',
        },
      ],
      'summaries': <Map<String, Object?>>[
        <String, Object?>{
          'summary': 'Sore knee.',
          'updated_at': '2026-12-01T07:00:00Z',
        },
      ],
      'conversations': <Map<String, Object?>>[
        <String, Object?>{
          'id': 'talk-1',
          'started_at': '2026-12-01T07:00:00Z',
          'last_turn_at': '2026-12-01T07:00:00Z',
        },
      ],
      'turns': <Map<String, Object?>>[
        <String, Object?>{
          'conversation_id': 'talk-1',
          'seq': 0,
          'role': 'user',
          'body': 'My knee is sore.',
          'created_at': '2026-12-01T07:00:00Z',
        },
      ],
    });
  });
  tearDown(() async {
    await client.dispose();
    await server.close();
    await db.close();
  });

  Future<List<String>> onThePhone() async => <String>[
    for (final table in db.allTables)
      if ((await db.select(table).get()).isNotEmpty) table.actualTableName,
  ];

  Future<void> restore() => SupabaseRestore(
    db: db,
    consent: InMemoryBackupConsent(BackupConsent.granted),
    client: client,
  ).restoreAll();

  test('everything comes back while the account stays', () async {
    await restore();
    expect(
      await onThePhone(),
      unorderedEquals(<String>[
        'runs',
        'run_points',
        'run_splits',
        'plans',
        'coach_summaries',
        'coach_conversations',
        'coach_turns',
      ]),
    );
  });

  for (final during in <String>[
    'runs',
    'run_points',
    'run_splits',
    'plans',
    'plan_weeks',
    'plan_sessions',
    'summaries',
    'conversations',
    'turns',
  ]) {
    test('signed out and erased while $during is fetched', () async {
      server.onCall = (call) async {
        if (call.table != during) return;
        server.onCall = null;
        await client.auth.signOut(scope: SignOutScope.local);
        await db.transaction(() async {
          for (final table in db.allTables.toList().reversed) {
            await db.delete(table).go();
          }
        });
      };
      await restore();
      expect(await onThePhone(), isEmpty);
    });
  }

  test('nor for the account that signed in instead', () async {
    server.onCall = (call) async {
      if (call.table != 'plans') return;
      server.onCall = null;
      await client.auth.recoverSession(
        jsonEncode(<String, Object?>{
          'access_token': 'another',
          'token_type': 'bearer',
          'user': <String, Object?>{
            'id': 'alex',
            'aud': 'authenticated',
            'created_at': '2026-09-01T00:00:00Z',
            'app_metadata': <String, Object?>{},
            'user_metadata': <String, Object?>{},
          },
        }),
      );
      expect(client.auth.currentUser!.id, 'alex');
    };
    await restore();
    expect(await onThePhone(), isNot(contains('plans')));
    expect(await onThePhone(), isNot(contains('coach_turns')));
  });
}
