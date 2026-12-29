/// What was left of the old look: the questions asked before something goes,
/// the menus inside a session, and progress photos (piece L8 of
/// docs/lift-3.0.0.md). Every figure is made up, and every photograph is a
/// plain colour.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_last.dart
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_auth/mgk_auth.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_memory_screen.dart';
import 'package:mgk_lift/src/features/home/domain/lift_tab.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/photos/data/in_memory_photo_library.dart';
import 'package:mgk_lift/src/features/photos/domain/progress_photo.dart';
import 'package:mgk_lift/src/features/photos/presentation/photo_sheets.dart';
import 'package:mgk_lift/src/features/photos/presentation/photos_surface.dart';
import 'package:mgk_lift/src/features/photos/presentation/pose_series_screen.dart';
import 'package:mgk_lift/src/features/photos/presentation/series_playback_screen.dart';
import 'package:mgk_lift/src/features/tracking/data/exercise_lookup.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/resume_or_discard.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_menus.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_editor_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_library_screen.dart';
import 'package:mgk_units/mgk_units.dart';

import '../tracking/session_driver.dart';
import 'plate.dart';

/// Thursday 14 January, the day in the other plates.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

const ({Size size, double text}) _usual = (size: kPhone, text: 1);

/// The smallest phone with the largest text.
const ({Size size, double text}) _tight = (size: kSmallPhone, text: 2);

Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _draw(
  WidgetTester tester,
  String name,
  Widget child, {
  ({Size size, double text}) phone = _usual,
  Future<void> Function()? then,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = phone.text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await plate(
    tester,
    'last-$name',
    child,
    size: phone.size,
    drive: (tester) async {
      await _settled(tester);
      await then?.call();
      await _settled(tester);
    },
  );
}

/// A plain screen that opens [show] over itself.
Widget _under(Future<Object?> Function(BuildContext) show) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: TextButton(
        onPressed: () => show(context),
        child: const Text('open'),
      ),
    ),
  ),
);

/// Push, with its first [logged] sets logged.
Session _session({int logged = 0, bool empty = false, bool over = false}) {
  var left = logged;
  return Session(
    id: 'open',
    name: 'Push',
    startedAt: over ? _now.subtract(const Duration(days: 3)) : _now,
    endedAt: over ? _now.subtract(const Duration(days: 3, minutes: -52)) : null,
    exercises: <SessionExercise>[
      if (!empty)
        for (final (i, (lift, kg, reps)) in const <(String, double, int)>[
          ('Barbell Bench Press', 62.5, 8),
          ('Incline Dumbbell Press', 22, 10),
          ('Dumbbell Shoulder Press', 20, 8),
          ('Cable Fly', 15, 12),
        ].indexed)
          SessionExercise(
            id: 'e$i',
            name: lift,
            orderIndex: i,
            sets: <SessionSet>[
              for (var n = 1; n <= 3; n++)
                SessionSet(
                  id: 'e$i-$n',
                  setNumber: n,
                  reps: reps,
                  weightKg: kg,
                  isCompleted: left-- > 0,
                ),
            ],
          ),
    ],
  );
}

Widget _training({int logged = 2, bool empty = false}) {
  final session = _session(logged: logged, empty: empty);
  return ActiveSessionScreen(
    recorder: InMemorySessionRecorder(session),
    session: session,
    now: _now.add(const Duration(minutes: 12, seconds: 40)),
    onOpenCoach: () {},
  );
}

/// As many sets as one lift holds.
final SessionExercise _full = SessionExercise(
  id: 'full',
  name: 'Barbell Bench Press',
  orderIndex: 0,
  sets: <SessionSet>[
    for (var n = 1; n <= SessionLimits.setsPerMovement; n++)
      SessionSet(id: 'full-$n', setNumber: n, reps: 8, weightKg: 62.5),
  ],
);

final SavedWorkout _push = SavedWorkout(
  id: 'push',
  name: 'Push',
  movements: const <TemplateMovement>[
    TemplateMovement('Barbell Bench Press', sets: 4, repTarget: 8),
    TemplateMovement('Cable Fly', sets: 3, repTarget: 12),
  ],
  savedAt: DateTime(2026, 12, 3),
);

