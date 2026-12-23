import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/history/domain/run_writer.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/domain/account_backup.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The shell learns that backup was turned off on another phone before it
/// sends or restores anything, and says so once (ADR-0054).
void main() {
  late List<String> done;
  late bool erases;
  late FakeAuthRepository auth;
  late _Account account;
  late InMemoryBackupConsent phone;
  AccountBackupConsent? made;

  /// Made inside the test, whose clock its futures have to be on.
  AccountBackupConsent consent() => made ??= AccountBackupConsent(
    phone: phone,
    account: account,
    notes: InMemoryBackupAnswerNotes(),
    signedIn: () => 'sam',
  );

  setUp(() {
    done = <String>[];
    erases = true;
    auth = FakeAuthRepository(signedIn: true, email: 'sam@example.com')
      ..userId = 'sam';
    account = _Account(done);
    phone = InMemoryBackupConsent(BackupConsent.granted);
    made = null;
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // Nothing of the last launch, its open pages included.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          key: UniqueKey(),
          auth: auth,
          planBackup: _Plans(done, consent()),
          restore: _Restore(done, consent()),
          eraser: _Eraser(done, () => erases),
          consentStore: consent(),
          historySource: () async => const <RunSummary>[],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in const <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  Finder told() => find.text(kBackupOffElsewhere);

  testWidgets('the answer is asked for before anything moves', (tester) async {
    await launch(tester);
    expect(done, <String>['ask', 'restore yes', 'plans yes']);
  });

  testWidgets('off, nothing is sent, and the runner is told once', (
    tester,
  ) async {
    account.answer = (on: false, setAt: '1');
    await launch(tester);
    expect(done, <String>['ask', 'restore no', 'plans no']);
    expect(await phone.read(), BackupConsent.declined);

    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(told(), findsOneWidget);
    expect(find.textContaining('Could not reach the server'), findsNothing);

    Future<void> openTheSwitch() async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final row = find.text('Back up my data');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    Future<void> leaveTheSwitch() async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await openTheSwitch();
    expect(told(), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    await leaveTheSwitch();
    expect(told(), findsNothing);
    await openTheSwitch();
    expect(told(), findsNothing);
    await leaveTheSwitch();

    // Nor by the next launch.
    await launch(tester);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(told(), findsNothing);
  });

  testWidgets('learned when the app comes back to the front', (tester) async {
    await launch(tester);
    account.answer = (on: false, setAt: '1');
    await comeBack(tester);
    expect(await phone.read(), BackupConsent.declined);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(told(), findsOneWidget);
  });

  testWidgets('no signal at launch changes nothing', (tester) async {
    account
      ..answer = (on: false, setAt: '1')
      ..offline = true;
    await launch(tester);
    expect(done, <String>['ask', 'restore yes', 'plans yes']);
    expect(await phone.read(), BackupConsent.granted);
    expect(told(), findsNothing);
  });

  testWidgets('an off that had no signal deletes what is stored when it does', (
    tester,
  ) async {
    account.offline = true;
    await consent().write(BackupConsent.declined);
    done.clear();
    account.offline = false;
    await launch(tester);
    expect(done, <String>['told off', 'erase', 'restore no', 'plans no']);
    expect(told(), findsNothing);
  });

  testWidgets('a delete that fails is said, and tried again', (tester) async {
    erases = false;
    account.offline = true;
    await consent().write(BackupConsent.declined);
    account.offline = false;
    await launch(tester);
    expect(done, contains('erase'));

    Future<void> openTheSwitch() async {
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final row = find.text('Back up my data');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    await openTheSwitch();
    expect(find.text(kStoredDataNotRemovedYet), findsOneWidget);

    done.clear();
    erases = true;
    await launch(tester);
    expect(done, contains('erase'));
    await openTheSwitch();
    expect(find.text(kStoredDataNotRemovedYet), findsNothing);

    done.clear();
    await launch(tester);
    expect(done, isNot(contains('erase')));
  });

  testWidgets('turned off by hand with no signal, the switch says so', (
    tester,
  ) async {
    erases = false;
    await launch(tester);
    account.offline = true;
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Back up my data');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.text(kStoredDataNotRemovedYet), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('turned off by hand, it deletes for nobody who signs in '
      'meanwhile', (tester) async {
    await launch(tester);
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Back up my data');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    account.telling = () => auth.userId = 'alex';
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(done, contains('told off'));
    expect(done, isNot(contains('erase')));
  });

  testWidgets('a phone with no yes asks nothing', (tester) async {
    await phone.write(BackupConsent.declined);
    await launch(tester);
    expect(done, isNot(contains('ask')));
  });
}

class _Account implements AccountBackupStore {
  _Account(this.done);

  final List<String> done;
  AccountBackupAnswer? answer;
  bool offline = false;

  /// Called as the answer is told.
  void Function()? telling;

  @override
  Future<AccountBackupAnswer?> read(String account) async {
    done.add('ask');
    if (offline) throw StateError('no signal');
    return answer;
  }

  @override
  Future<AccountBackupAnswer?> write(String account, {required bool on}) async {
    if (offline) throw StateError('no signal');
    telling?.call();
    done.add('told ${on ? 'on' : 'off'}');
    return answer = (on: on, setAt: 'after ${answer?.setAt}');
  }
}

/// Each says whether backup was allowed when it was asked to move something.
class _Plans extends Fake implements PlanBackup {
  _Plans(this.done, this.consent);

  final List<String> done;
  final BackupConsentStore consent;

  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
  }) async =>
      done.add('plans ${(await consent.read()).allowsBackup ? 'yes' : 'no'}');
}

class _Restore extends Fake implements DataRestore {
  _Restore(this.done, this.consent);

  final List<String> done;
  final BackupConsentStore consent;

  @override
  Future<RestoreResult> restoreAll() async {
    done.add('restore ${(await consent.read()).allowsBackup ? 'yes' : 'no'}');
    return RestoreResult();
  }
}

class _Eraser implements BackupErasure {
  _Eraser(this.done, this.works);

  final List<String> done;
  final bool Function() works;

  @override
  Future<bool> eraseAll() async {
    done.add('erase');
    return works();
  }
}
