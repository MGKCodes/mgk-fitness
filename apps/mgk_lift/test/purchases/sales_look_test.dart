import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/entitlement/domain/entitlement.dart';
import 'package:mgk_lift/src/features/legal/presentation/legal_document_screen.dart';
import 'package:mgk_lift/src/features/purchases/domain/purchases.dart';
import 'package:mgk_lift/src/features/purchases/presentation/restore_button.dart';
import 'package:mgk_lift/src/features/purchases/presentation/sales_screen.dart';

import '../plates/plate.dart' show loadInter;
import '../tracking/phone_sizes.dart';

/// The store has not answered yet.
class _SlowStore extends FakePurchases {
  @override
  Future<List<PurchaseOffer>> offers() =>
      Completer<List<PurchaseOffer>>().future;
}

/// The sales screen on the phones every screen is held to. An overflow fails
/// the test drawing it. What it says is `purchase_ui_test.dart`'s.
void main() {
  // The app's own letters: whether it fits is what is held here.
  setUpAll(loadInter);

  SalesScreen sales(Purchases store) => SalesScreen(
    flow: PurchaseFlow(
      purchases: store,
      gate: EntitlementGate(source: FakeEntitlements(Entitlement.none)),
    ),
    auth: FakeAuth(),
    platform: TargetPlatform.android,
  );

  for (final phone in kTightPhones) {
    group(phone.name, () {
      testWidgets('its links open and a failed restore is said', (
        tester,
      ) async {
        await pumpPhone(
          tester,
          sales(FakePurchases(onRestore: PurchaseStatus.failed)),
          size: phone.size,
          text: phone.text,
        );
        for (final link in <String>['Terms', 'Privacy']) {
          await tester.ensureVisible(find.text(link));
          await tester.pumpAndSettle();
          await tester.tap(find.text(link));
          await tester.pumpAndSettle();
          expect(find.byType(LegalDocumentScreen), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('Restore'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Could not reach'), findsOneWidget);
      });

      testWidgets('while the store is asked', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = phone.text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = phone.size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: sales(_SlowStore())));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      });
    });
  }

  testWidgets('it is one screen, links and all, on an ordinary phone', (
    tester,
  ) async {
    for (final size in const <Size>[Size(360, 740), Size(393, 852)]) {
      await tester.pumpWidget(const SizedBox());
      await pumpPhone(tester, sales(FakePurchases()), size: size);
      for (final link in <String>['Restore', 'Terms', 'Privacy']) {
        expect(find.text(link).hitTestable(), findsOneWidget, reason: '$size');
      }
    }
  });

  testWidgets('Restore purchases says it is working, then comes back', (
    tester,
  ) async {
    final answer = Completer<void>();
    await pumpPhone(
      tester,
      Scaffold(body: RestorePurchasesButton(onRestore: () => answer.future)),
      size: const Size(320, 568),
      text: 2,
    );
    await tester.tap(find.text('Restore purchases'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Restore purchases'), findsOneWidget);
  });
}
