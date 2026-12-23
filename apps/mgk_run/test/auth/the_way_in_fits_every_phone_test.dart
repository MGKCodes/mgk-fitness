import 'dart:ui' show PictureRecorder;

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

import '../plates/plate.dart' show loadInter;
import 'email_path.dart';

/// The arrival and the sign-in on the narrowest phone, the ordinary one and the
/// widest, at ordinary and at large text, and with the keyboard up.
void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    required Size size,
    double text = 1,
    FakeViewPadding padding = FakeViewPadding.zero,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..padding = padding
      ..viewPadding = padding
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

  // --- Sideways ---------------------------------------------------------------

  for (final (String name, Widget screen, Finder button)
      in <(String, Widget, Finder)>[
        (
          'the welcome',
          WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {}),
          find.widgetWithText(PillButton, 'Get started'),
        ),
        ('the intro', const IntroScreen(), find.byType(PillButton)),
        (
          'the sign-in',
          SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
          find.widgetWithText(MarkPill, 'Continue with Apple'),
        ),
        (
          "another account's training",
          OtherAccountScreen(
            email: 'test3@example.com',
            onErase: () async {},
            onSignOut: () async {},
          ),
          find.byType(MarkPill),
        ),
      ]) {
    testWidgets('$name sideways is a column clear of the notch', (
      tester,
    ) async {
      await pump(
        tester,
        screen,
        size: const Size(852, 393),
        padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
      );
      expect(tester.getSize(button).width, 400);
      expect(tester.getCenter(button).dx, 426);

      // Upright and with a notch on one side only, clear of that side.
      await pump(
        tester,
        screen,
        size: const Size(440, 393),
        padding: const FakeViewPadding(left: 59),
      );
      expect(tester.getRect(button).left, greaterThanOrEqualTo(59));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the wordmark stands level with the title of a tab', (
    tester,
  ) async {
    await pump(
      tester,
      WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {}),
      size: const Size(393, 852),
      padding: const FakeViewPadding(top: 59, bottom: 34),
    );
    // The middle of a 48-point bar that starts 10 points into the safe area.
    expect(tester.getCenter(find.text('RUN')).dy, closeTo(49 + 24, 1));
  });

  testWidgets('the welcome sideways opens with its promise whole', (
    tester,
  ) async {
    await loadInter();
    await pump(
      tester,
      WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {}),
      size: const Size(852, 393),
      padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
    );
    expect(
      tester.getRect(find.textContaining('Every run,')).top,
      greaterThanOrEqualTo(
        tester.getRect(find.byType(PageBar)).bottom + FadeUnderBar.extent,
      ),
    );
  });

  for (final (Size size, double text) in const <(Size, double)>[
    (Size(320, 568), 1),
    (Size(393, 852), 1.5),
  ]) {
    testWidgets('the sign-in opens with its heading whole, '
        '${size.width.toInt()} wide at $text', (tester) async {
      await loadInter();
      await pump(
        tester,
        SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
        size: size,
        text: text,
        padding: size.width == 320
            ? const FakeViewPadding(top: 20)
            : const FakeViewPadding(top: 59, bottom: 34),
      );
      expect(
        tester.getRect(find.text('Sign in or create your account')).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byType(PageBar)).bottom + FadeUnderBar.extent,
        ),
      );
    });
  }

  testWidgets('what scrolls is gone before it reaches the bar', (tester) async {
    await pump(
      tester,
      SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
      size: const Size(320, 568),
    );
    // The mask itself: nothing at all for the first 8 points.
    final ShaderMask mask = tester.widget<ShaderMask>(
      find.descendant(
        of: find.byType(FadeUnderBar),
        matching: find.byType(ShaderMask),
      ),
    );
    final List<int> alpha =
        await tester.runAsync(() async {
              final PictureRecorder recorder = PictureRecorder();
              Canvas(recorder).drawRect(
                const Rect.fromLTWH(0, 0, 1, 40),
                Paint()
                  ..shader = mask.shaderCallback(
                    const Rect.fromLTWH(0, 0, 1, 40),
                  ),
              );
              final image = await recorder.endRecording().toImage(1, 40);
              final data = await image.toByteData();
              return <int>[
                for (int y = 0; y < 40; y++) data!.getUint8(y * 4 + 3),
              ];
            })
            as List<int>;
    expect(alpha.take(8), everyElement(lessThanOrEqualTo(1)));
    expect(alpha[FadeUnderBar.extent.toInt()], greaterThanOrEqualTo(250));
  });

  // --- What is said, and where the eye sits ------------------------------------

  testWidgets('a password link on its way is announced', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(
      tester,
      SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
      size: const Size(393, 852),
    );
    await openEmail(tester);
    await submitAddress(tester, FakeAuthRepository.passwordAddress);
    await tapVisible(tester, find.text('Forgot your password?'));

    expect(
      tester.getSemantics(find.textContaining('A link to set a new password')),
      isSemantics(isLiveRegion: true),
    );
    handle.dispose();
  });

  for (final double text in <double>[1, 1.5, 2]) {
    testWidgets('the eye is level with the password at $text', (tester) async {
      await pump(
        tester,
        SignInScreen(auth: FakeAuthRepository(), onBack: () {}),
        size: const Size(393, 852),
        text: text,
      );
      await openEmail(tester);
      await submitAddress(tester, FakeAuthRepository.passwordAddress);

      expect(
        tester.getCenter(find.byIcon(Icons.visibility_outlined)).dy,
        closeTo(tester.getCenter(find.byType(EditableText)).dy, 1),
      );
    });
  }
}
