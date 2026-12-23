import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/core/supabase/uploads.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/history/data/consented_run_backup.dart';
import 'package:mgk_run/src/features/history/data/reported_run_backup.dart';
import 'package:mgk_run/src/features/history/data/supabase_run_backup.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/data/supabase_account_backup.dart';
import 'package:mgk_run/src/features/settings/domain/account_backup.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/coached_phone.dart';
import '../support/fake_postgrest.dart';
import '../support/row_server.dart';

/// A phone as the app wires one, runs included.
class _Phone {
  _Phone(SupabaseClient client, {BackupConsentStore? consent, String id = 'a'})
    : consent = consent ?? InMemoryBackupConsent(BackupConsent.granted) {
    coached = CoachedPhone(
      client,
      DateTime(2026, 12, 21, 9),
      made: 'plan-$id',
      consent: this.consent,
    );
    runs = ConsentedRunBackup(
      inner: ReportedRunBackup(
        inner: SupabaseRunBackup(db: coached.db, client: client),
        health: health,
      ),
      consent: this.consent,
    );
    eraser = BackupEraser(client: client);
  }

  final BackupConsentStore consent;
  final InMemoryBackupHealth health = InMemoryBackupHealth();
  late final CoachedPhone coached;
  late final ConsentedRunBackup runs;
  late final BackupEraser eraser;

  AccountBackupConsent get account => consent as AccountBackupConsent;

  /// What the backup screen's switch does.
  Future<void> turn(BackupConsent to) async {
    await consent.write(to);
    to.allowsBackup ? await sendWhatIsMissing() : await eraser.eraseAll();
  }

  Future<void> sendWhatIsMissing() async {
    await settle(runs.backfill());
    await coached.catchUp();
  }

  /// What the shell does at launch, in its order
  /// (`test/home/backup_turned_off_on_another_phone_test.dart` holds the shell
  /// to it).
  Future<void> open() async {
    if (consent case final AccountBackupConsent account) {
      if (await account.check() == BackupAnswerCheck.offArrived) {
        await eraser.eraseAll();
      }
    }
    await sendWhatIsMissing();
  }

  Future<void> run(String id) async {
    final at = DateTime.utc(2026, 12, 1, 7);
    await coached.db.upsertRun(
      RunsCompanion.insert(
        id: id,
        startedAt: at,
        endedAt: Value(at.add(const Duration(minutes: 30))),
        durationS: 1800,
        distanceM: 5000,
        source: 'gps',
        type: 'outdoor',
      ),
    );
    await coached.db.restoreRunPoints(<RunPointsCompanion>[
      for (var i = 0; i < 3; i++)
        RunPointsCompanion.insert(
          runId: id,
          seq: i,
          lat: 1,
          lng: 1,
          accuracyM: 5,
          timestamp: at.add(Duration(seconds: i)),
        ),
    ]);
    await coached.db.replaceRunSplits(id, <RunSplitsCompanion>[
      RunSplitsCompanion.insert(
        runId: id,
        seq: 0,
        distanceM: 1000,
        durationS: 360,
      ),
    ]);
  }

  /// A run, a plan, a conversation and what the coach keeps of it.
  Future<void> train(String id) async {
    await run('run-$id');
    await coached.plans.create(
      RunnerProfile(
        goalDistanceMeters: 10000,
        eventDate: DateTime(2027, 4, 4),
        currentWeeklyMeters: 30000,
        longestRecentMeters: 12000,
        daysPerWeek: 4,
        availableWeekdays: const <int>{2, 4, 6, 7},
        injuryNotes: 'left knee',
      ),
    );
    await coached.memory.appendTurn(
      conversationId: 'talk-$id',
      role: CoachRole.user,
      text: 'My knee is sore.',
    );
    await coached.memory.replaceSummary('Sore knee.');
    await coached.plans.pushesSettled;
  }

  static Future<void> settle(Future<Object?> push) async {
    try {
      await push;
    } on Object {
      // As the app's callers do.
    }
  }
}

