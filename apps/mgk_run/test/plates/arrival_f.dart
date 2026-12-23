/// **Arriving and signing in, in the states `arrival.dart` has none of**
/// (package S7 of 2.0.0).
///
/// `arrival.dart` walks the way in on one phone at one text size, stopping
/// where a runner would. This is the rest: the narrowest and the widest phone,
/// text at one and a half times, the keyboard up, and the moments that are over
/// before anybody can look at them (a sign-in in flight, one that failed).
///
/// Regenerate with:
///
///     flutter test test/plates/arrival_f.dart
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/auth/presentation/other_account_screen.dart';
import 'package:mgk_run/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_run/src/features/onboarding/presentation/intro_screen.dart';
import 'package:mgk_run/src/features/onboarding/presentation/welcome_screen.dart';
import 'package:mgk_ui/mgk_ui.dart' show EmailSignInSteps;

import 'fixture.dart';
import 'plate.dart';

/// One call that never answers, and the rest as the fake answers them.
enum _Hangs { provider, lookup, signIn, create, confirm }

class _Slow extends FakeAuthRepository {
  _Slow(this.hangs);

  final _Hangs hangs;

  @override
  Future<ProviderOutcome> signInWithApple() => hangs == _Hangs.provider
      ? Completer<ProviderOutcome>().future
      : super.signInWithApple();

  @override
  EmailSignIn emailSignIn() => _SlowEmail(super.emailSignIn(), hangs);
}

class _SlowEmail extends EmailSignIn {
  _SlowEmail(this._inner, this._hangs);

  final EmailSignIn _inner;
  final _Hangs _hangs;

  Future<T> _or<T>(_Hangs step, Future<T> Function() answer) =>
      _hangs == step ? Completer<T>().future : answer();

  @override
  Future<AccountStatus> lookup(String email) =>
      _or(_Hangs.lookup, () => _inner.lookup(email));

  @override
  Future<void> signIn({required String email, required String password}) =>
      _or(_Hangs.signIn, () => _inner.signIn(email: email, password: password));

  @override
  Future<bool> createAccount({
    required String email,
    required String password,
  }) => _or(
    _Hangs.create,
    () => _inner.createAccount(email: email, password: password),
  );

  @override
  Future<bool> confirm({
    required String email,
    required String code,
    String? replacePassword,
  }) => _or(
    _Hangs.confirm,
    () => _inner.confirm(
      email: email,
      code: code,
      replacePassword: replacePassword,
    ),
  );

  @override
  Future<void> resendCode(String email) => _inner.resendCode(email);

  @override
  Future<void> sendPasswordEmail(String email) =>
      _inner.sendPasswordEmail(email);
}

/// The three phones, and text at one and a half times on the narrow and the
/// ordinary one, which is where a line runs out of room.
const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('320', kSmallPhone, 1),
  ('320-large', kSmallPhone, 1.5),
  ('large', kPhone, 1.5),
  ('430', kMaxPhone, 1),
  ('430-large', kMaxPhone, 1.5),
];

/// The keyboard, at the height each phone's is. An iPhone reports no home
/// indicator while it is up.
void raiseKeyboard(WidgetTester tester, Size size) {
  final double ratio = tester.view.devicePixelRatio;
  tester.view.viewInsets = FakeViewPadding(
    bottom: (size == kSmallPhone ? 253 : 336) * ratio,
  );
  tester.view.padding = FakeViewPadding(top: tester.view.viewPadding.top);
}

/// An iPhone on its side, which the app allows.
const Size kSideways = Size(852, 393);

