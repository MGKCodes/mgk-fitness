import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart' show EmailFailure;
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;
import '../tracking/phone_sizes.dart';

/// Sign in on the phones every screen is held to: each step of it, with the
/// keyboard up where there is a field. An overflow fails the test drawing it.
void main() {
  // The app's own letters: the test font is twice as wide, and what is held
  // here is whether a provider's words fit their button.
  setUpAll(loadInter);

  FakeAuth fake({AuthFailure? failWith, EmailFailure? emailFailure}) {
    final auth = FakeAuth(failWith: failWith, emailFailure: emailFailure);
    addTearDown(auth.dispose);
    return auth;
  }

  Future<void> press(WidgetTester tester, Finder button) async {
    // What was typed first: the field scrolls itself into view for it.
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Finder filled(String label) => find.widgetWithText(FilledButton, label);

  for (final phone in kTightPhones) {
    group(phone.name, () {
      Future<void> show(
        WidgetTester tester,
        AuthService auth, {
        bool email = false,
      }) => pumpPhone(
        tester,
        SignInScreen(auth: auth, emailFirst: email, pendingWorkouts: 12),
        size: phone.size,
        text: phone.text,
      );

      testWidgets('the choices, and a provider that fails', (tester) async {
        await show(tester, fake(failWith: AuthFailure.unavailable));
        for (final label in <String>[
          'Continue with Apple',
          'Continue with Google',
        ]) {
          await tester.ensureVisible(find.text(label));
          expect(
            tester.renderObject<RenderParagraph>(find.text(label)),
            isA<RenderParagraph>().having(
              (p) => p.didExceedMaxLines,
              'is cut short',
              isFalse,
            ),
          );
        }
        await press(tester, find.text('Continue with Google'));
        await tester.ensureVisible(find.text(AuthFailure.unavailable.message));
        await press(tester, find.text('Continue with email'));
        expect(find.byKey(EmailSignInSteps.emailFieldKey), findsOneWidget);
      });

      testWidgets('making an account, with the keyboard up', (tester) async {
        await show(tester, fake(), email: true);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(EmailSignInSteps.emailFieldKey),
          'bartholomew.featherstonehaugh@example.com',
        );
        await press(tester, filled('Continue'));
        await tester.enterText(
          find.byKey(EmailSignInSteps.passwordFieldKey),
          'lifting-1',
        );
        await press(tester, filled('Create account'));
        await tester.enterText(
          find.byKey(EmailSignInSteps.codeFieldKey),
          FakeAuth.code,
        );
        await tester.pumpAndSettle();
        expect(find.byType(AccountNameStep), findsOneWidget);
        await tester.ensureVisible(filled('Continue'));
        await tester.pumpAndSettle();
        expect(filled('Continue').hitTestable(), findsOneWidget);
      });

      testWidgets('coming back to one, and no signal', (tester) async {
        final auth = fake();
        await show(tester, auth, email: true);
        await tester.enterText(
          find.byKey(EmailSignInSteps.emailFieldKey),
          FakeAuth.returningAddress,
        );
        await press(tester, filled('Continue'));
        auth.emailFailure = EmailFailure.unavailable;
        await tester.enterText(
          find.byKey(EmailSignInSteps.passwordFieldKey),
          FakeAuth.password,
        );
        await press(tester, filled('Sign in'));
        expect(find.textContaining('No connection'), findsOneWidget);
        expect(auth.current, isNull);
      });

      testWidgets('an address that signs in with Google', (tester) async {
        await show(tester, fake(), email: true);
        await tester.enterText(
          find.byKey(EmailSignInSteps.emailFieldKey),
          FakeAuth.googleAddress,
        );
        await press(tester, filled('Continue'));
        expect(find.byType(ProviderSignInButton), findsOneWidget);
      });
    });
  }
}
