import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/auth/presentation/form_pieces.dart';
import 'package:mgk_run/src/features/legal/presentation/medical_disclaimer_screen.dart';

/// The medical notice at the gate (screen board C9 and G1). "I understand"
/// was a narrow centred pill where every other step's main action is full
/// width, and the panel behind the buttons stopped short of the bottom edge.
void main() {
  const phone = Size(393, 852);
  const homeIndicator = 34.0;

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = phone;
    tester.view.padding = const FakeViewPadding(top: 59, bottom: homeIndicator);
    tester.view.viewPadding = const FakeViewPadding(
      top: 59,
      bottom: homeIndicator,
    );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MedicalDisclaimerScreen(onAcknowledge: () {}, onDecline: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('"I understand" is the full-width primary', (tester) async {
    await pump(tester);

    final Finder button = find.widgetWithText(PillButton, 'I understand');
    expect(
      tester.widget<PillButton>(button).kind,
      PillButtonKind.filled,
      reason: 'the one to press',
    );
    expect(
      tester.getSize(button).width,
      phone.width - 2 * AppSpacing.screen,
      reason: 'from margin to margin',
    );
  });

  testWidgets('the answers stay at the foot, clear of the bottom edge', (
    tester,
  ) async {
    await pump(tester);

    void expectAnswers() {
      final Rect notNow = tester.getRect(
        find.widgetWithText(QuietButton, 'Not now'),
      );
      expect(notNow.bottom, phone.height - homeIndicator);
      expect(find.text('I understand').hitTestable(), findsOneWidget);
    }

    expectAnswers();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expectAnswers();
  });

  testWidgets('the reference view has no answers to give', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = phone;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const MedicalDisclaimerScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('I understand'), findsNothing);
  });
}
