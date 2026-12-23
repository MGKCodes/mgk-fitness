/// **The paywall, the gate in front of it and the account, in the states the
/// older plates have none of** (package S7 of 2.0.0).
///
/// `flows.dart` and `coach.dart` reach the paywall the way a runner does, and
/// `account.dart` the account. This is the rest: the narrowest and the widest
/// phone, text at one and a half times, the shop still answering or with
/// nothing in it, a payment in flight, and an account with a photo or no name.
///
/// **None of these is a store picture.** The prices are a fixture's and the
/// store's own are read when the app runs, so nothing here has a name
/// `tool/export_store_assets.py` takes, and `store.dart`, which draws the
/// pictures both stores show, has no paywall in it.
///
/// Regenerate with:
///
///     flutter test test/plates/paywall_f.dart
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/coaching/data/purchase_client.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_offer.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/purchase_screen.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/settings/presentation/account_screen.dart';
import 'package:mgk_ui/mgk_ui.dart' show PillButton;

import 'arrival_f.dart' show kSideways, notchAtBothSides;
import 'fixture.dart';
import 'plate.dart';

/// A shop that has not answered yet, at whichever counter is asked.
class _SlowShop extends FakePurchases {
  _SlowShop({this.opens = true}) : super(offers: plateOffers);

  /// Whether it says what it sells. False is still asking.
  final bool opens;

  @override
  Future<List<CoachOffer>> offers() =>
      opens ? super.offers() : Completer<List<CoachOffer>>().future;

  @override
  Future<PurchaseOutcome> buy(CoachOffer offer) =>
      Completer<PurchaseOutcome>().future;

  @override
  Future<PurchaseOutcome> restore() => Completer<PurchaseOutcome>().future;
}

class _NeverDeletes implements AccountDeleter {
  const _NeverDeletes();

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => const AccountDeletionResult(accountDeleted: false);
}

const List<(String, Size, double)> _sizes = <(String, Size, double)>[
  ('320', kSmallPhone, 1),
  ('320-large', kSmallPhone, 1.5),
  ('large', kPhone, 1.5),
  ('430', kMaxPhone, 1),
  ('430-large', kMaxPhone, 1.5),
];