/// **Off on one phone is off for the account** (ADR-0054).
///
/// Consent was each phone's alone, so an old phone with a yes of its own put
/// back everything the newer one had just had deleted.
void main() {
  late RowServer server;
  final clients = <SupabaseClient>[];
  final phones = <_Phone>[];

  setUp(() async => server = await RowServer.start());
  tearDown(() async {
    for (final phone in phones) {
      await phone.coached.db.close();
    }
    for (final client in clients) {
      await client.dispose();
    }
    phones.clear();
    clients.clear();
    await server.close();
  });

  Future<_Phone> phone(
    String id, {
    BackupConsent said = BackupConsent.granted,
    bool isOld = false,
    String user = 'sam',
  }) async {
    final client = await server.client(userId: user);
    clients.add(client);
    BackupConsentStore consent = InMemoryBackupConsent(said);
    if (!isOld) {
      final account = consent = AccountBackupConsent(
        phone: consent,
        account: SupabaseAccountBackup(client: client),
        notes: InMemoryBackupAnswerNotes(),
        signedIn: () => client.auth.currentUser?.id,
        // The client asks again, more slowly each time, for longer than this.
        timeout: const Duration(seconds: 1),
      );
      Uploads.of(client).whenRefused = account.isOff;
    }
    final made = _Phone(client, consent: consent, id: id);
    phones.add(made);
    return made;
  }

  Map<String, int> held() =>
      <String, int>{...server.held}..remove('backup_answers');

  const everything = <String>[
    'conversations',
    'plan_sessions',
    'plan_weeks',
    'plans',
    'run_points',
    'run_splits',
    'runner_profiles',
    'runs',
    'summaries',
    'turns',
  ];

  List<String> uploads() => <String>[
    for (final write in server.writes)
      if (!write.endsWith('backup_answers') && !write.startsWith('DELETE'))
        write,
  ];

  test('another phone does not put it back', () async {
    final a = await phone('a');
    final b = await phone('b');
    await a.train('a');
    await a.open();
    await b.train('b');
    await b.open();

    await a.turn(BackupConsent.declined);
    expect(held(), isEmpty);

    server.calls.clear();
    await b.open();
    expect(uploads(), isEmpty);
    expect(held(), isEmpty);
    expect(await b.consent.read(), BackupConsent.declined);
    expect(await b.account.turnedOffElsewhere(), isTrue);
    expect((await b.health.read()).isFailing, isFalse);

    // Told, and not told again by the next launch.
    await b.account.told();
    await b.open();
    expect(await b.account.turnedOffElsewhere(), isFalse);
    // And the one that turned it off is told nothing.
    await a.open();
    expect(await a.account.turnedOffElsewhere(), isFalse);

    // Kept on the phone, and sent when it is asked to be.
    await b.turn(BackupConsent.granted);
    expect(held().keys.toList()..sort(), everything);
    expect(server.rows('runs').single['id'], 'run-b');
    // On there is not on here: A said no.
    server.calls.clear();
    await a.open();
    expect(uploads(), isEmpty);
  });

  test('what it sends before it has heard is refused, not failing', () async {
    final a = await phone('a');
    final b = await phone('b');
    await b.train('b');
    await a.turn(BackupConsent.declined);

    // B is open already and finishes a run.
    await _Phone.settle(b.runs.pushRun('run-b'));
    expect(server.refused, hasLength(1));
    expect((await b.health.read()).isFailing, isFalse);
    expect(await b.consent.read(), BackupConsent.declined);
    expect(await b.account.turnedOffElsewhere(), isTrue);

    server.calls.clear();
    await b.sendWhatIsMissing();
    expect(server.calls, isEmpty);
  });

  test(
    'a row sent while the stored copy is being deleted is refused',
    () async {
      final a = await phone('a');
      final b = await phone('b');
      await a.train('a');
      await a.open();
      await b.run('run-b');
      server.onCall = (call) async {
        if (call.method != 'DELETE' || call.table != 'plans') return;
        server.onCall = null;
        await _Phone.settle(b.runs.pushRun('run-b'));
      };
      await a.turn(BackupConsent.declined);
      expect(server.onCall, isNull);
      expect(held(), isEmpty);
    },
  );

  test('off and on again on one phone puts everything back', () async {
    final a = await phone('a');
    await a.train('a');
    await a.open();
    final before = held();
    expect(before.keys.toList()..sort(), everything);
    await a.turn(BackupConsent.declined);
    expect(held(), isEmpty);
    await a.turn(BackupConsent.granted);
    expect(held(), before);
    expect(server.refused, isEmpty);
    await a.open();
    expect(await a.consent.read(), BackupConsent.granted);
  });

  test('no signal at launch changes nothing', () async {
    final a = await phone('a');
    final b = await phone('b');
    await b.train('b');
    await a.turn(BackupConsent.declined);
    server.lost = (call) => true;
    expect(await b.account.check(), BackupAnswerCheck.nothing);
    expect(await b.consent.read(), BackupConsent.granted);
    expect(await b.account.turnedOffElsewhere(), isFalse);

    // The answer alone is lost: what is sent is still refused.
    server.lost = (call) => call.table == 'backup_answers';
    await b.open();
    expect(held(), isEmpty);
    server.lost = null;
    await b.open();
    expect(await b.consent.read(), BackupConsent.declined);
    expect(held(), isEmpty);
  });

  test('turned off with no signal, it is off when there is some', () async {
    final a = await phone('a');
    final b = await phone('b');
    await a.train('a');
    await a.open();
    server.lost = (call) => true;
    await a.turn(BackupConsent.declined);
    expect(await a.consent.read(), BackupConsent.declined);
    server.lost = null;
    expect(held(), isNotEmpty);

    await a.open();
    expect(held(), isEmpty);
    await b.open();
    expect(await b.consent.read(), BackupConsent.declined);
  });

  test('a no on a new phone does not end the backup of the old one', () async {
    final a = await phone('a');
    await a.train('a');
    await a.open();
    final b = await phone('b', said: BackupConsent.unknown);
    await b.consent.write(BackupConsent.declined);
    await a.open();
    expect(await a.consent.read(), BackupConsent.granted);
    expect(server.rows('backup_answers'), isEmpty);
  });

  test('and a yes on a new phone turns it on again', () async {
    final a = await phone('a');
    await a.turn(BackupConsent.declined);
    final b = await phone('b', said: BackupConsent.unknown);
    await b.train('b');
    await b.turn(BackupConsent.granted);
    expect(held().keys.toList()..sort(), everything);
  });

  test("another account's phone, and Lift's rows, are not touched", () async {
    final a = await phone('a');
    final alex = await phone('x', user: 'alex');
    await alex.train('x');
    await a.turn(BackupConsent.declined);
    await alex.open();
    expect(held().keys.toList()..sort(), everything);
    expect(await alex.consent.read(), BackupConsent.granted);

    await clients.first.schema('coach').from('conversations').upsert(
      <String, dynamic>{'id': 'lift-1', 'user_id': 'sam', 'app': 'lift'},
    );
    expect(server.refused, isEmpty);
  });

  test('a server without the table allows it', () async {
    server.keepsAnswers = false;
    final a = await phone('a');
    await a.train('a');
    await a.open();
    expect(held().keys.toList()..sort(), everything);
    await a.turn(BackupConsent.declined);
    expect(held(), isEmpty);
    expect(await a.consent.read(), BackupConsent.declined);
    await a.turn(BackupConsent.granted);
    expect(held().keys.toList()..sort(), everything);
  });

  test('1.1.0 is as it was until a newer phone turns backup off', () async {
    final old = await phone('old', isOld: true);
    await old.train('old');
    await old.open();
    expect(held().keys.toList()..sort(), everything);
    expect(server.refused, isEmpty);
    // Its own switch, off and on, never meets the answer.
    await old.turn(BackupConsent.declined);
    expect(held(), isEmpty);
    await old.turn(BackupConsent.granted);
    expect(held().keys.toList()..sort(), everything);
    expect((await old.health.read()).isFailing, isFalse);

    final a = await phone('a');
    await a.turn(BackupConsent.declined);
    await old.open();
    expect(held(), isEmpty);
    expect((await old.health.read()).isFailing, isTrue);
  });

  test('signing in as somebody else starts from what they said', () async {
    final a = await phone('a');
    await a.turn(BackupConsent.declined);
    final b = await phone('b');
    await b.account.check();
    expect(await b.account.turnedOffElsewhere(), isTrue);
    await FakePostgrest.signIn(clients.last, 'alex');
    expect(await b.account.turnedOffElsewhere(), isFalse);
  });
}
