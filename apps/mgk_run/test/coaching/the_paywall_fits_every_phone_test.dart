import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_purchases.dart';
import 'package:mgk_run/src/features/coaching/data/purchase_client.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_offer.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_subscription.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/purchase_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;

/// A shop that takes the order and never answers.
class _SlowShop extends FakePurchases {
  @override
  Future<PurchaseOutcome> buy(CoachOffer offer) {
    bought.add(offer);
    return Completer<PurchaseOutcome>().future;
  }
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(393, 852),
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

  Widget paywall([PurchaseClient? shop]) => PurchaseScreen(
    purchases: shop ?? FakePurchases(),
    entitlements: FakeEntitlements.of(CoachSubscription.none),
  );

  for (final Size size in const <Size>[
    Size(320, 568),
    Size(393, 852),
    Size(430, 932),
  ]) {
    for (final double text in <double>[1, 1.5]) {
      final String at = '${size.width.toInt()} wide at $text';

      testWidgets('the paywall, $at: what the stores require is reachable', (
        tester,
      ) async {
        await pump(tester, paywall(), size: size, text: text);

        // The way out, before anything is scrolled.
        expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
        for (final String label in <String>['Restore', 'Terms', 'Privacy']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
          expect(
            tester
                .getSize(
                  find.ancestor(
                    of: find.text(label),
                    matching: find.byType(TextButton),
                  ),
                )
                .height,
            greaterThanOrEqualTo(44),
          );
        }
        expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the gate, $at: See the plans and Not now', (tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => CoachGateSheet.show(
                context,
                purchases: FakePurchases(),
                entitlements: FakeEntitlements.of(CoachSubscription.none),
              ),
              child: const Text('Open'),
            ),
          ),
          size: size,
          text: text,
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byType(SheetHandle), findsOneWidget);
        await tester.ensureVisible(find.text('Not now'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.byType(CoachGateSheet), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the button buys the tier that was pressed', (tester) async {
    final FakePurchases shop = FakePurchases(
      buyOutcome: PurchaseOutcome.cancelled,
    );
    await pump(tester, paywall(shop));

    await tester.tap(find.text('Premium Coach'));
    await tester.pumpAndSettle();
    expect(find.text('Subscribe · £2.99/month'), findsOneWidget);
    await tester.tap(find.text('Subscribe · £2.99/month'));
    await tester.pumpAndSettle();

    expect(shop.bought.single.id, 'run.coach.premium.monthly');
  });

  testWidgets('a payment in flight holds everything that could cut across it', (
    tester,
  ) async {
    final _SlowShop shop = _SlowShop();
    await pump(tester, paywall(shop));

    await tester.tap(find.text('Subscribe · £0.99/month'));
    await tester.pump(const Duration(milliseconds: 300));

    // Neither the other tier, nor a second press, nor leaving.
    await tester.tap(find.text('Premium Coach'), warnIfMissed: false);
    await tester.tap(find.byType(PillButton), warnIfMissed: false);
    await tester.tap(find.text('Restore'), warnIfMissed: false);
    await tester.tap(find.byTooltip('Close'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 300));

    expect(shop.bought, hasLength(1));
    expect(shop.restores, 0);
    expect(find.byType(PurchaseScreen), findsOneWidget);
    expect(find.textContaining('£2.99/month'), findsNothing);
  });

  testWidgets('a long price keeps its month readable', (tester) async {
    // The real letters, because this is about how wide they are.
    await loadInter();
    await pump(
      tester,
      paywall(
        FakePurchases(
          offers: const <CoachOffer>[
            CoachOffer(
              id: 'run.coach.monthly',
              title: 'Coach',
              description: '',
              price: 'Rp 19.000,00',
            ),
          ],
        ),
      ),
    );
    // As drawn, so a row that shrank the two together would show here.
    expect(tester.getRect(find.text('/month')).height, closeTo(17, 0.5));
  });
}
