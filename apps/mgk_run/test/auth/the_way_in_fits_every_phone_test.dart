import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/src/features/auth/presentation/other_account_screen.dart';
import 'package:mgk_run/src/features/auth/presentation/photo_page.dart';
import 'package:mgk_run/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_run/src/features/onboarding/presentation/intro_screen.dart';
import 'package:mgk_run/src/features/onboarding/presentation/welcome_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'email_path.dart';

/// The arrival and the sign-in on the narrowest phone, the ordinary one and the
/// widest, at ordinary and at large text, and with the keyboard up.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    double text = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: screen));
    await tester.pumpAndSettle();
  }

  Future<void> keyboard(WidgetTester tester, double height) async {
    tester.view.viewInsets = FakeViewPadding(bottom: height);
    await tester.pumpAndSettle();
  }

  const List<Size> phones = <Size>[
    Size(320, 568),
    Size(393, 852),
    Size(430, 932),
  ];

  for (final Size size in phones) {
    for (final double text in <double>[1, 1.5]) {
      final String at = '${size.width.toInt()} wide at $text';

      testWidgets('the welcome, $at: both doors can be reached', (
        tester,
      ) async {
        int started = 0;
        int returning = 0;
        await pump(
          tester,
          WelcomeScreen(
            onGetStarted: () => started++,
            onHaveAccount: () => returning++,
          ),
          size: size,
          text: text,
        );

        await tapVisible(tester, find.text('Get started'));
        await tapVisible(tester, find.text('I already have an account'));

        expect((started, returning), (1, 1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the sign-in, $at: the way back stays on screen', (
        tester,
      ) async {
        await pump(
          tester,
          SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
          size: size,
          text: text,
        );
        await tapVisible(tester, find.text('Continue with email'));
        await keyboard(tester, 253);

        final Finder back = find.byType(BackButton);
        expect(back.hitTestable(), findsOneWidget);
        expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
      });

      testWidgets("another account's training, $at: both ways out", (
        tester,
      ) async {
        int erased = 0;
        await pump(
          tester,
          OtherAccountScreen(
            email: 'somebody.with.a.long.address@example.com',
            onErase: () async => erased++,
            onSignOut: () async {},
          ),
          size: size,
          text: text,
        );

        await tester.ensureVisible(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.text('Sign out').hitTestable(), findsOneWidget);
        await tester.tap(find.byType(MarkPill));
        await tester.pump();
        expect(erased, 1);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the button stays above the keyboard, ${size.width.toInt()} '
        'wide at large text', (tester) async {
      await pump(
        tester,
        SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
        size: size,
        text: 1.5,
      );
      await tapVisible(tester, find.text('Continue with email'));
      await keyboard(tester, 253);

      expect(
        tester.getRect(find.widgetWithText(PillButton, 'Continue')).bottom,
        lessThanOrEqualTo(size.height - 253),
      );
    });

    testWidgets('the question stays above the keyboard, '
        '${size.width.toInt()} wide', (tester) async {
      await pump(tester, const IntroScreen(), size: size);
      await tapVisible(tester, find.text('Sounds good'));
      await tester.pumpAndSettle();
      await keyboard(tester, 253);

      final Rect question = tester.getRect(
        find.textContaining('What should I call you?'),
      );
      expect(
        question.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(TextField)).top),
      );
      expect(
        question.top,
        greaterThan(tester.getRect(find.byType(PageBar)).bottom),
      );
    });
  }

  testWidgets('a refused password is said above the keyboard', (tester) async {
    await pump(
      tester,
      SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
      size: const Size(393, 852),
    );
    await openEmail(tester);
    await submitAddress(tester, FakeAuthRepository.passwordAddress);
    await keyboard(tester, 336);
    await submitPassword(tester, 'not-it-1');
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byType(ProblemLine)).bottom,
      lessThanOrEqualTo(852 - 336),
    );
  });

  testWidgets('the photograph steps back once the words fill the page', (
    tester,
  ) async {
    double shown() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byType(PhotoGround),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;

    await pump(
      tester,
      SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
      size: const Size(393, 852),
    );
    expect(shown(), 1);

    await tapVisible(tester, find.text('Continue with email'));
    await keyboard(tester, 336);
    expect(shown(), lessThan(0.5));

    await keyboard(tester, 0);
    expect(shown(), 1);
  });
}
