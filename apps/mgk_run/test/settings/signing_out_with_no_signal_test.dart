import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/src/features/auth/data/auth_repository.dart';
import 'package:mgk_run/src/features/settings/domain/unit_settings.dart';
import 'package:mgk_run/src/features/settings/presentation/avatar.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_pieces.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';

/// **Leaving does not need the server.**
///
/// The session is ended on the phone first and the server told after, and
/// telling it throws when it cannot be reached. That stopped everything after
/// it: the data a runner had asked to remove stayed on a phone they may have
/// been handing on, and nothing said so.
///
/// The real repository over the real auth client, because the order of those
/// two halves is the library's.
void main() {
  late GoTrueClient session;
  late List<bool> erasedWhileSignedIn;

  /// Settings over a root page, as in the app, on the account page.
  Future<void> open(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) server, {
    ProviderPlatform? providers,
  }) async {
    session = GoTrueClient(
      url: 'http://localhost',
      httpClient: MockClient(server),
      autoRefreshToken: false,
      flowType: AuthFlowType.implicit,
    );
    await FakePostgrest.signInTo(session, 'sam');
    erasedWhileSignedIn = <bool>[];
    final auth = AuthRepository(auth: () => session, providers: providers);

    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SettingsScreen(
                  unit: UnitSystem.metric,
                  settings: InMemoryUnitSettings(),
                  auth: auth,
                  eraseThisPhone: () async =>
                      erasedWhileSignedIn.add(auth.isSignedIn),
                ),
              ),
            ),
            child: const Text('root'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('root'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Avatar).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PillButton, 'Sign out'));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester, {required bool erase}) async {
    if (erase) {
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(
        of: find.byType(StatementDialog),
        matching: find.widgetWithText(PillButton, 'Sign out'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<http.Response> noSignal(http.Request request) async =>
      throw http.ClientException('no network', request.url);

  testWidgets('asked to, it still removes what is on the phone', (
    tester,
  ) async {
    await open(tester, noSignal);
    await confirm(tester, erase: true);

    expect(tester.takeException(), isNull);
    expect(session.currentSession, isNull);
    expect(erasedWhileSignedIn, <bool>[false]);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('root'), findsOneWidget);
  });

  testWidgets('not asked to, it keeps it and signs out all the same', (
    tester,
  ) async {
    await open(tester, noSignal);
    await confirm(tester, erase: false);

    expect(tester.takeException(), isNull);
    expect(session.currentSession, isNull);
    expect(erasedWhileSignedIn, isEmpty);
    expect(find.byType(SettingsScreen), findsNothing);
  });

  testWidgets("Google's own sign-out is not waited for either", (tester) async {
    await open(tester, noSignal, providers: _HungGoogle());
    await confirm(tester, erase: true);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(erasedWhileSignedIn, <bool>[false]);
    expect(find.byType(SettingsScreen), findsNothing);
  });

  for (final (String how, Future<http.Response> Function() answer)
      in <(String, Future<http.Response> Function())>[
        ('answers', () async => http.Response('', 204)),
        ('fails', () async => throw http.ClientException('gave up')),
      ]) {
    testWidgets('a server that $how after 20 seconds is not waited for', (
      tester,
    ) async {
      var told = 0;
      await open(tester, (_) async {
        told++;
        await Future<void>.delayed(const Duration(seconds: 20));
        return answer();
      });
      await confirm(tester, erase: true);

      expect(told, 1);
      expect(erasedWhileSignedIn, <bool>[false], reason: 'before the answer');
      expect(find.byType(SettingsScreen), findsNothing);

      await tester.pump(const Duration(seconds: 25));
      expect(tester.takeException(), isNull);
      expect(erasedWhileSignedIn, hasLength(1));
    });
  }
}

/// Google with no signal: asked to forget, it never comes back.
class _HungGoogle extends Fake implements ProviderPlatform {
  @override
  Future<void> forgetGoogle() => Completer<void>().future;
}
