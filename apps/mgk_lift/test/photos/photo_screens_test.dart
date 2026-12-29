import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/photos/data/in_memory_photo_library.dart';
import 'package:mgk_lift/src/features/photos/domain/progress_photo.dart';
import 'package:mgk_lift/src/features/photos/presentation/photo_sheets.dart';
import 'package:mgk_lift/src/features/photos/presentation/photo_words.dart';
import 'package:mgk_lift/src/features/photos/presentation/photos_surface.dart';
import 'package:mgk_lift/src/features/photos/presentation/pose_series_screen.dart';
import 'package:mgk_lift/src/features/photos/presentation/series_playback_screen.dart';

import '../tracking/phone_sizes.dart';
import '../tracking/session_driver.dart';

final DateTime _now = DateTime(2027, 1, 14);
final DateTime _week = ProgressPhoto.weekOf(_now);

DateTime _ago(int weeks) =>
    DateTime(_week.year, _week.month, _week.day - 7 * weeks);

ProgressPhoto _photo(int weeksAgo, {bool skipped = false}) => ProgressPhoto(
  id: 'front-$weeksAgo',
  weekStart: _ago(weeksAgo),
  pose: Pose.front,
  path: '/nonexistent/$weeksAgo.jpg',
  takenAt: _now,
  isExcluded: skipped,
);

PoseSeriesScreen _series(
  InMemoryPhotoLibrary library,
  List<ProgressPhoto> photos, {
  VoidCallback? onAdd,
  PhotoSource? source,
}) => PoseSeriesScreen(
  series: PoseSeries(pose: Pose.front, photos: photos),
  thisWeek: _week,
  library: library,
  source: source,
  onAdd: onAdd,
);

SeriesPlaybackScreen _playback(int frames) => SeriesPlaybackScreen(
  series: PoseSeries(
    pose: Pose.front,
    photos: <ProgressPhoto>[for (var i = 0; i < frames; i++) _photo(i)],
  ),
);