/// Training that belongs to somebody else.
class _Kept implements LocalTrainingData {
  @override
  Future<bool> isEmpty() async => false;

  @override
  Future<void> eraseAll() async {}
}

final Directory _photos = Directory('${Directory.systemTemp.path}/lift-plates');

File _file(int n) => File('${_photos.path}/$n.png');

/// Eight plain gradients in the shape of a photograph, each its own colour.
Future<void> _drawPhotos(WidgetTester tester) => tester.runAsync(() async {
  _photos.createSync(recursive: true);
  for (var n = 0; n < 8; n++) {
    if (_file(n).existsSync()) continue;
    const size = Size(600, 800);
    final recorder = ui.PictureRecorder();
    final hue = 40.0 * n;
    Canvas(recorder).drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          <Color>[
            HSVColor.fromAHSV(1, hue, 0.35, 0.85).toColor(),
            HSVColor.fromAHSV(1, hue, 0.5, 0.35).toColor(),
          ],
        ),
    );
    final image = await recorder.endRecording().toImage(600, 800);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    _file(n).writeAsBytesSync(png!.buffer.asUint8List());
  }
  // Read here, on the real clock: a file first asked for by a screen under
  // test is never finished being read.
  for (var n = 0; n < 8; n++) {
    final done = Completer<void>();
    FileImage(_file(n))
        .resolve(ImageConfiguration.empty)
        .addListener(ImageStreamListener((_, _) => done.complete()));
    await done.future;
  }
});

/// Ten weeks of a pose, up to last week, two of them missed and one skipped.
List<ProgressPhoto> _shots(Pose pose) {
  final week = ProgressPhoto.weekOf(_now);
  var n = 0;
  return <ProgressPhoto>[
    for (var ago = 1; ago <= 10; ago++)
      if (ago != 3 && ago != 6)
        ProgressPhoto(
          id: '${pose.stored}-$ago',
          weekStart: DateTime(week.year, week.month, week.day - 7 * ago),
          pose: pose,
          path: _file(n++).path,
          takenAt: _now,
          isExcluded: ago == 2,
        ),
  ];
}

