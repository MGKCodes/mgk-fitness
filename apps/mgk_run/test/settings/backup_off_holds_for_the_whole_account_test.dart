import 'dart:async';
import 'dart:io';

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
import 'package:mgk_run/src/features/settings/data/file_backup_answer_notes.dart';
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
    if (to.allowsBackup) return sendWhatIsMissing();
    if (consent case final AccountBackupConsent account) {
      await account.deleteStored(eraser.eraseAll);
    } else {
      await eraser.eraseAll();
    }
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
      if (await account.check() == BackupAnswerCheck.deleteOwed) {
        await account.deleteStored(eraser.eraseAll);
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

/// An answer that never gets written.
class _Stuck implements BackupConsentStore {
  _Stuck(this._inner);

  final BackupConsentStore _inner;

  @override
  Future<BackupConsent> read() => _inner.read();

  @override
  Future<void> write(BackupConsent consent) => Completer<void>().future;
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
    BackupConsentStore? onDisk,
    BackupAnswerNotes? notes,
  }) async {
    final client = await server.client(userId: user);
    clients.add(client);
    BackupConsentStore consent = onDisk ?? InMemoryBackupConsent(said);
    if (!isOld) {
      final account = consent = AccountBackupConsent(
        phone: consent,
        account: SupabaseAccountBackup(client: client),
        notes: notes ?? InMemoryBackupAnswerNotes(),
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

  test('refused while it is being turned on is not failing either', () async {
    final a = await phone('a');
    final b = await phone('b');
    await b.run('run-b');
    await a.turn(BackupConsent.declined);
    final refusing = _Phone.settle(b.runs.pushRun('run-b'));
    final on = b.turn(BackupConsent.granted);
    await refusing;
    await on;
    expect((await b.health.read()).isFailing, isFalse);
    expect(await b.consent.read(), BackupConsent.granted);
    expect(held(), isNotEmpty);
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

  group('what is stored is deleted in the end', () {
    late Directory dir;
    late BackupConsentStore onDisk;
    late BackupAnswerNotes notes;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('answers');
      onDisk = InMemoryBackupConsent(BackupConsent.granted);
      notes = FileBackupAnswerNotes(directory: () async => dir);
    });
    tearDown(() => dir.delete(recursive: true));

    /// The same phone, with the app opened again.
    Future<_Phone> opened() => phone('a', onDisk: onDisk, notes: notes);

    test('when the off arrived and its answer was lost', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server
        ..unheard = ((call) => call.table == 'backup_answers')
        ..lost = (call) => call.method == 'DELETE';
      await a.turn(BackupConsent.declined);
      expect(server.rows('backup_answers').single['is_on'], isFalse);
      expect(held(), isNotEmpty);
      expect(await a.account.deleteIsOwed(), isTrue);

      server.unheard = null;
      server.lost = null;
      final again = await opened();
      await again.open();
      expect(held(), isEmpty);
      expect(await again.account.deleteIsOwed(), isFalse);
    });

    test('when the off arrived late and the delete then failed', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => true;
      await a.turn(BackupConsent.declined);
      server.lost = (call) => call.method == 'DELETE';
      for (var i = 0; i < 2; i++) {
        await a.open();
        expect(held(), isNotEmpty);
        expect(await a.account.deleteIsOwed(), isTrue);
      }
      server.lost = null;
      final again = await opened();
      await again.open();
      expect(held(), isEmpty);
      server.calls.clear();
      await again.open();
      expect(server.calls, isEmpty, reason: 'nothing is owed any more');
    });

    test('unless backup is turned on again first, here', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => call.method == 'DELETE';
      await a.turn(BackupConsent.declined);
      server.lost = null;
      await a.turn(BackupConsent.granted);
      server.calls.clear();
      await (await opened()).open();
      expect(server.writes, isEmpty);
      expect(held(), isNotEmpty);
    });

    test('or on another phone', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => call.method == 'DELETE';
      await a.turn(BackupConsent.declined);
      server.lost = null;
      final b = await phone('b', said: BackupConsent.unknown);
      await b.consent.write(BackupConsent.granted);
      await a.open();
      expect(held(), isNotEmpty);
      expect(await a.account.deleteIsOwed(), isFalse);
    });

    test('though the app was closed before the off was written', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      // Closed at the moment the phone's own answer is written.
      final closed = await phone('a', onDisk: _Stuck(onDisk), notes: notes);
      unawaited(closed.consent.write(BackupConsent.declined));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await onDisk.read(), BackupConsent.granted);

      final again = await opened();
      expect(await again.consent.read(), BackupConsent.declined);
      await again.open();
      expect(await onDisk.read(), BackupConsent.declined);
      expect(held(), isEmpty);
      expect(server.rows('backup_answers').single['is_on'], isFalse);
    });

    test('though a look at the account was under way', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      final answered = Completer<void>();
      server.onCall = (call) => call.table == 'backup_answers'
          ? answered.future
          : Future<void>.value();
      final look = a.account.check();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final off = a.turn(BackupConsent.declined);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await onDisk.read(), BackupConsent.declined);
      expect((await notes.read())['sam']!.unsent, isFalse);
      answered.complete();
      await look;
      await off;
      expect(held(), isEmpty);
      expect(server.rows('backup_answers').single['is_on'], isFalse);
    });

    test('though it was turned on again with no signal in between', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server
        ..unheard = ((call) => call.table == 'backup_answers')
        ..lost = (call) => call.method == 'DELETE';
      await a.turn(BackupConsent.declined);
      server
        ..unheard = null
        ..lost = (call) => true;
      await a.consent.write(BackupConsent.granted);
      expect(await a.consent.read(), BackupConsent.granted);
      server.lost = null;

      // The off that got there is the last the account heard.
      final again = await opened();
      server.lost = (call) => call.method == 'DELETE';
      await again.open();
      expect(await again.consent.read(), BackupConsent.declined);
      expect(await again.account.deleteIsOwed(), isTrue);
      expect(
        await again.account.turnedOffElsewhere(),
        isFalse,
        reason: 'it was turned off here',
      );
      server.lost = null;
      await again.open();
      expect(held(), isEmpty);
      expect(await again.account.deleteIsOwed(), isFalse);
      expect(await again.account.turnedOffElsewhere(), isFalse);
    });

    test('unless the on gets there in the end', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => true;
      await a.turn(BackupConsent.declined);
      await a.consent.write(BackupConsent.granted);
      expect((await notes.read())['sam']!.deleteOwed, isTrue);
      server.lost = null;
      server.calls.clear();
      await (await opened()).open();
      expect(server.writes, <String>['POST backup_answers']);
      expect(held(), isNotEmpty);
      expect((await notes.read())['sam']!.deleteOwed, isFalse);
    });

    test('and never from an account that signed in meanwhile', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => call.method == 'DELETE';
      await a.turn(BackupConsent.declined);
      server.lost = null;
      server.rows('runs').add(<String, dynamic>{
        'id': 'run-alex',
        'user_id': 'alex',
      });
      // A request still on its way, which the delete waits for.
      final client = clients.last;
      final landed = Completer<void>();
      final upload = Uploads.of(client).begin()!;
      unawaited(_Phone.settle(upload.send(() => landed.future)));
      final again = a.open();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await client.auth.signOut(scope: SignOutScope.local);
      await FakePostgrest.signIn(client, 'alex');
      server.calls.clear();
      landed.complete();
      await again;
      expect(server.rows('runs'), hasLength(2));
      expect(server.writes, isEmpty);
      expect((await notes.read())['sam']!.deleteOwed, isTrue);
    });

    test('nor called gone when the account left half way', () async {
      final a = await opened();
      await a.train('a');
      await a.open();
      final client = clients.last;
      server.onCall = (call) async {
        if (call.method != 'DELETE') return;
        server.onCall = null;
        await client.auth.signOut(scope: SignOutScope.local);
        await FakePostgrest.signIn(client, 'alex');
      };
      server.calls.clear();
      await a.turn(BackupConsent.declined);
      expect(
        server.writes.where((write) => write.startsWith('DELETE')),
        hasLength(1),
      );
      expect((await notes.read())['sam']!.deleteOwed, isTrue);
    });

    test('though somebody else used the phone in between', () async {
      final a = await opened();
      await a.run('run-a');
      await a.open();
      server.lost = (call) => true;
      await a.turn(BackupConsent.declined);
      server.lost = null;
      // Signed out and erased, and then Alex's.
      final client = clients.last;
      await client.auth.signOut(scope: SignOutScope.local);
      await a.consent.write(BackupConsent.unknown);
      await FakePostgrest.signIn(client, 'alex');
      await a.consent.write(BackupConsent.granted);
      await a.account.check();
      expect(server.rows('backup_answers').single['user_id'], 'alex');
      expect(held(), isNotEmpty, reason: "Alex's session deletes only Alex's");

      await client.auth.signOut(scope: SignOutScope.local);
      await a.consent.write(BackupConsent.unknown);
      await FakePostgrest.signIn(client, 'sam');
      await a.open();
      expect(held(), isEmpty);
    });
  });

  group('an off made with no signal counts', () {
    /// A turns backup off with no signal, and B's rows are up when it is back.
    Future<(_Phone, _Phone)> reconnected({
      required bool bTurnsItOnLater,
    }) async {
      final a = await phone('a');
      final b = await phone('b', said: BackupConsent.unknown);
      await a.run('run-a');
      await a.open();
      await b.run('run-b');
      if (!bTurnsItOnLater) await b.turn(BackupConsent.granted);
      server.lost = (call) => true;
      await a.turn(BackupConsent.declined);
      server.lost = null;
      if (bTurnsItOnLater) await b.turn(BackupConsent.granted);
      expect(server.rows('runs'), hasLength(2));
      await a.open();
      return (a, b);
    }

    for (final bool later in <bool>[false, true]) {
      test('though another phone turned it on '
          '${later ? 'after it, which is the cost' : 'before it'}', () async {
        final (a, b) = await reconnected(bTurnsItOnLater: later);
        expect(held(), isEmpty);
        expect(server.rows('backup_answers').single['is_on'], isFalse);
        expect(await a.consent.read(), BackupConsent.declined);

        await b.open();
        expect(await b.consent.read(), BackupConsent.declined);
        expect(await b.account.turnedOffElsewhere(), isTrue);
        expect(held(), isEmpty);
        // Nothing leaves either phone.
        expect(
          await a.coached.db.select(a.coached.db.runs).get(),
          hasLength(1),
        );
        expect(
          await b.coached.db.select(b.coached.db.runs).get(),
          hasLength(1),
        );
      });
    }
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