void main() {
  group('a pose', () {
    testWidgets('says how much there is, and plays it', (tester) async {
      final photos = <ProgressPhoto>[_photo(0), _photo(2)];
      await pumpPhone(tester, _series(InMemoryPhotoLibrary(photos), photos));
      expect(find.text('2 photos over 3 weeks'), findsOneWidget);
      expect(find.text('Missed'), findsOneWidget);

      await tester.tap(slab('Play the sequence'));
      await tester.pumpAndSettle();
      expect(find.byType(SeriesPlaybackScreen), findsOneWidget);
    });

    testWidgets('one photo is not a sequence, and it says so', (tester) async {
      final photos = <ProgressPhoto>[_photo(0)];
      await pumpPhone(tester, _series(InMemoryPhotoLibrary(photos), photos));
      expect(find.text('1 photo'), findsOneWidget);
      expect(find.text('Two photos are needed to compare'), findsOneWidget);
      await tester.tap(slab('Play the sequence'));
      await tester.pumpAndSettle();
      expect(find.byType(SeriesPlaybackScreen), findsNothing);
    });

    testWidgets('a photo a week for a year leaves no week missed', (
      tester,
    ) async {
      // Counted back 168 hours at a time, every week beyond a change of the
      // clocks landed an hour off midnight and its photo was not found. Shows
      // itself only where the clocks change.
      final photos = <ProgressPhoto>[for (var i = 0; i < 52; i++) _photo(i)];
      await pumpPhone(
        tester,
        _series(InMemoryPhotoLibrary(photos), photos),
        size: const Size(393, 5000),
      );
      expect(find.byType(PhotoThumb), findsNWidgets(52));
      expect(find.text('Missed'), findsNothing);
    });

    testWidgets('a missed week is filled from the gallery', (tester) async {
      final photos = <ProgressPhoto>[_photo(0), _photo(2)];
      final library = InMemoryPhotoLibrary(photos);
      await pumpPhone(
        tester,
        _series(library, photos, source: FakePhotoSource('/tmp/x.jpg')),
      );
      await tester.tap(find.text('Missed'));
      await tester.pumpAndSettle();
      expect(find.text('Missed'), findsNothing);
      expect((await library.all())[1].weekStart, _ago(1));
    });

    testWidgets(
      'with nowhere to take one from, a missed week is not a button',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final photos = <ProgressPhoto>[_photo(0), _photo(2)];
        await pumpPhone(tester, _series(InMemoryPhotoLibrary(photos), photos));
        expect(
          tester.getSemantics(
            find.bySemanticsLabel('Week of ${longDay(_ago(1))}, missed'),
          ),
          isSemantics(isButton: false, hasTapAction: false),
        );
        semantics.dispose();
      },
    );

    testWidgets('a photo is skipped, put back, and deleted once asked', (
      tester,
    ) async {
      final photos = <ProgressPhoto>[_photo(0), _photo(1)];
      final library = InMemoryPhotoLibrary(photos);
      await pumpPhone(tester, _series(library, photos));

      Future<void> choose(String row) async {
        await tester.tap(find.text(shortDay(_week)));
        await tester.pumpAndSettle();
        expect(find.text('Week of ${longDay(_week)}'), findsOneWidget);
        await tester.tap(find.text(row));
        await tester.pumpAndSettle();
      }

      await choose('Skip in the sequence');
      expect((await library.all()).first.isExcluded, isTrue);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      await choose('Include in the sequence');
      expect((await library.all()).first.isExcluded, isFalse);

      await choose('Delete photo');
      await tester.tap(slab('Keep it'));
      await tester.pumpAndSettle();
      expect(await library.all(), hasLength(2));

      await choose('Delete photo');
      await tester.tap(slab('Delete'));
      await tester.pumpAndSettle();
      expect(await library.all(), hasLength(1));
    });
  });

  testWidgets('deleting names the account only where the photo is kept there', (
    tester,
  ) async {
    for (final (subscribed, account, says) in const <(bool, bool, String)>[
      (
        true,
        true,
        'It goes from this phone and your account, and cannot be undone.',
      ),
      (true, false, 'It goes from this phone, and cannot be undone.'),
      (false, true, 'It goes from this phone, and cannot be undone.'),
      (false, false, 'It goes from this phone, and cannot be undone.'),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpPhone(
        tester,
        PhotosSurface(
          library: InMemoryPhotoLibrary(<ProgressPhoto>[_photo(0)]),
          isEntitled: subscribed,
          hasAccount: account,
          now: _now,
        ),
      );
      await tester.tap(find.byType(PhotoThumb));
      await tester.pumpAndSettle();
      await tester.tap(find.text(shortDay(_week)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete photo'));
      await tester.pumpAndSettle();
      expect(
        find.text(says),
        findsOneWidget,
        reason: 'subscribed $subscribed, account $account',
      );
    }
  });

  testWidgets('lapsed, a past week cannot be filled either', (tester) async {
    final library = InMemoryPhotoLibrary(<ProgressPhoto>[_photo(0), _photo(2)]);
    await pumpPhone(
      tester,
      PhotosSurface(
        library: library,
        source: FakePhotoSource('/tmp/x.jpg'),
        now: _now,
      ),
    );
    await tester.tap(find.byType(PhotoThumb));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Missed'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(await library.all(), hasLength(2));
  });

  testWidgets('Finish it takes the pose still missing', (tester) async {
    final library = InMemoryPhotoLibrary(<ProgressPhoto>[_photo(0)]);
    await pumpPhone(
      tester,
      PhotosSurface(
        library: library,
        source: FakePhotoSource('/tmp/x.jpg'),
        isEntitled: true,
        now: _now,
      ),
    );
    await tester.tap(slab('Finish it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();
    expect((await library.all()).map((p) => p.pose), contains(Pose.back));
    expect(find.text('Done'), findsOneWidget);
  });

  group('played back', () {
    testWidgets('it runs to the end and stops, and Play runs it again', (
      tester,
    ) async {
      await pumpPhone(tester, _playback(3));
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump(const Duration(milliseconds: 650));
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.text('+1 week'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('3 of 3'), findsOneWidget);
      expect(find.byTooltip('Play'), findsOneWidget);

      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause'));
      await tester.pumpAndSettle();
    });

    testWidgets('the slider picks a week, and the speed goes round', (
      tester,
    ) async {
      await pumpPhone(tester, _playback(3));
      await tester.tap(find.byType(Slider));
      await tester.pumpAndSettle();
      expect(find.text('2 of 3'), findsOneWidget);
      for (final speed in <String>['1x', '2x', '0.5x', '1x']) {
        await tester.tap(find.widgetWithText(ChoiceTag, speed));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('the photo has at least the room it had', (tester) async {
      await pumpPhone(tester, _playback(3));
      // 852 less the phone's own 40, the old bar's 56 and the old controls'
      // 128.
      expect(
        tester.getSize(find.byType(PhotoThumb)).height,
        greaterThanOrEqualTo(628),
      );
      expect(tester.getSize(find.byType(PhotoThumb)).width, 393);
    });
  });

  for (final phone in kTightPhones) {
    group('at ${phone.name}', () {
      Future<void> fits(WidgetTester tester, Widget screen) async {
        await pumpPhone(tester, screen, size: phone.size, text: phone.text);
        expect(tester.takeException(), isNull);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull);
      }

      PhotosSurface surface(
        List<ProgressPhoto> photos, {
        bool isEntitled = true,
        PhotoSource? source,
      }) => PhotosSurface(
        library: InMemoryPhotoLibrary(photos),
        source: source ?? FakePhotoSource('/tmp/x.jpg'),
        isEntitled: isEntitled,
        onSubscribe: () async => false,
        onRestore: () async {},
        now: _now,
      );

      testWidgets('the photos, full', (tester) async {
        await fits(tester, surface(<ProgressPhoto>[_photo(0), _photo(12)]));
      });
      testWidgets('the photos, empty', (tester) async {
        await fits(tester, surface(const <ProgressPhoto>[]));
        await bringIntoView(tester, slab('Start with front'));
      });
      testWidgets('the photos, on offer', (tester) async {
        await fits(tester, surface(const <ProgressPhoto>[], isEntitled: false));
      });
      testWidgets('the photos, lapsed', (tester) async {
        await fits(
          tester,
          surface(<ProgressPhoto>[_photo(1), _photo(3)], isEntitled: false),
        );
      });
      testWidgets('a pose, full', (tester) async {
        final photos = <ProgressPhoto>[
          _photo(0, skipped: true),
          _photo(1),
          _photo(3),
        ];
        await fits(tester, _series(InMemoryPhotoLibrary(photos), photos));
      });
      testWidgets('a pose, empty', (tester) async {
        await fits(
          tester,
          _series(InMemoryPhotoLibrary(), const <ProgressPhoto>[]),
        );
      });
      testWidgets('played back', (tester) async {
        await pumpPhone(
          tester,
          _playback(30),
          size: phone.size,
          text: phone.text,
        );
        await tester.tap(find.byType(Slider));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(PhotoThumb)).height,
          greaterThan(phone.size.height / 2),
        );
      });
      testWidgets('the sheets', (tester) async {
        for (final open in <Future<Object?> Function(BuildContext)>[
          showPhotoSourceSheet,
          (context) => showPhotoActionsSheet(context, _photo(1)),
        ]) {
          await pumpPhone(
            tester,
            Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => open(context),
                  child: const Text('open'),
                ),
              ),
            ),
            size: phone.size,
            text: phone.text,
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tapAt(const Offset(200, 30));
          await tester.pumpAndSettle();
        }
      });
    });
  }
}