void main() {
  for (final (suffix, phone) in <(String, ({Size size, double text}))>[
    ('', _usual),
    ('-small-large-text', _tight),
  ]) {
    group('questions$suffix', () {
      testWidgets('resume or discard', (tester) async {
        await _draw(
          tester,
          '1-ask-resume$suffix',
          _under(
            (context) => askResumeOrDiscard(
              context,
              openName: 'Legs',
              wantedName: 'Push',
            ),
          ),
          phone: phone,
          then: () => tester.tap(find.text('open')),
        );
      });
      testWidgets('a photo', (tester) async {
        await _draw(
          tester,
          '1-ask-photo$suffix',
          _under((c) => confirmPhotoDelete(c, inAccount: true)),
          phone: phone,
          then: () => tester.tap(find.text('open')),
        );
      });
      testWidgets('discard the session', (tester) async {
        await _draw(
          tester,
          '1-ask-discard-session$suffix',
          _training(),
          phone: phone,
          then: () async {
            await sessionMenu(tester);
            await tester.ensureVisible(find.text('Discard session'));
            await tester.tap(find.text('Discard session'));
          },
        );
      });
      testWidgets('remove a lift', (tester) async {
        await _draw(
          tester,
          '1-ask-remove-lift$suffix',
          _training(),
          phone: phone,
          then: () => liftMenu(tester, 'Remove Barbell Bench Press'),
        );
      });
      testWidgets('a past session', (tester) async {
        await _draw(
          tester,
          '1-ask-delete-session$suffix',
          LiftShell(
            recorder: InMemorySessionRecorder(),
            history: FakeHistory(<Session>[_session(logged: 12, over: true)]),
            today: _now,
            initialTab: LiftTab.you,
          ),
          phone: phone,
          then: () async {
            Future<void> press(Finder what) async {
              await tester.scrollUntilVisible(
                what,
                150,
                scrollable: find.byType(Scrollable).hitTestable().first,
              );
              await tester.ensureVisible(what);
              await _settled(tester);
              await tester.tap(what);
              await _settled(tester);
            }

            await press(find.text('Push'));
            await press(find.text('Delete session'));
          },
        );
      });
      testWidgets("the coach's memory", (tester) async {
        await _draw(
          tester,
          '1-ask-forget$suffix',
          CoachMemoryScreen(
            store: FakeCoachMemory(
              memory: CoachMemory(
                summary: 'Trains four days. Benches on Mondays.',
                updatedAt: _now,
              ),
            ),
            now: _now,
          ),
          phone: phone,
          then: () async {
            final button = find.text('Forget everything');
            await tester.scrollUntilVisible(
              button,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.tap(button);
          },
        );
      });
      testWidgets('an edited workout', (tester) async {
        await _draw(
          tester,
          '1-ask-discard-changes$suffix',
          WorkoutEditorScreen(
            library: InMemoryWorkoutLibrary(<SavedWorkout>[_push]),
            lookup: ExerciseLookup(),
            workout: _push,
          ),
          phone: phone,
          then: () async {
            final more = find.byTooltip('One more set of Barbell Bench Press');
            await tester.ensureVisible(more);
            await tester.tap(more);
            await tester.pump();
            await tester.tap(find.byTooltip('Back'));
          },
        );
      });
      testWidgets('a saved workout', (tester) async {
        await _draw(
          tester,
          '1-ask-delete-workout$suffix',
          WorkoutLibraryScreen(
            library: InMemoryWorkoutLibrary(<SavedWorkout>[_push]),
            lookup: ExerciseLookup(),
          ),
          phone: phone,
          then: () async {
            await tester.tap(find.byTooltip('More for Push'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Delete'));
          },
        );
      });
    });

    group('menus$suffix', () {
      testWidgets("a lift's", (tester) async {
        await _draw(
          tester,
          '2-menu-lift$suffix',
          _training(),
          phone: phone,
          then: () => liftMenu(tester),
        );
      });
      testWidgets('a lift with no room for a set', (tester) async {
        await _draw(
          tester,
          '2-menu-lift-full$suffix',
          _under(
            (context) => showLiftMenu(
              context,
              spot: (lift: _full, set: _full.sets.last),
              about: 'Chest, barbell',
              lastTime: 'Last time 60 kg for 8, 8, 8',
              canAsk: true,
            ),
          ),
          phone: phone,
          then: () => tester.tap(find.text('open')),
        );
      });
      testWidgets("a set's", (tester) async {
        await _draw(
          tester,
          '2-menu-set$suffix',
          _training(),
          phone: phone,
          then: () => tester.longPress(square('Barbell Bench Press', 'set 2')),
        );
      });
      testWidgets("the session's", (tester) async {
        await _draw(
          tester,
          '2-menu-session$suffix',
          _training(),
          phone: phone,
          then: () => sessionMenu(tester),
        );
      });
      testWidgets("the session's, with nothing in it", (tester) async {
        await _draw(
          tester,
          '2-menu-session-empty$suffix',
          _training(empty: true),
          phone: phone,
          then: () => sessionMenu(tester),
        );
      });
      testWidgets("a past session's", (tester) async {
        await _draw(
          tester,
          '2-menu-session-past$suffix',
          _under(
            (context) => showSessionMenu(
              context,
              session: _session(logged: 12, over: true),
              unit: MassUnit.kilograms,
              editing: true,
            ),
          ),
          phone: phone,
          then: () => tester.tap(find.text('open')),
        );
      });
    });

    testWidgets('another account$suffix', (tester) async {
      final auth = FakeAuth();
      addTearDown(auth.dispose);
      await _draw(
        tester,
        '4-another-account$suffix',
        LiftShell(
          recorder: InMemorySessionRecorder(),
          auth: auth,
          today: _now,
          localData: LocalDataGuard(
            owner: InMemoryLocalDataOwner('first-lifter'),
            data: _Kept(),
          ),
        ),
        phone: phone,
        then: () async => auth.arrive('second@example.com'),
      );
    });

    group('photos$suffix', () {
      PhotosSurface surface(
        List<ProgressPhoto> photos, {
        bool isEntitled = true,
      }) => PhotosSurface(
        library: InMemoryPhotoLibrary(photos),
        source: FakePhotoSource(null),
        isEntitled: isEntitled,
        onSubscribe: () async => false,
        onRestore: () async {},
        now: _now,
      );

      Future<void> draw(
        WidgetTester tester,
        String name,
        Widget Function() screen, {
        Future<void> Function()? then,
      }) async {
        await _drawPhotos(tester);
        await _draw(
          tester,
          '3-photos-$name$suffix',
          screen(),
          phone: phone,
          then: then,
        );
      }

      testWidgets('the poses', (tester) async {
        await draw(
          tester,
          'full',
          () => surface(<ProgressPhoto>[..._shots(Pose.front)]),
        );
      });
      testWidgets('the poses, at the foot', (tester) async {
        await draw(
          tester,
          'full-foot',
          () => surface(<ProgressPhoto>[..._shots(Pose.front)]),
          then: () => tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -2000),
          ),
        );
      });
      testWidgets('nothing taken', (tester) async {
        await draw(tester, 'empty', () => surface(const <ProgressPhoto>[]));
      });
      testWidgets('on offer', (tester) async {
        await draw(
          tester,
          'offer',
          () => surface(const <ProgressPhoto>[], isEntitled: false),
        );
      });
      testWidgets('lapsed', (tester) async {
        await draw(
          tester,
          'lapsed',
          () => surface(<ProgressPhoto>[
            ..._shots(Pose.front),
          ], isEntitled: false),
          then: () => tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -2000),
          ),
        );
      });
      testWidgets('where a photo comes from', (tester) async {
        await draw(
          tester,
          'source',
          () => surface(<ProgressPhoto>[..._shots(Pose.front)]),
          then: () async {
            await tester.ensureVisible(slab('Finish it'));
            await tester.tap(slab('Finish it'));
          },
        );
      });

      PoseSeriesScreen series(List<ProgressPhoto> photos) => PoseSeriesScreen(
        series: PoseSeries(pose: Pose.front, photos: photos),
        thisWeek: ProgressPhoto.weekOf(_now),
        library: InMemoryPhotoLibrary(photos),
        source: FakePhotoSource(null),
        onAdd: () {},
      );
      testWidgets('one pose', (tester) async {
        await draw(tester, 'pose', () => series(_shots(Pose.front)));
      });
      testWidgets('one pose, its photos', (tester) async {
        await draw(
          tester,
          'pose-grid',
          () => series(_shots(Pose.front)),
          then: () =>
              tester.drag(find.byType(CustomScrollView), const Offset(0, -260)),
        );
      });
      testWidgets('one pose, one photo gone from the phone', (tester) async {
        await draw(
          tester,
          'pose-one',
          () => series(<ProgressPhoto>[
            _shots(Pose.front).first.copyWith(path: '/nonexistent.png'),
          ]),
        );
      });
      testWidgets('one pose, nothing in it', (tester) async {
        await draw(tester, 'pose-empty', () => series(const <ProgressPhoto>[]));
      });
      testWidgets('what can be done to one', (tester) async {
        await draw(
          tester,
          'actions',
          () => series(_shots(Pose.front)),
          then: () async {
            final photo = find.byType(PhotoThumb).first;
            await tester.ensureVisible(photo);
            await tester.tap(photo);
          },
        );
      });
      testWidgets('played back', (tester) async {
        await draw(
          tester,
          'playback',
          () => SeriesPlaybackScreen(
            series: PoseSeries(pose: Pose.front, photos: _shots(Pose.front)),
          ),
          then: () => tester.tap(find.byType(Slider)),
        );
      });
    });
  }
}
