import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/legal/data/account_deletion_service.dart';
import 'package:mgk_lift/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_lift/src/features/legal/domain/legal_copy.dart';
import 'package:mgk_lift/src/features/legal/presentation/delete_account_screen.dart';
import 'package:mgk_lift/src/features/legal/presentation/legal_document_screen.dart';
import 'package:mgk_lift/src/features/legal/presentation/legal_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../tracking/phone_sizes.dart';

/// The server has not answered yet.
class _SlowDeleter implements AccountDeleter {
  final Completer<AccountDeletionResult> answer =
      Completer<AccountDeletionResult>();

  @override
  Future<AccountDeletionResult> deleteAccount({required DeletionScope scope}) =>
      answer.future;
}

/// The legal screens and deleting an account, on the phones every screen is
/// held to. An overflow fails the test drawing it.
void main() {
  FakeAuth signedIn() {
    final auth = FakeAuth(
      account: const Account(
        id: 'u',
        email: 'bartholomew.featherstonehaugh@example.com',
      ),
    );
    addTearDown(auth.dispose);
    return auth;
  }

  DeleteAccountScreen delete(AccountDeleter deleter) => DeleteAccountScreen(
    auth: signedIn(),
    deleter: deleter,
    eraseThisPhone: () async {},
    onManageSubscription: () {},
    platform: TargetPlatform.android,
  );

  Future<void> confirm(WidgetTester tester) async {
    await bringIntoView(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'DELETE');
    await tester.pumpAndSettle();
    await bringIntoView(tester, find.byType(DestructiveButton));
    await tester.tap(find.byType(DestructiveButton));
  }

  for (final phone in kTightPhones) {
    group(phone.name, () {
      testWidgets('Privacy & legal, to its foot', (tester) async {
        final auth = signedIn();
        await pumpPhone(
          tester,
          LegalScreen(
            email: auth.current!.email,
            auth: auth,
            deleter: FakeAccountDeleter(),
          ),
          size: phone.size,
          text: phone.text,
        );
        await bringIntoView(tester, find.text('Delete account'));
        await tester.tap(find.text('Delete account'));
        await tester.pumpAndSettle();
        expect(find.byType(DeleteAccountScreen), findsOneWidget);
      });

      testWidgets('each document, to its foot', (tester) async {
        for (final document in <Widget>[
          const LegalDocumentScreen(document: privacyPolicy),
          const LegalDocumentScreen(document: termsOfUse),
          const LegalDocumentScreen(document: aiDisclosure),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await pumpPhone(tester, document, size: phone.size, text: phone.text);
          await scrollThrough(tester);
        }
      });

      testWidgets('deleting fails, and says so with the keyboard up', (
        tester,
      ) async {
        await pumpPhone(
          tester,
          delete(
            FakeAccountDeleter(
              failWith: const AccountDeletionException('It could not be done.'),
            ),
          ),
          size: phone.size,
          text: phone.text,
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        await confirm(tester);
        await tester.pumpAndSettle();
        expect(find.text('It could not be done.'), findsOneWidget);
        await bringIntoView(tester, find.text('Keep my account'));
        expect(find.text('Keep my account').hitTestable(), findsOneWidget);
      });

      testWidgets('there is no way back while it runs, nor once it is done', (
        tester,
      ) async {
        final deleter = _SlowDeleter();
        await pumpPhone(
          tester,
          delete(deleter),
          size: phone.size,
          text: phone.text,
        );
        expect(find.byTooltip('Back'), findsOneWidget);
        await confirm(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byTooltip('Back'), findsNothing);
        expect(
          tester
              .widget<SlabButton>(find.byType(SlabButton, skipOffstage: false))
              .onPressed,
          isNull,
        );

        deleter.answer.complete(
          const AccountDeletionResult(accountDeleted: true),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Back'), findsNothing);
        await bringIntoView(tester, find.text('Done'));
        expect(find.text('Done').hitTestable(), findsOneWidget);
      });
    });
  }

  testWidgets('a screen reader hears the rows in words', (tester) async {
    final handle = tester.ensureSemantics();
    final auth = signedIn();
    await pumpPhone(
      tester,
      LegalScreen(auth: auth, deleter: FakeAccountDeleter()),
    );
    expect(find.bySemanticsLabel('Your data'), findsOneWidget);
    expect(
      tester.getSemantics(find.widgetWithText(LiftRow, 'Delete account')),
      isSemantics(
        label: 'Delete account, This app only, or your whole account',
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });
}
