import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_setup_pieces.dart';

import '../plates/plate.dart' show kPhone, kSmallPhone, loadInter;
import 'support/plan_setup.dart';

/// "Which days", where running days are put right (screen board G4, G6). On the
/// form this came from, at 393pt the M and W chips were drawn with their right
/// edge faded out: seven across left each less than Inter's widest capitals
/// need. They are four across now, with the day's short name.
///
/// In real Inter, since the test font draws every glyph the same width and
/// would fit either way.
void main() {
  setUpAll(loadInter);

  for (final (double width, double scale) in <(double, double)>[
    (kPhone.width, 1),
    (kSmallPhone.width, 1),
    (kPhone.width, 1.5),
    (kSmallPhone.width, 1.5),
  ]) {
    testWidgets('every weekday is drawn whole at ${width}pt, text x$scale', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpSummary(
        tester,
        const IntakeSlots(
          daysPerWeek: 5,
          availableWeekdays: <int>{1, 2, 4, 6, 7},
        ),
        now: DateTime(2026, 9, 30),
        size: Size(width, 1600),
      );
      await tester.tap(find.text('Running days'));
      await tester.pumpAndSettle();

      for (final day in <String>[
        'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', //
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(day));
        final natural = paragraph.getMaxIntrinsicWidth(double.infinity);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(natural - 0.01),
          reason:
              '$day is ${natural.toStringAsFixed(1)}pt wide and was '
              'given ${paragraph.size.width.toStringAsFixed(1)}pt',
        );
      }
      for (final grid in find.byType(PillGrid).evaluate()) {
        expect(grid.size!.height, greaterThanOrEqualTo(2 * PillGrid.height));
      }
    });
  }
}
