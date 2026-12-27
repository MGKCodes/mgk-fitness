import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/legal/domain/legal_copy.dart';
import 'package:mgk_lift/src/features/legal/presentation/medical_disclaimer_screen.dart';
import 'package:mgk_lift/src/features/onboarding/domain/walkthrough_script.dart';
import 'package:mgk_lift/src/features/onboarding/presentation/welcome_screen.dart';

import '../tracking/phone_sizes.dart';

/// What a new install meets, on the phones every screen is held to. An
/// overflow fails the test drawing it.
void main() {
  for (final phone in kTightPhones) {
    group(phone.name, () {
      testWidgets('the welcome, and both ways on from it', (tester) async {
        var started = 0;
        var signIns = 0;
        await pumpPhone(
          tester,
          WelcomeScreen(
            onGetStarted: () => started++,
            onHaveAccount: () => signIns++,
          ),
          size: phone.size,
          text: phone.text,
        );
        final account = find.text(kWelcomeHaveAccount);
        for (final button in <Finder>[find.byType(SlabButton), account]) {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
        }
        expect((started, signIns), (1, 1));
      });

      testWidgets('the disclaimer, read to its end and accepted', (
        tester,
      ) async {
        var accepted = 0;
        var declined = 0;
        await pumpPhone(
          tester,
          MedicalDisclaimerScreen(
            onAcknowledge: () => accepted++,
            onDecline: () => declined++,
          ),
          size: phone.size,
          text: phone.text,
        );
        expect(find.text('Before we start'), findsOneWidget);
        // Both answers stay on screen whatever is being read.
        expect(find.text('I understand').hitTestable(), findsOneWidget);
        await scrollThrough(tester);
        expect(find.text(medicalDisclaimer.title), findsNothing);
        await tester.tap(find.text('I understand'));
        await tester.tap(find.text('Not now'));
        await tester.tap(find.byTooltip('Not now'));
        expect((accepted, declined), (1, 2));
      });
    });
  }

  testWidgets('a screen reader hears the welcome in words', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPhone(tester, WelcomeScreen(onGetStarted: () {}));
    expect(
      tester.getSemantics(find.byType(SlabButton)),
      isSemantics(label: kWelcomeStart, isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });
}