const CoachSubscription _coach = CoachSubscription(
  tier: CoachTier.coach,
  standing: SubscriptionStanding.active,
  store: BillingStore.appStore,
);

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget screen, {
    Size size = kPhone,
    double textScale = 1,
    TargetPlatform platform = TargetPlatform.iOS,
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
      platform: platform,
      drive: (tester) async {
        await settle(tester);
        await then?.call(tester);
        await settle(tester);
      },
    );
  }

  Widget paywall([PurchaseClient? shop]) => PurchaseScreen(
    purchases: shop ?? FakePurchases(offers: plateOffers),
    entitlements: FakeEntitlements.of(CoachSubscription.none),
    auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
  );

  Widget account({
    FakeAuthRepository? auth,
    CoachSubscription? subscription = _coach,
    String? name = 'Sam',
    File? photo,
  }) => pushed(
    AccountScreen(
      auth:
          auth ?? FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
      deleter: const _NeverDeletes(),
      subscription: subscription,
      memberSince: DateTime(2026, 6, 14),
      name: name,
      photo: photo,
      onSignOut: () async {},
      onEditName: () async {},
      onPickPhoto: () async {},
      onRemovePhoto: photo == null ? null : () async {},
      onCreateAccount: () {},
    ),
  );

  /// The gate over a bare page, which is all it needs behind it.
  Widget gate({bool sells = true}) => Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => CoachGateSheet.show(
            context,
            purchases: sells ? FakePurchases(offers: plateOffers) : null,
            entitlements: sells
                ? FakeEntitlements.of(CoachSubscription.none)
                : null,
          ),
          child: const Text('Open'),
        ),
      ),
    ),
  );

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Open'));
    await settle(tester);
  }

  Future<void> toTheEnd(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await settle(tester);
  }

  // --- Every screen on the other phones --------------------------------------

  for (final (String tag, Size size, double scale) in _sizes) {
    testWidgets('the paywall at $tag', (tester) async {
      await draw(
        tester,
        'paywall-f-$tag',
        paywall(),
        size: size,
        textScale: scale,
      );
    });

    testWidgets('the foot of the paywall at $tag', (tester) async {
      await draw(
        tester,
        'paywall-f-foot-$tag',
        paywall(),
        size: size,
        textScale: scale,
        then: toTheEnd,
      );
    });

    testWidgets('the gate at $tag', (tester) async {
      await draw(
        tester,
        'coach-gate-f-$tag',
        gate(),
        size: size,
        textScale: scale,
        then: open,
      );
    });

    testWidgets('the account at $tag', (tester) async {
      await draw(
        tester,
        'account-f-$tag',
        account(),
        size: size,
        textScale: scale,
      );
    });

    testWidgets('the foot of the account at $tag', (tester) async {
      await draw(
        tester,
        'account-f-foot-$tag',
        account(),
        size: size,
        textScale: scale,
        then: toTheEnd,
      );
    });
  }

  // --- The paywall's other moments --------------------------------------------

  testWidgets('asking the shop what it sells', (tester) async {
    await draw(tester, 'paywall-f-loading', paywall(_SlowShop(opens: false)));
  });

  testWidgets('a shop with nothing in it', (tester) async {
    await draw(
      tester,
      'paywall-f-nothing-to-sell',
      paywall(FakePurchases(offers: const <CoachOffer>[])),
    );
  });

  testWidgets('the dearer tier, chosen', (tester) async {
    await draw(
      tester,
      'paywall-f-premium-chosen',
      paywall(),
      then: (tester) => tester.tap(find.text('Premium Coach')),
    );
  });

  testWidgets('a long price, as some currencies have', (tester) async {
    await draw(
      tester,
      'paywall-f-long-price',
      paywall(
        FakePurchases(
          offers: const <CoachOffer>[
            CoachOffer(
              id: 'run.coach.monthly',
              title: 'Coach',
              description: 'A training plan, adjusted every week.',
              price: 'Rp 19.000,00',
            ),
            CoachOffer(
              id: 'run.coach.premium.monthly',
              title: 'Premium Coach',
              description: 'A better AI model and a bigger allowance.',
              price: 'Rp 59.000,00',
            ),
          ],
        ),
      ),
    );
  });

  for (final (String tag, String price) in <(String, String)>[
    ('rp', 'Rp 19.000,00'),
    ('chf', 'CHF 1\u2019234.95'),
    ('cop', 'COP 1.234.900,00'),
  ]) {
    for (final double width in <double>[320, 360]) {
      for (final double scale in <double>[1, 1.5]) {
        final String at = '${width.toInt()}${scale > 1 ? '-large' : ''}';
        testWidgets('$price at $at', (tester) async {
          await draw(
            tester,
            'paywall-f-$tag-$at',
            paywall(
              FakePurchases(
                offers: <CoachOffer>[
                  for (final CoachOffer offer in plateOffers)
                    CoachOffer(
                      id: offer.id,
                      title: offer.title,
                      description: offer.description,
                      price: price,
                    ),
                ],
              ),
            ),
            size: Size(width, 700),
            textScale: scale,
            then: (tester) async {
              await tester.ensureVisible(find.byType(PillButton));
            },
          );
        });
      }
    }
  }

  testWidgets('a 375 by 667, as it opens', (tester) async {
    await draw(
      tester,
      'paywall-f-se',
      paywall(),
      size: const Size(375, 667),
      then: (tester) async {
        tester.view.padding = FakeViewPadding(
          top: 20 * tester.view.devicePixelRatio,
        );
      },
    );
  });

  for (final (String tag, String press) in <(String, String)>[
    ('subscribe', 'Subscribe · £0.99/month'),
    ('restore', 'Restore'),
  ]) {
    testWidgets('told to sign in first, by $press', (tester) async {
      await draw(
        tester,
        'paywall-f-sign-in-$tag',
        paywall(
          FakePurchases(
            offers: plateOffers,
            buyOutcome: PurchaseOutcome.notIdentified,
            restoreOutcome: PurchaseOutcome.notIdentified,
          ),
        ),
        then: (tester) => tester.tap(find.text(press)),
      );
    });
  }

  testWidgets('sideways', (tester) async {
    await draw(
      tester,
      'paywall-f-sideways',
      paywall(),
      size: kSideways,
      then: (tester) async => notchAtBothSides(tester),
    );
  });

  testWidgets('what one of the lines means', (tester) async {
    await draw(
      tester,
      'paywall-f-benefit',
      paywall(),
      then: (tester) => tester.tap(find.text('Plan adjusts weekly')),
    );
  });

  testWidgets('a payment in flight', (tester) async {
    await draw(
      tester,
      'paywall-f-buying',
      paywall(_SlowShop()),
      then: (tester) => tester.tap(find.textContaining('Subscribe ·')),
    );
  });

  testWidgets('a restore in flight', (tester) async {
    await draw(
      tester,
      'paywall-f-restoring',
      paywall(_SlowShop()),
      then: (tester) => tester.tap(find.text('Restore')),
    );
  });

  testWidgets('a payment that failed', (tester) async {
    await draw(
      tester,
      'paywall-f-failed',
      paywall(
        FakePurchases(offers: plateOffers, buyOutcome: PurchaseOutcome.failed),
      ),
      then: (tester) => tester.tap(find.textContaining('Subscribe ·')),
    );
  });

  testWidgets('paid, and the coach not unlocked yet', (tester) async {
    await draw(
      tester,
      'paywall-f-paid-not-unlocked',
      paywall(),
      then: (tester) async {
        await tester.tap(find.textContaining('Subscribe ·'));
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
      },
    );
  });

  // --- The gate ---------------------------------------------------------------

  testWidgets('the gate, from another tab', (tester) async {
    await draw(tester, 'coach-gate-f', gate(), then: open);
  });

  testWidgets('the gate in a build that cannot sell', (tester) async {
    await draw(
      tester,
      'coach-gate-f-cannot-sell',
      gate(sells: false),
      then: open,
    );
  });

  // --- The account ------------------------------------------------------------

  testWidgets('the account, foot', (tester) async {
    await draw(tester, 'account-f-foot', account(), then: toTheEnd);
  });

  testWidgets('no name, and the subscription still being read', (tester) async {
    await draw(
      tester,
      'account-f-no-name',
      account(name: null, subscription: null),
    );
  });

  testWidgets('a photo, and a way to take it off', (tester) async {
    final photo = File('assets/images/backgrounds/summary.jpg');
    // Read before it is drawn. A file first asked for on the test's fake clock
    // never finishes loading, and the plate would wait for it for good.
    await tester.runAsync(() async {
      final read = Completer<void>();
      FileImage(photo)
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener((_, _) => read.complete()));
      await read.future;
    });
    await draw(tester, 'account-f-photo', account(photo: photo));
  });

  testWidgets('signed out', (tester) async {
    await draw(
      tester,
      'account-f-signed-out',
      account(auth: FakeAuthRepository(), subscription: CoachSubscription.none),
    );
  });

  testWidgets('a long name, address and all', (tester) async {
    await draw(
      tester,
      'account-f-long',
      account(
        name: 'Alexandra-Josephine',
        auth: FakeAuthRepository(
          signedIn: true,
          email: 'alexandra.josephine.runs@example.com',
        ),
      ),
    );
  });
}
