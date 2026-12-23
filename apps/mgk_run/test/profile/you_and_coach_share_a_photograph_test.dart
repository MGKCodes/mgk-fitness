import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_page.dart';
import 'package:mgk_run/src/features/profile/domain/runner_stats.dart';
import 'package:mgk_run/src/features/profile/presentation/profile_screen.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

/// You and Coach stand on one photograph. Going from one tab to the other
/// changes the page and not the room, on every size of phone.
void main() {
  for (final Size size in const <Size>[
    Size(320, 568),
    Size(360, 640),
    Size(393, 852),
    Size(430, 932),
  ]) {
    testWidgets('at ${size.width.round()} by ${size.height.round()}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

      Future<(Rect, AlignmentGeometry)> photoOn(Widget page) async {
        await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: page));
        await tester.pumpAndSettle();
        final Finder photo = find.descendant(
          of: find.byType(PhotoGround),
          matching: find.byWidgetPredicate(
            (w) => w is Image && w.fit == BoxFit.cover,
          ),
        );
        return (tester.getRect(photo), tester.widget<Image>(photo).alignment);
      }

      final (Rect coach, AlignmentGeometry coachPart) = await photoOn(
        const CoachPage(child: SizedBox.shrink()),
      );
      final (Rect you, AlignmentGeometry youPart) = await photoOn(
        ProfileScreen(stats: RunnerStats.from(const <RunSummary>[])),
      );

      expect(you, rectMoreOrLessEquals(coach, epsilon: 0.01));
      expect(youPart, coachPart);
    });
  }
}