/// The safe areas of [kSideways]: the notch's at both sides, and the home
/// indicator's.
void notchAtBothSides(WidgetTester tester) {
  final double ratio = tester.view.devicePixelRatio;
  tester.view.padding = tester.view.viewPadding = FakeViewPadding(
    left: 59 * ratio,
    right: 59 * ratio,
    bottom: 21 * ratio,
  );
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double textScale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      name,
      screen,
      size: size,
      pixelRatio: 2,
      drive: (tester) async {
        await settle(tester);
        await then?.call(tester);
        await settle(tester);
      },
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final Finder target = find.text(label).last;
    await tester.ensureVisible(target);
    await settle(tester);
    await tester.tap(target);
    await settle(tester);
  }

  Widget signIn([FakeAuthRepository? auth, DateTime Function()? clock]) =>
      SignInScreen(
        auth: auth ?? FakeAuthRepository(),
        clock: clock,
        onBack: () {},
      );

  Widget intro({Completer<bool>? asking}) => IntroScreen(
    onBack: () {},
    onFinished: (_) {},
    requestPermission: (_) => asking?.future ?? Future<bool>.value(false),
  );

  Future<void> address(WidgetTester tester, String email) async {
    await tap(tester, 'Continue with email');
    await tester.enterText(find.byKey(EmailSignInSteps.emailFieldKey), email);
    await tap(tester, 'Continue');
  }

  Future<void> password(
    WidgetTester tester,
    String password,
    String action,
  ) async {
    await tester.enterText(
      find.byKey(EmailSignInSteps.passwordFieldKey),
      password,
    );
    await settle(tester);
    await tap(tester, action);
  }

  /// The coach's lines come up one after another, and its button after them.
  Future<void> toName(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tap(tester, 'Sounds good');
    await tester.pumpAndSettle();
  }

  Future<void> toPermission(WidgetTester tester) async {
    await toName(tester);
    await tester.enterText(find.byType(TextField), 'Sam');
    await settle(tester);
    await tester.tap(find.byTooltip('Continue'));
    await tester.pumpAndSettle();
  }

  // --- Every screen on the other phones --------------------------------------

  for (final (String tag, Size size, double scale) in _sizes) {
    testWidgets('the welcome at $tag', (tester) async {
      await draw(
        tester,
        'arrive-f-welcome-$tag',
        WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {}),
        size: size,
        textScale: scale,
      );
    });

    testWidgets('the name, with the keyboard up, at $tag', (tester) async {
      await draw(
        tester,
        'arrive-f-name-$tag',
        intro(),
        size: size,
        textScale: scale,
        then: (tester) async {
          await toName(tester);
          raiseKeyboard(tester, size);
        },
      );
    });

    testWidgets('a permission at $tag', (tester) async {
      await draw(
        tester,
        'arrive-f-permission-$tag',
        intro(),
        size: size,
        textScale: scale,
        then: toPermission,
      );
    });

    testWidgets('the sign-in at $tag', (tester) async {
      await draw(
        tester,
        'arrive-f-sign-in-$tag',
        signIn(),
        size: size,
        textScale: scale,
      );
    });

    testWidgets('the address, with the keyboard up, at $tag', (tester) async {
      await draw(
        tester,
        'arrive-f-email-$tag',
        signIn(),
        size: size,
        textScale: scale,
        then: (tester) async {
          await tap(tester, 'Continue with email');
          raiseKeyboard(tester, size);
        },
      );
    });

    testWidgets('a new password, with the keyboard up, at $tag', (
      tester,
    ) async {
      await draw(
        tester,
        'arrive-f-create-$tag',
        signIn(),
        size: size,
        textScale: scale,
        then: (tester) async {
          await address(tester, 'alex@example.com');
          await tester.enterText(
            find.byKey(EmailSignInSteps.passwordFieldKey),
            'hunter22',
          );
          raiseKeyboard(tester, size);
        },
      );
    });

    testWidgets('the code, with the keyboard up, at $tag', (tester) async {
      final DateTime now = DateTime(2026, 10, 20, 9);
      await draw(
        tester,
        'arrive-f-code-$tag',
        signIn(null, () => now),
        size: size,
        textScale: scale,
        then: (tester) async {
          await address(tester, 'alex@example.com');
          await password(tester, 'Hunter-2222', 'Create account');
          raiseKeyboard(tester, size);
        },
      );
    });

    testWidgets("another account's training, at $tag", (tester) async {
      await draw(
        tester,
        'another-account-f-$tag',
        OtherAccountScreen(
          email: 'test3@example.com',
          onErase: () async {},
          onSignOut: () async {},
        ),
        size: size,
        textScale: scale,
      );
    });
  }

  // --- On its side -------------------------------------------------------------

  for (final (String name, Widget screen) in <(String, Widget)>[
    ('welcome', WelcomeScreen(onGetStarted: () {}, onHaveAccount: () {})),
    ('greeting', intro()),
    ('sign-in', signIn()),
  ]) {
    testWidgets('the $name, sideways', (tester) async {
      await draw(
        tester,
        'arrive-f-$name-sideways',
        screen,
        size: kSideways,
        then: (tester) async {
          notchAtBothSides(tester);
          await tester.pumpAndSettle();
        },
      );
    });
  }

  testWidgets("another account's training, sideways", (tester) async {
    await draw(
      tester,
      'another-account-f-sideways',
      OtherAccountScreen(
        email: 'test3@example.com',
        onErase: () async {},
        onSignOut: () async {},
      ),
      size: kSideways,
      then: (tester) async => notchAtBothSides(tester),
    );
  });

  // --- The keyboard on the ordinary phone ------------------------------------

  testWidgets('the name, with the keyboard up', (tester) async {
    await draw(
      tester,
      'arrive-f-name-keyboard',
      intro(),
      then: (tester) async {
        await toName(tester);
        raiseKeyboard(tester, kPhone);
      },
    );
  });

  testWidgets('the address, with the keyboard up', (tester) async {
    await draw(
      tester,
      'arrive-f-email-keyboard',
      signIn(),
      then: (tester) async {
        await tap(tester, 'Continue with email');
        raiseKeyboard(tester, kPhone);
      },
    );
  });

  testWidgets('a wrong password, with the keyboard up', (tester) async {
    await draw(
      tester,
      'arrive-f-wrong-password-keyboard',
      signIn(),
      then: (tester) async {
        await address(tester, FakeAuthRepository.passwordAddress);
        raiseKeyboard(tester, kPhone);
        await password(tester, 'hunter-22', 'Sign in');
      },
    );
  });

  // --- In flight -------------------------------------------------------------

  testWidgets('a permission, while the phone is asking', (tester) async {
    await draw(
      tester,
      'arrive-f-permission-asking',
      intro(asking: Completer<bool>()),
      then: (tester) async {
        await toPermission(tester);
        await tap(tester, 'Continue');
      },
    );
  });

  testWidgets('a permission, refused', (tester) async {
    await draw(
      tester,
      'arrive-f-permission-refused',
      intro(),
      then: (tester) async {
        await toPermission(tester);
        await tap(tester, 'Continue');
      },
    );
  });

  testWidgets('Apple, while it is asking', (tester) async {
    await draw(
      tester,
      'arrive-f-apple-busy',
      signIn(_Slow(_Hangs.provider)),
      then: (tester) => tap(tester, 'Continue with Apple'),
    );
  });

  testWidgets('the address, being looked up', (tester) async {
    await draw(
      tester,
      'arrive-f-email-busy',
      signIn(_Slow(_Hangs.lookup)),
      then: (tester) => address(tester, 'alex@example.com'),
    );
  });

  testWidgets('the password, being checked', (tester) async {
    await draw(
      tester,
      'arrive-f-password-busy',
      signIn(_Slow(_Hangs.signIn)),
      then: (tester) async {
        await address(tester, FakeAuthRepository.passwordAddress);
        await password(tester, 'hunter-22', 'Sign in');
      },
    );
  });

  testWidgets('the account, being made', (tester) async {
    await draw(
      tester,
      'arrive-f-create-busy',
      signIn(_Slow(_Hangs.create)),
      then: (tester) async {
        await address(tester, 'alex@example.com');
        await password(tester, 'Hunter-2222', 'Create account');
      },
    );
  });

  testWidgets('the code, being checked', (tester) async {
    final DateTime now = DateTime(2026, 10, 20, 9);
    await draw(
      tester,
      'arrive-f-code-busy',
      signIn(_Slow(_Hangs.confirm), () => now),
      then: (tester) async {
        await address(tester, 'alex@example.com');
        await password(tester, 'Hunter-2222', 'Create account');
        await tester.enterText(
          find.byKey(EmailSignInSteps.codeFieldKey),
          '123456',
        );
      },
    );
  });

  // --- What came back ---------------------------------------------------------

  testWidgets('a provider the phone could not reach', (tester) async {
    await draw(
      tester,
      'arrive-f-provider-failed',
      signIn(
        FakeAuthRepository()
          ..failure = const ProviderSignInException(
            ProviderFailure.unavailable,
          ),
      ),
      then: (tester) => tap(tester, 'Continue with Google'),
    );
  });

  testWidgets('Apple, carrying on in the browser', (tester) async {
    await draw(
      tester,
      'arrive-f-apple-in-browser',
      signIn(
        FakeAuthRepository()..providerOutcome = ProviderOutcome.continuing,
      ),
      then: (tester) => tap(tester, 'Continue with Apple'),
    );
  });

  testWidgets('an address made with Google is offered Google', (tester) async {
    await draw(
      tester,
      'arrive-f-email-google',
      signIn(),
      then: (tester) => address(tester, FakeAuthRepository.googleAddress),
    );
  });

  testWidgets('a link to set a new password is on its way', (tester) async {
    await draw(
      tester,
      'arrive-f-password-link-sent',
      signIn(),
      then: (tester) async {
        await address(tester, FakeAuthRepository.passwordAddress);
        await tap(tester, 'Forgot your password?');
      },
    );
  });

  testWidgets('the code, once another can be sent', (tester) async {
    DateTime now = DateTime(2026, 10, 20, 9);
    await draw(
      tester,
      'arrive-f-code-again',
      signIn(null, () => now),
      then: (tester) async {
        await address(tester, 'alex@example.com');
        await password(tester, 'Hunter-2222', 'Create account');
        now = now.add(const Duration(minutes: 5));
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  // --- Another account's training --------------------------------------------

  Widget other({
    Future<void> Function()? erase,
    Future<void> Function()? out,
  }) => OtherAccountScreen(
    email: 'test3@example.com',
    onErase: erase ?? () async {},
    onSignOut: out ?? () async {},
  );

  testWidgets('erasing it', (tester) async {
    await draw(
      tester,
      'another-account-f-erasing',
      other(erase: () => Completer<void>().future),
      then: (tester) async {
        await tester.tap(find.textContaining("Erase this phone's training"));
      },
    );
  });

  testWidgets('and when it could not be erased', (tester) async {
    await draw(
      tester,
      'another-account-f-failed',
      other(erase: () => Future<void>.error(StateError('disk'))),
      then: (tester) async {
        await tester.tap(find.textContaining("Erase this phone's training"));
      },
    );
  });

  testWidgets('signing out instead', (tester) async {
    await draw(
      tester,
      'another-account-f-signing-out',
      other(out: () => Completer<void>().future),
      then: (tester) => tap(tester, 'Sign out'),
    );
  });
}
