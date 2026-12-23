import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/presentation/ai_consent_sheet.dart';

import '../plates/plate.dart' show kPhone, kSmallPhone, loadInter;

/// The coach's consent sheet on a 320pt phone (screen board C8). "Never sent"
/// and the retention line are below the fold there, and nothing on screen
/// said so; this is the sheet whose job is to be read before it is answered.
void main() {
  Future<void> open(
    WidgetTester tester,
    Size size, {
    double text = 1,
    bool isAskedAgain = false,
  }) async {
    await loadInter();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  AiConsentSheet.show(context, isAskedAgain: isAskedAgain),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  double fade(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.descendant(
          of: find.byType(ScrollEdgeFade),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  testWidgets('at 320pt the foot of the text fades, until it is reached', (
    tester,
  ) async {
    await open(tester, kSmallPhone);
    expect(fade(tester), 1, reason: 'there is more below the fold');

    await tester.drag(
      find.descendant(
        of: find.byType(AiConsentSheet),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    expect(fade(tester), 0, reason: 'nothing left to hint at');
    // The buttons were never what scrolled.
    expect(find.text(AiConsentSheet.agreeLabel).hitTestable(), findsOneWidget);
  });

  testWidgets('and where it all fits, there is no fade', (tester) async {
    await open(tester, const Size(430, 1400));
    expect(fade(tester), 0);
  });

  testWidgets('on a 393pt phone it is there only if the text runs over', (
    tester,
  ) async {
    await open(tester, kPhone);
    final scroll = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(AiConsentSheet),
        matching: find.byType(Scrollable),
      ),
    );
    expect(fade(tester), scroll.position.extentAfter > 0.5 ? 1 : 0);
  });

  for (final (String name, Size size, double text) in <(String, Size, double)>[
    ('a 320pt phone in the largest text', kSmallPhone, 3.1),
    ('a 320pt phone in large text', kSmallPhone, 2),
    ('a small phone on its side', const Size(568, 320), 1),
    ('a small phone on its side in large text', const Size(568, 320), 2),
    ('a phone on its side', const Size(844, 390), 1),
  ]) {
    testWidgets('on $name both answers are there as it opens, and every word '
        'can be reached', (tester) async {
      await open(tester, size, text: text, isAskedAgain: true);

      expect(tester.takeException(), isNull);
      for (final answer in <String>[
        AiConsentSheet.agreeLabel,
        AiConsentSheet.notNowLabel,
      ]) {
        final button = find.widgetWithText(PillButton, answer);
        expect(button.hitTestable(), findsOneWidget, reason: answer);
        final Rect box = tester.getRect(button);
        expect(box.bottom, lessThanOrEqualTo(size.height), reason: answer);
      }
      // Neither is smaller than the other.
      expect(
        tester.getSize(find.widgetWithText(PillButton, 'Not now')),
        tester.getSize(find.widgetWithText(PillButton, 'Agree')),
      );
      // Room to read in, not a slit.
      final words = find.descendant(
        of: find.byType(AiConsentSheet),
        matching: find.byType(SingleChildScrollView),
      );
      expect(tester.getSize(words).height, greaterThan(100));

      await tester.ensureVisible(find.text(AiConsentSheet.policyLabel));
      await tester.pumpAndSettle();
      expect(
        find.text(AiConsentSheet.policyLabel).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a screen reader is given headings, the link and both answers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, const Size(430, 1400));

    for (final heading in <String>[
      AiConsentSheet.title,
      AiConsentSheet.sentHeading,
      AiConsentSheet.whenHeading,
      AiConsentSheet.neverSentHeading,
    ]) {
      expect(
        tester.getSemantics(find.text(heading)),
        isSemantics(label: heading, isHeader: true),
      );
    }
    for (final control in <String>[
      AiConsentSheet.policyLabel,
      AiConsentSheet.agreeLabel,
      AiConsentSheet.notNowLabel,
    ]) {
      expect(
        tester.getSemantics(find.text(control)),
        isSemantics(label: control, isButton: true, hasTapAction: true),
      );
    }
    expect(find.bySemanticsLabel(RegExp('•')), findsNothing);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });

  testWidgets('only somebody who agreed before is told why they are asked '
      'again, and first', (tester) async {
    await open(tester, const Size(430, 1400));
    expect(find.text(AiConsentSheet.askedAgain), findsNothing);
    await tester.tap(find.text(AiConsentSheet.notNowLabel));
    await tester.pumpAndSettle();

    await open(tester, const Size(430, 1400), isAskedAgain: true);
    expect(
      tester.getTopLeft(find.text(AiConsentSheet.askedAgain)).dy,
      lessThan(tester.getTopLeft(find.text(AiConsentSheet.intro)).dy),
    );
  });
}
