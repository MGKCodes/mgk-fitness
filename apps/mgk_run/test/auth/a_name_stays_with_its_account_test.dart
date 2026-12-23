import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/auth/presentation/auth_gate.dart';
import 'package:mgk_run/src/features/onboarding/domain/intro_store.dart';
import 'package:mgk_run/src/features/onboarding/presentation/intro_screen.dart';
import 'package:mgk_run/src/features/settings/domain/unit_settings.dart';
import 'package:mgk_run/src/features/settings/presentation/avatar.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_pieces.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// **A name is written for the account that was here when it was given.**
///
/// Both homes for a name are written one after the other with the server
/// between them, and the account can go while it answers.
void main() {
  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: home));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('the name given on arrival', () {
    Future<void> alexTakesOver(WidgetTester tester, _Auth auth) async {
      await auth.signOut();
      await tester.pump(const Duration(seconds: 1));
      auth.userId = 'alex';
      await auth.signIn(email: 'alex@example.com', password: 'p');
      await tester.pump(const Duration(seconds: 1));
    }

    for (final (bool leaves, String what) in <(bool, String)>[
      (true, 'is not written to the next account'),
      (false, 'is written to the one that gave it'),
    ]) {
      testWidgets('in the conversation, $what', (tester) async {
        final auth = _Auth(metCoach: false);
        await pump(
          tester,
          AuthGate(auth: auth, introStore: InMemoryIntroStore()),
        );
        tester.widget<IntroScreen>(find.byType(IntroScreen)).onFinished!('Sam');
        await tester.pump(const Duration(seconds: 1));
        if (leaves) await alexTakesOver(tester, auth);
        auth.met.complete();
        await tester.pump(const Duration(seconds: 1));

        expect(auth.named, leaves ? isEmpty : <String>['sam: Sam']);
      });

      testWidgets('before there was an account, $what', (tester) async {
        final auth = _Auth(metCoach: false);
        await pump(
          tester,
          AuthGate(
            auth: auth,
            introStore: InMemoryIntroStore(done: true, name: 'Sam'),
          ),
        );
        expect(auth.coachMarks, 1);
        if (leaves) await alexTakesOver(tester, auth);
        auth.met.complete();
        await tester.pump(const Duration(seconds: 1));

        expect(auth.named, leaves ? isEmpty : <String>['sam: Sam']);
      });
    }
  });

  testWidgets('a name saved slowly is not put back on an erased phone', (
    tester,
  ) async {
    final auth = _Auth();
    final store = InMemoryIntroStore(done: true);
    final called = <String?>[];
    await pump(
      tester,
      SettingsScreen(
        unit: UnitSystem.metric,
        settings: InMemoryUnitSettings(),
        auth: auth,
        introStore: store,
        onNameChanged: called.add,
        eraseThisPhone: () => store.writeName(null),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Avatar).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coach calls you').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Sam');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(auth.named, <String>['sam: Sam']);

    await tester.tap(find.widgetWithText(PillButton, 'Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(StatementDialog),
        matching: find.widgetWithText(PillButton, 'Sign out'),
      ),
    );
    await tester.pumpAndSettle();
    auth.saved.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(await store.readName(), isNull);
    expect(called, isEmpty);
  });
}

/// Signed in as Sam, with a server that answers when it is told to.
class _Auth extends FakeAuthRepository {
  _Auth({super.metCoach}) : super(signedIn: true, email: 'sam@example.com') {
    userId = 'sam';
  }

  final Completer<void> met = Completer<void>();
  final Completer<void> saved = Completer<void>();

  /// Each name written, and to whose profile.
  final List<String> named = <String>[];

  @override
  Future<void> markCoachMet() async {
    await super.markCoachMet();
    await met.future;
  }

  @override
  Future<void> updateName(String? name) async {
    named.add('$currentUserId: $name');
    await saved.future;
  }
}
