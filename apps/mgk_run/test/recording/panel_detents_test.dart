import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

const Size kPhone = Size(393, 852);
const Size kSmallPhone = Size(320, 568);
const Size kMaxPhone = Size(430, 932);

/// **Three resting places, where there were two** (ADR-0031).
///
/// The old decision was a toggle: "with three stops a drag lands somewhere the
/// runner did not choose, and they have to look to find out where". That holds
/// for three stops of the *same* content and is what makes the third one safe
/// here — the peek is a different readout, not a smaller one, so landing on it
/// is unambiguous. The build 13 field test asked for it directly: the map full
/// screen, with time and distance only.
void main() {
  group('the stops are in order on every phone', () {
    // A pure-function test, and the one that earns itself:
    // `DraggableScrollableSheet` asserts its stops strictly increase, so a
    // screen where two meet is a crash rather than a layout quirk. The figures
    // are measured, so they grow with a problem, the brief, a row for the heart
    // and the text size, and on a small phone they can want more than there is.
    for (final size in <Size>[kSmallPhone, kPhone, kMaxPhone]) {
      for (final double figures in <double>[200, 330, 420, 560, 900]) {
        for (final double peek in <double>[92, 140, 190]) {
          test('${size.width.toInt()}pt, $figures of figures, $peek down', () {
            // What is left between the top bar and the buttons.
            final double room = size.height - 210;
            final PanelStops stops = PanelStops.of(
              room,
              figures: figures,
              peek: peek,
            );
            final List<double> all = stops.all;
            for (int i = 1; i < all.length; i++) {
              expect(all[i], greaterThan(all[i - 1]));
            }
            expect(all.first, greaterThan(0));
            expect(all.last, PanelStops.open);
            expect(all, contains(stops.rest));
          });
        }
      }
    }
  });

  testWidgets('dragging down leaves the two figures and the map', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(kPhone);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final recorder = FakeRunRecorder();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(recorder: recorder),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    // It opens on the numbers, not on the peek. The peek is somewhere you can
    // go, not where you start.
    expect(find.text('Pace /km'), findsOneWidget);

    await tester.drag(find.text('Distance'), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(
      find.text('Pace /km'),
      findsNothing,
      reason: 'the peek is a different readout, not a clipped one',
    );

    await recorder.stop();
  });

  testWidgets('and dragging back up returns the full readout', (tester) async {
    await tester.binding.setSurfaceSize(kPhone);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final recorder = FakeRunRecorder();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(recorder: recorder),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    await tester.drag(find.text('Distance'), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pace /km'), findsNothing);

    await tester.drag(find.text('Distance'), const Offset(0, -300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Pace /km'), findsOneWidget);

    await recorder.stop();
  });
}
