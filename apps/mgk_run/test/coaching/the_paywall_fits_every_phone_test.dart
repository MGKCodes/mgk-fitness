import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
    // Real letters: how the page is set depends on what fits.
    await loadInter();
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

  FakePurchases priced(String price) => FakePurchases(
    offers: <CoachOffer>[
      CoachOffer(
        id: 'run.coach.monthly',
        title: 'Coach',
        description: '',
        price: price,
      ),
      CoachOffer(
        id: 'run.coach.premium.monthly',
        title: 'Premium Coach',
        description: '',
        price: price,
      ),
    ],
  );

  for (final String price in <String>[
    'Rp 19.000,00',
    'CHF 1\u2019234.95',
    'COP 1.234.900,00',
  ]) {
    for (final double width in <double>[320, 360]) {
      for (final double text in <double>[1, 1.5]) {
        testWidgets('$price, ${width.toInt()} wide at $text: every word whole, '
            'and nothing under 13 points', (tester) async {
          await pump(
            tester,
            paywall(priced(price)),
            size: Size(width, 700),
            text: text,
          );
          for (final Element element in find.byType(RichText).evaluate()) {
            final RenderParagraph drawn =
                element.renderObject! as RenderParagraph;
            final String words = drawn.text.toPlainText();
            for (final Match word in RegExp(r'\S+').allMatches(words)) {
              final Set<double> lines = <double>{
                for (final TextBox box in drawn.getBoxesForSelection(
                  TextSelection(baseOffset: word.start, extentOffset: word.end),
                ))
                  box.top,
              };
              expect(lines, hasLength(1), reason: '"${word[0]}" in "$words"');
            }
            final double size = drawn.text.style?.fontSize ?? 14;
            final double shrunk =
                tester.getRect(find.byWidget(element.widget).first).height /
                drawn.size.height;
            expect(
              size * text * shrunk,
              greaterThanOrEqualTo(12.99),
              reason: words,
            );
          }
          // And the button's price is whole, with its period beside it: on the
          // same line as *Subscribe*, or on one of its own.
          final RenderParagraph button = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(PillButton),
              matching: find.byType(RichText),
            ),
          );
          final String label = button.text.toPlainText();
          final int at = label.indexOf('$price/month');
          expect(at, isNot(-1), reason: label);
          expect(
            <double>{
              for (final TextBox box in button.getBoxesForSelection(
                TextSelection(baseOffset: at, extentOffset: label.length),
              ))
                box.top,
            },
            hasLength(1),
            reason: label,
          );
        });
      }
    }
  }

  /// All three, whole, over the home indicator, with nothing scrolled.
  void expectLinksOnOpening(WidgetTester tester, double floor) {
    for (final String label in <String>['Restore', 'Terms', 'Privacy']) {
      final Rect link = tester.getRect(
        find.ancestor(of: find.text(label), matching: find.byType(TextButton)),
      );
      expect(link.bottom, lessThanOrEqualTo(floor), reason: label);
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .maxScrollExtent,
      0,
      reason: 'nothing is off the page',
    );
  }

  testWidgets('Restore, Terms and Privacy show on opening on a 375 by 667', (
    tester,
  ) async {
    await pump(
      tester,
      paywall(),
      size: const Size(375, 667),
      padding: const FakeViewPadding(top: 20),
    );
    expectLinksOnOpening(tester, 667);
  });

  for (final String press in <String>['Subscribe · £0.99/month', 'Restore']) {
    testWidgets('and on a 393 by 852 when "$press" says to sign in first', (
      tester,
    ) async {
      await pump(
        tester,
        paywall(
          FakePurchases(
            buyOutcome: PurchaseOutcome.notIdentified,
            restoreOutcome: PurchaseOutcome.notIdentified,
          ),
        ),
        size: const Size(393, 852),
        padding: const FakeViewPadding(top: 59, bottom: 34),
      );
      await tester.tap(find.text(press));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      expectLinksOnOpening(tester, 852 - 34);
    });
  }

  testWidgets('a screen reader hears two choices, one of them chosen', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester, paywall());

    void expectTiers({required bool coach}) {
      for (final (String name, bool chosen) in <(String, bool)>[
        ('Coach, £0.99 a month', coach),
        ('Premium Coach, £2.99 a month', !coach),
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(RegExp('^$name'))),
          isSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasSelectedState: true,
            isSelected: chosen,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
          reason: name,
        );
      }
    }

    expectTiers(coach: true);
    await tester.tap(find.text('Premium Coach'));
    await tester.pumpAndSettle();
    expectTiers(coach: false);
    handle.dispose();
  });

  testWidgets('sideways, the page is a column clear of the notch', (
    tester,
  ) async {
    await pump(
      tester,
      paywall(),
      size: const Size(852, 393),
      padding: const FakeViewPadding(left: 59, right: 59, bottom: 21),
    );
    final Rect button = tester.getRect(find.byType(PillButton));
    expect(button.width, 400);
    expect(button.center.dx, 426);
    expect(tester.getRect(find.byTooltip('Close')).left, greaterThan(59));
  });
}
