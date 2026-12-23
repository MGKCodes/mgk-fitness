import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_run/src/features/settings/domain/account_backup.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/src/features/settings/presentation/phone_scope.dart';
import 'package:mgk_run/src/features/onboarding/domain/intro_store.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:mgk_run/src/features/settings/domain/phone_coach_memory.dart';

/// **Deleting the account left the phone ready to put it all back.**
///
/// A successful deletion signed out and said "Your data is deleted". The
/// backup answer on the phone still said yes, so signing back in -- the login
/// is kept whenever Lift holds data -- or creating a new account on the same
/// phone backfilled every deleted run straight back to the server. The screen
/// said nothing about the copy still on the phone, and the login it said was
/// gone was, for every runner who also used Lift, still there.
void main() {
  late FakeAuthRepository auth;
  late InMemoryBackupConsent consent;
  late InMemoryLocalDataOwner owner;
  late _Training training;
  late LocalDataGuard guard;
  late _CoachMemory coach;

  setUp(() {
    auth = FakeAuthRepository(signedIn: true, email: 'alex@example.com');
    consent = InMemoryBackupConsent(BackupConsent.granted);
    owner = InMemoryLocalDataOwner('alex');
    training = _Training();
    coach = _CoachMemory();
    guard = LocalDataGuard(owner: owner, data: training);
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    AccountDeletionResult result = const AccountDeletionResult(
      accountDeleted: false,
      retainedReason: 'other_app_data',
    ),
    AccountDeletionException? failure,
    BackupConsentStore? asked,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DeleteAccountScreen(
          auth: auth,
          deleter: _Deleter(result: result, failure: failure),
          consentStore: asked ?? consent,
          localData: guard,
          coachMemory: coach,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> deleteIt(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pump();
    await tester.tap(find.widgetWithText(MarkPill, "Delete this app's data"));
    await tester.pumpAndSettle();
  }

  testWidgets('the backup answer goes back to unasked', (tester) async {
    // The yes stayed on the phone, and the next sign-in backfilled every
    // deleted run to the server.
    await pumpScreen(tester);
    await deleteIt(tester);

    expect(await consent.read(), BackupConsent.unknown);
  });

  for (final bool deleted in <bool>[true, false]) {
    testWidgets('what the phone knew of the account '
        '${deleted ? 'goes with its login' : 'stays while its login does'}', (
      tester,
    ) async {
      auth.userId = 'alex';
      // An off, and a delete, that never got through.
      const BackupAnswerNote owed = (
        seen: 'stamp 1',
        unsent: false,
        deleteOwed: true,
        offUnheard: false,
        offElsewhere: false,
      );
      final notes = InMemoryBackupAnswerNotes();
      await notes.write(<String, BackupAnswerNote>{'alex': owed, 'sam': owed});
      await pumpScreen(
        tester,
        result: AccountDeletionResult(
          accountDeleted: deleted,
          retainedReason: deleted ? null : 'other_app_data',
        ),
        asked: AccountBackupConsent(
          phone: consent,
          account: _NoSignal(),
          notes: notes,
          signedIn: () => auth.currentUserId,
        ),
      );
      await deleteIt(tester);

      expect((await notes.read()).keys, <String>[if (!deleted) 'alex', 'sam']);
    });
  }

  testWidgets("the phone's copy goes too unless the runner keeps it", (
    tester,
  ) async {
    await pumpScreen(tester);

    final toggle = tester.widget<Switch>(find.byType(Switch));
    expect(toggle.value, isTrue, reason: 'on by default when deleting');
    expect(find.text("Also erase this phone's copy"), findsOneWidget);

    await deleteIt(tester);

    expect(training.erased, 1);
    expect(await owner.read(), isNull);
    expect(find.text('Your data is deleted'), findsOneWidget);
    expect(find.text("This phone's copy has been erased too."), findsOneWidget);
  });

  testWidgets('kept, the screen says so, and the phone is nobody\'s', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your runs, plan and photo stay on this phone'),
      findsOneWidget,
    );

    await deleteIt(tester);

    expect(training.erased, 0);
    expect(coach.forgotten, 1);
    expect(
      await owner.read(),
      isNull,
      reason:
          'the account it belonged to is gone; the runner making a new one '
          'must not be told their own runs are somebody else\'s',
    );
    expect(find.text('Your data is deleted'), findsNothing);
    expect(find.text('Deleted from our servers'), findsOneWidget);
    expect(
      find.textContaining('Your runs, plan and photo are still on this phone'),
      findsOneWidget,
    );
    expect(await consent.read(), BackupConsent.unknown);
  });

  testWidgets('an erase that fails is not reported as done', (tester) async {
    training.failErase = true;
    await pumpScreen(tester);
    await deleteIt(tester);

    expect(find.text('Deleted from our servers'), findsOneWidget);
    expect(
      find.textContaining("This phone's copy could not be erased"),
      findsOneWidget,
    );
    // Nobody's now, so what the coach knew does not wait for the next account.
    expect(coach.forgotten, 1);
    expect(await owner.read(), isNull);
  });

  for (final bool erase in <bool>[false, true]) {
    testWidgets(
      "what the coach knew will not go${erase ? ', nor the rest' : ''}"
      ': the phone is not handed on',
      (tester) async {
        coach.fails = true;
        training.failErase = erase;
        await pumpScreen(tester);
        if (!erase) {
          await tester.tap(find.byType(Switch));
          await tester.pumpAndSettle();
        }
        await deleteIt(tester);

        expect(await owner.read(), 'alex');
        expect(await guard.mayUse('sam'), isFalse, reason: 'asked to erase it');
        expect(
          find.textContaining("This phone's copy could not be erased"),
          findsOneWidget,
        );
        expect(find.textContaining('have been removed from it'), findsNothing);
      },
    );
  }

  testWidgets("this app's keys leave a login that stays, while it is there", (
    tester,
  ) async {
    await pumpScreen(tester);
    await deleteIt(tester);

    expect(auth.runMetadataClears, <bool>[
      true,
    ], reason: 'once, and before signing out -- it needs the session');
    expect(auth.isSignedIn, isFalse);
  });

  testWidgets('and are left alone when the login went with everything', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      result: const AccountDeletionResult(accountDeleted: true),
    );
    await deleteIt(tester);

    expect(auth.runMetadataClears, isEmpty);
    expect(auth.isSignedIn, isFalse);
  });

  testWidgets('a deletion that failed touches nothing on the phone', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      failure: const AccountDeletionException('Try again.'),
    );
    await deleteIt(tester);

    expect(auth.isSignedIn, isTrue);
    expect(await consent.read(), BackupConsent.granted);
    expect(training.erased, 0);
    expect(await owner.read(), 'alex');
    expect(auth.runMetadataClears, isEmpty);
  });

  testWidgets('reached from Privacy & legal, it finds the phone by itself', (
    tester,
  ) async {
    // The legal screen builds this with an auth and a deleter and nothing
    // else. The phone's stores are above the navigator for exactly this.
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PhoneScope(
          phone: PhoneServices(
            consent: consent,
            backupHealth: InMemoryBackupHealth(),
            intro: InMemoryIntroStore(done: true),
            localData: guard,
            coachMemory: coach,
          ),
          child: child!,
        ),
        home: DeleteAccountScreen(
          auth: auth,
          deleter: _Deleter(
            result: const AccountDeletionResult(accountDeleted: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await deleteIt(tester);

    expect(await consent.read(), BackupConsent.unknown);
    expect(training.erased, 1);
  });
}

class _Deleter implements AccountDeleter {
  _Deleter({required this.result, this.failure});

  final AccountDeletionResult result;
  final AccountDeletionException? failure;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async {
    final failure = this.failure;
    if (failure != null) throw failure;
    return result;
  }
}

class _NoSignal extends Fake implements AccountBackupStore {}

class _CoachMemory implements PhoneCoachMemory {
  int forgotten = 0;
  bool fails = false;

  @override
  Future<void> forget() async {
    if (fails) throw StateError('disk');
    forgotten++;
  }
}

class _Training implements LocalTrainingData {
  bool hasTraining = true;
  bool failErase = false;
  int erased = 0;

  @override
  Future<bool> isEmpty() async => !hasTraining;

  @override
  Future<void> eraseAll() async {
    if (failErase) throw StateError('disk');
    erased++;
    hasTraining = false;
  }
}
