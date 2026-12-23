import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The plan and the coach's memory are compared with the server at launch and
/// when backup is turned on, as the runs are, and not before the training on
/// the phone is known to be this account's (ADR-0035).
void main() {
  late _Plans plans;
  late _Memory memory;

  setUp(() {
    plans = _Plans();
    memory = _Memory();
  });

  Future<void> launch(
    WidgetTester tester, {
    bool signedIn = true,
    String owner = 'sam',
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          auth: FakeAuthRepository(
            signedIn: signedIn,
            email: signedIn ? 'sam@example.com' : null,
          )..userId = 'sam',
          planBackup: plans,
          memoryMirror: memory,
          consentStore: InMemoryBackupConsent(BackupConsent.granted),
          localData: LocalDataGuard(
            owner: InMemoryLocalDataOwner(owner),
            data: _Training(),
          ),
          historySource: () async => const <RunSummary>[],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> turnBackupOn(WidgetTester tester) async {
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester
        .widget<SettingsScreen>(find.byType(SettingsScreen))
        .onBackupGranted!();
    await tester.pumpAndSettle();
  }

  testWidgets('at launch', (tester) async {
    await launch(tester);
    expect((plans.asked, memory.asked), (1, 1));
  });

  testWidgets('when backup is turned on', (tester) async {
    await launch(tester);
    await turnBackupOn(tester);
    expect((plans.asked, memory.asked), (2, 2));
  });

  testWidgets("not while the phone holds another account's training", (
    tester,
  ) async {
    await launch(tester, owner: 'alex');
    await turnBackupOn(tester);
    expect((plans.asked, memory.asked), (0, 0));
  });

  testWidgets('nor with nobody signed in', (tester) async {
    await launch(tester, signedIn: false);
    expect((plans.asked, memory.asked), (0, 0));
  });
}

class _Plans extends Fake implements PlanBackup {
  int asked = 0;

  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
  }) async => asked++;
}

class _Memory extends Fake implements CoachMemoryMirror {
  int asked = 0;

  @override
  Future<void> catchUp(
    Future<MemoryOnPhone?> Function() onPhone, {
    required Future<void> Function(int change) summarySent,
  }) async => asked++;
}

class _Training implements LocalTrainingData {
  @override
  Future<bool> isEmpty() async => false;

  @override
  Future<void> eraseAll() async {}
}
